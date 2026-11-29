#!/usr/bin/env python3
"""Правка PlayerTemplate прямо в map.ini, с опорой на настоящий файл мода.

Зачем отдельный скрипт: чтобы убрать героя из `BuildableHeroesMP`, надо знать
текущий список. Он лежит не в карте, а в `data/ini/playertemplate.ini` мода,
то есть внутри `.big`. Скрипт:

  1) находит `playertemplate.ini` в `.big` мода (или в папке) и достаёт оттуда
     блок `PlayerTemplate <фракция>` целиком;
  2) применяет правки из манифеста (StartMoney, remove_tokens);
  3) переносит **изменённые строки** в `map.ini` карты — блок создаётся, если
     его там не было, и правится, если был;
  4) ничего не пишет без `--write`, всегда оставляет `.bak`.

Пример:
    python tools/mapini/faction_patch.py --faction FactionIsengard \\
        --start-money 4000 --drop-hero IsengardSaruman          # превью
    python tools/mapini/faction_patch.py --faction FactionIsengard \\
        --start-money 4000 --drop-hero IsengardSaruman --write   # запись
"""

from __future__ import annotations

import argparse
import importlib.util
import os
import shutil
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from sageini.manifest import apply_manifest, find_block_text  # noqa: E402

DEFAULT_MAP = os.path.join(os.environ.get('APPDATA', ''), 'My Rise of the Witch-king Files',
                           'Maps', 'helms deep ai')
DEFAULT_GAME = r'C:\RotWK'


