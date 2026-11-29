#!/usr/bin/env python3
"""Собрать патч-архив `.big` с правками PlayerTemplate/Object.

Зачем: `map.ini` действует только на одну карту. Чтобы правка (например
стартовые деньги Изенгарда) работала везде, её надо положить в `.big` мода —
тогда движок прочитает INI после ванильных.

Использование:
    python apply_to_big.py --manifest maps/helms-deep/map.manifest.json \\
        --source-big "C:\\RotWK\\_patch_ennorath.big" \\
        --out-ini "C:\\RotWK\\data\\ini\\bfme_map_patch.ini" \\
        --out-big "C:\\RotWK\\_patch_map_bfme.big" [--dry-run]

Что делает:
  1) читает исходные INI из большого .big (или из папки, если --source-dir);
  2) применяет манифест (тот же, что для map.ini);
  3) пишет собранный патч в отдельный файл и, при желании, упаковывает в .big
     рядом с игрой.

Осторожно: мод — это тоже файлы игры. Всегда сначала --dry-run и смотреть,
что попадёт в патч. Бэкапы существующих файлов делаются автоматически.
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

from sageini.manifest import apply_manifest, build_patch_inis, load_manifest, validate_manifest  # noqa: E402


def load_big_module():
    path = os.path.abspath(os.path.join(HERE, '..', 'big', 'big.py'))
    spec = importlib.util.spec_from_file_location('bfme_big_tool', path)
    mod = importlib.util.module_from_spec(spec)
    sys.modules['bfme_big_tool'] = mod        # dataclasses ищет модуль в sys.modules
    spec.loader.exec_module(mod)
    return mod


def find_ini_text(source_big: str | None, source_dir: str | None,
                  targets: list[str]) -> tuple[str, str]:
    """Достать текст INI, в котором есть нужные блоки. Возвращает (текст, откуда)."""
    big = load_big_module() if source_big else None

    def scan(text: str):
        for t in targets:
            kind = 'PlayerTemplate' if t.lower().startswith('faction') else 'Object'
            if f'{kind} {t}' in text:
                return True
        return False

    if source_big:
        archive = big.BigArchive(source_big)
        best = None
        for entry in archive.entries:
            if entry.ext != 'ini':
                continue
            text = archive.read_entry(entry).decode('cp1251', errors='replace')
            if scan(text):
                score = sum(1 for t in targets if t in text)
                if best is None or score > best[0]:
                    best = (score, text, f'{source_big}::{entry.name}')
        if best:
            return best[1], best[2]
        raise SystemExit(f'в {source_big} не нашёл ни одного из блоков: {targets}')

    if source_dir:
        best = None
        for dirpath, _d, files in os.walk(source_dir):
            for fn in files:
                if not fn.lower().endswith('.ini'):
                    continue
                full = os.path.join(dirpath, fn)
                text = open(full, 'rb').read().decode('cp1251', errors='replace')
                if scan(text):
                    score = sum(1 for t in targets if t in text)
                    if best is None or score > best[0]:
                        best = (score, text, full)
        if best:
            return best[1], best[2]
        raise SystemExit(f'в {source_dir} не нашёл нужных блоков: {targets}')

    raise SystemExit('нужен --source-big или --source-dir')


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description='собрать патч .big из манифеста')
    ap.add_argument('--manifest', required=True)
    ap.add_argument('--source-big')
    ap.add_argument('--source-dir')
    ap.add_argument('--targets', default='',
                    help='через запятую: имена блоков (FactionIsengard, GondorFighter)')
    ap.add_argument('--out-ini')
    ap.add_argument('--out-big')
    ap.add_argument('--dry-run', action='store_true')
    args = ap.parse_args(argv)

    manifest = load_manifest(args.manifest)
    errors = validate_manifest(manifest)
    if errors:
        print('манифест невалиден:', *errors, sep='\n  ')
        return 1

    targets = [t.strip() for t in args.targets.split(',') if t.strip()]
    if not targets:
        targets = [o.get('name', '') for o in manifest.get('objects', [])]

    text, origin = find_ini_text(args.source_big, args.source_dir, targets)
    print(f'источник INI: {origin}')

    templates = [t for t in targets if t.lower().startswith('faction')]
    objects = [t for t in targets if not t.lower().startswith('faction')]
    files = build_patch_inis(text, manifest, patch_objects=objects, patch_templates=templates)

    # предпросмотр изменений именно для этих блоков
    updated, changes = apply_manifest(text, manifest)
    print(f'изменений: {len(changes)}')
    for c in changes:
        if str(c).split()[1] in targets or c.kind in ('block_add', 'noop'):
            print('  ', c)

    for name, content in files.items():
        print(f'\n--- {name} ({len(content)} символов)')
        print(content[:2000])
        if args.dry_run:
            continue
        out = args.out_ini or os.path.join('data', name.replace('/', os.sep))
        parent = os.path.dirname(out)
        if parent and not os.path.isdir(parent):
            os.makedirs(parent, exist_ok=True)
        if os.path.isfile(out):
            bak = f'{out}.{time.strftime("%Y%m%d-%H%M%S")}.bak'
            shutil.copy2(out, bak)
            print(f'бэкап: {bak}')
        with open(out, 'wb') as fh:
            fh.write(content.encode('cp1251', errors='replace'))
        print(f'записано: {out}')

        if args.out_big:
            big = load_big_module()
            payload = {name.replace('/', '\\'): content.encode('cp1251', errors='replace')}
            if os.path.isfile(args.out_big):
                bak = f'{args.out_big}.{time.strftime("%Y%m%d-%H%M%S")}.bak'
                shutil.copy2(args.out_big, bak)
                print(f'бэкап архива: {bak}')
            size = big.create_archive(args.out_big, payload)
            print(f'собран архив: {args.out_big} ({size} байт)')

    if args.dry_run:
        print('\n--dry-run: на диске ничего не изменено')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