def load_big():
    path = os.path.abspath(os.path.join(HERE, '..', 'big', 'big.py'))
    spec = importlib.util.spec_from_file_location('bfme_big_tool', path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules['bfme_big_tool'] = mod
    spec.loader.exec_module(mod)
    return mod


def read_text(path: str) -> str:
    with open(path, 'rb') as fh:
        raw = fh.read()
    for enc in ('utf-8-sig', 'cp1251', 'latin-1'):
        try:
            return raw.decode(enc)
        except UnicodeDecodeError:
            continue
    return raw.decode('latin-1', errors='replace')


def find_template(faction: str, game_dir: str | None, source_big: str | None,
                  source_dir: str | None) -> tuple[str, str]:
    """Вернуть (текст блока PlayerTemplate <faction>, откуда он взялся)."""
    marker = f'PlayerTemplate {faction}'

    def scan_file(path: str):
        text = read_text(path)
        if marker in text:
            block = find_block_text(text, faction, 'PlayerTemplate')
            if block:
                return block, path
        return None

    if source_dir:
        for dirpath, _dirs, files in os.walk(source_dir):
            for fn in files:
                if fn.lower().endswith(('.ini', '.inc')):
                    hit = scan_file(os.path.join(dirpath, fn))
                    if hit:
                        return hit
        raise SystemExit(f'в {source_dir} нет блока {marker}')

    if source_big:
        big = load_big()
        arch = big.BigArchive(source_big)
        for entry in arch.entries:
            if entry.ext not in ('ini', 'inc'):
                continue
            text = arch.read_entry(entry).decode('cp1251', errors='replace')
            if marker in text:
                block = find_block_text(text, faction, 'PlayerTemplate')
                if block:
                    return block, f'{source_big}::{entry.name}'
        raise SystemExit(f'в {source_big} нет блока {marker}')

    if not game_dir:
        raise SystemExit('нужен --game-dir, --source-big или --source-dir')
    big = load_big()
    best = None
    for dirpath, _dirs, files in os.walk(game_dir):
        for fn in files:
            if not fn.lower().endswith('.big'):
                continue
            path = os.path.join(dirpath, fn)
            try:
                arch = big.BigArchive(path)
            except Exception:
                continue
            for entry in arch.entries:
                if 'playertemplate' not in entry.name.lower():
                    continue
                text = arch.read_entry(entry).decode('cp1251', errors='replace')
                if marker in text:
                    block = find_block_text(text, faction, 'PlayerTemplate')
                    if block:
                        # архив мода весит больше ванильного: берём самый крупный
                        size = os.path.getsize(path)
                        if best is None or size > best[0]:
                            best = (size, block, f'{path}::{entry.name}')
    if best:
        return best[1], best[2]
    raise SystemExit(f'не нашёл {marker} ни в одном .big в {game_dir}')


def build_manifest(faction: str, start_money: str | None,
                   drop_heroes: list[str],
                   drop_ring: list[str] | None = None) -> dict:
    """Манифест под mapkit. Кольцевые герои по умолчанию убираются те же."""
    obj: dict = {'name': faction, 'block': 'PlayerTemplate', 'set': {}}
    if start_money:
        obj['set']['StartMoney'] = str(start_money)
    drops = [h for h in drop_heroes if h]
    ring = [h for h in (drop_ring or []) if h] or drops
    if drops or ring:
        obj['remove_tokens'] = {}
        if drops:
            obj['remove_tokens']['BuildableHeroesMP'] = drops
        if ring:
            obj['remove_tokens']['BuildableRingHeroesMP'] = ring
    return {'objects': [obj]}


def changed_keys(before: str, after: str) -> list[str]:
    """Какие ключи блока реально изменились (по строкам Key = Value)."""
    def pairs(text: str) -> dict[str, str]:
        out = {}
        for line in text.splitlines():
            s = line.strip()
            if '=' in s and not s.startswith(';'):
                k, v = s.split('=', 1)
                out[k.strip().lower()] = v.strip()
        return out

    a, b = pairs(before), pairs(after)
    return [k for k in b if a.get(k) != b[k]]


def merge_into_map_ini(map_text: str, faction: str, patch_block: str,
                       keys: list[str]) -> tuple[str, str]:
    """Перенести в map.ini только изменённые ключи блока фракции."""
    lines = map_text.replace('\r\n', '\n').replace('\r', '\n').split('\n')
    new_pairs = {}
    for line in patch_block.splitlines():
        s = line.strip()
        if '=' in s:
            k, v = s.split('=', 1)
            if k.strip().lower() in keys:
                new_pairs[k.strip()] = v.strip()

    start = None
    for i, line in enumerate(lines):
        if line.strip().lower() == f'playertemplate {faction}'.lower():
            start = i
            break

    if start is None:
        # блока нет — добавляем свой, только с нужными ключами
        block = [f'PlayerTemplate {faction}']
        block += [f'    {k} = {v}' for k, v in new_pairs.items()]
        block.append('End')
        if lines and lines[-1].strip():
            lines.append('')
        lines += block
        return '\n'.join(lines).rstrip('\n') + '\n', 'block_add'

    end = start
    depth = 0
    for i in range(start, len(lines)):
        s = lines[i].strip().lower()
        if s.endswith('end') and s.startswith(('behavior', 'module', 'end')):
            pass
        if s == 'end':
            if depth == 0:
                end = i
                break
            depth -= 1
        elif '= ' in lines[i] or '=' in lines[i]:
            pass
        # вложенные модули внутри PlayerTemplate встречаются редко, но учитываем
        if s.startswith(('behavior', 'module')) and '=' in s and 'moduletag' in s:
            depth += 1

    present = {}
    for i in range(start + 1, end):
        s = lines[i].strip()
        if '=' in s:
            k = s.split('=', 1)[0].strip().lower()
            present[k] = i

    added = 0
    for k, v in new_pairs.items():
        idx = present.get(k.lower())
        if idx is None:
            lines.insert(end, f'    {k} = {v}')
            end += 1
            added += 1
        else:
            lines[idx] = f'    {k} = {v}'
    return '\n'.join(lines), f'block_edit (добавлено строк: {added})'


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description='правка PlayerTemplate в map.ini по данным мода')
    ap.add_argument('--faction', default='FactionIsengard')
    ap.add_argument('--start-money')
    ap.add_argument('--drop-hero', action='append', default=[],
                    help='герой, которого убрать из BuildableHeroesMP (можно несколько)')
    ap.add_argument('--drop-ring-hero', action='append', default=[],
                    help='герой, которого убрать из BuildableRingHeroesMP')
    ap.add_argument('--map-dir', default=DEFAULT_MAP)
    ap.add_argument('--map-file', default='map.ini')
    ap.add_argument('--game-dir', default=DEFAULT_GAME)
    ap.add_argument('--source-big')
    ap.add_argument('--source-dir')
    ap.add_argument('--write', action='store_true',
                    help='без флага ничего не пишется: сначала смотрим, что изменится')
    args = ap.parse_args(argv)

    map_path = os.path.join(args.map_dir, args.map_file) if args.map_dir else args.map_file
    if not os.path.isfile(map_path):
        print(f'нет файла карты: {map_path}', file=sys.stderr)
        return 2

    base_block, origin = find_template(args.faction, args.game_dir,
                                       args.source_big, args.source_dir)
    print(f'шаблон фракции: {origin}')
    print('--- было в моде ---')
    print(base_block.rstrip())

    manifest = build_manifest(args.faction, args.start_money, args.drop_hero,
                              args.drop_ring_hero)
    patched_text, changes = apply_manifest(base_block, manifest)
    patched_block = find_block_text(patched_text, args.faction, 'PlayerTemplate') or patched_text
    print('--- станет ---')
    print(patched_block.rstrip())
    for c in changes:
        print(f'  {c.kind:8} {c.where} {c.detail}')

    keys = changed_keys(base_block, patched_block)
    if not keys:
        print('\nменять нечего: значения уже такие')
        return 0
    print(f'\nв map.ini пойдут ключи: {", ".join(keys)}')

    map_text = read_text(map_path)
    updated, how = merge_into_map_ini(map_text, args.faction, patched_block, keys)
    print(f'map.ini: {how}')
    diff_old = map_text.replace('\r\n', '\n').split('\n')
    diff_new = updated.split('\n')
    for line in diff_new:
        if line not in diff_old:
            print(f'  + {line.strip()}')

    if not args.write:
        print('\nничего не записано: добавь --write, если всё верно')
        return 0
    if updated.replace('\r\n', '\n') == map_text.replace('\r\n', '\n'):
        print('файл уже в нужном виде, ничего не пишу')
        return 0

    bak = f'{map_path}.{time.strftime("%Y%m%d-%H%M%S")}.bak'
    shutil.copy2(map_path, bak)
    print(f'бэкап: {bak}')
    with open(map_path, 'wb') as fh:
        fh.write(updated.replace('\n', '\r\n').encode('cp1251', errors='replace'))
    print(f'записано: {map_path}')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
