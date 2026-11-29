#!/usr/bin/env python3
"""mapkit — единая точка входа для агента на ПК.

    python cli.py sync   --map-dir "C:\\...\\helms deep ai" --src <репозиторий> --check
    python cli.py import --map-dir "C:\\...\\helms deep ai" --out maps/helms-deep
    python cli.py lint   --map-dir "C:\\...\\helms deep ai"
    python cli.py catalogue --game-dir "C:\\RotWK" --out data/bfme-catalogue.json

Почему отдельный CLI, а не PowerShell: вся логика правки/сверки живёт в одном
месте (sageini), агент вызывает её одной строкой, а те же команды работают в CI.
"""

from __future__ import annotations

import argparse
import difflib
import glob
import json
import os
import shutil
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from sageini import (  # noqa: E402
    apply_manifest, apply_str_manifest, dump, lint_map_ini, lint_str, parse,
    parse_str, validate_manifest,
)
from sageini.manifest import diff_summary, import_map, load_manifest, save_manifest  # noqa: E402

ENCODING = 'cp1251'


# --------------------------------------------------------------------- utils
def read_text(path: str) -> str:
    with open(path, 'rb') as fh:
        return fh.read().decode(ENCODING, errors='replace')


def write_text(path: str, text: str) -> int:
    data = text.encode(ENCODING, errors='replace')
    with open(path, 'wb') as fh:
        fh.write(data)
    return len(data)


def write_text_helper(path: str, text: str) -> int:
    os.makedirs(os.path.dirname(path) or '.', exist_ok=True)
    return write_text(path, text)


def backup(path: str, keep: int = 10) -> str | None:
    if not os.path.isfile(path):
        return None
    stamp = time.strftime('%Y%m%d-%H%M%S')
    dst = f'{path}.{stamp}.bak'
    shutil.copy2(path, dst)
    olds = sorted(glob.glob(f'{path}.*.bak'))
    for extra in olds[:-keep]:
        try:
            os.remove(extra)
        except OSError:
            pass
    return dst


def jprint(obj) -> None:
    print(json.dumps(obj, ensure_ascii=False, indent=2))


# ------------------------------------------------------------------- verdicts
def _finding(level: str, message: str, line: int = 0, hint: str = '') -> dict:
    return {'level': level, 'message': message, 'line': line, 'hint': hint}


def lint_to_json(diags, kind: str) -> list[dict]:
    return [{'kind': kind, **_finding(d.level, d.message, d.line, d.hint)} for d in diags]


# --------------------------------------------------------------------- lint --
def cmd_lint(args) -> int:
    ini = os.path.join(args.map_dir, args.ini or 'map.ini')
    strf = os.path.join(args.map_dir, args.str or 'map.str')
    report = {'map_dir': args.map_dir, 'findings': [], 'ok': True}

    if os.path.isfile(ini):
        text = read_text(ini)
        doc = parse(text)
        report['ini'] = {'path': ini, 'lines': text.count('\n') + 1,
                         'blocks': len(doc.blocks), 'roundtrip_exact': dump(doc) == text}
        findings = lint_to_json(lint_map_ini(doc), 'map.ini')
        report['findings'] += findings
    else:
        report['findings'].append(_finding('error', f'нет файла {ini}'))
        report['ini'] = None

    if os.path.isfile(strf):
        stext = read_text(strf)
        sf = parse_str(stext)
        report['str'] = {'path': strf, 'labels': len(sf.entries)}
        report['findings'] += lint_to_json(lint_str(sf), 'map.str')
    else:
        report['str'] = None

    errors = [f for f in report['findings'] if f['level'] == 'error']
    report['ok'] = not errors
    report['counts'] = {
        lvl: len([f for f in report['findings'] if f['level'] == lvl])
        for lvl in ('error', 'warning', 'info')
    }

    if args.json:
        jprint(report)
    else:
        print(f'карта: {args.map_dir}')
        if report['ini']:
            i = report['ini']
            print(f"  map.ini: {i['lines']} строк, блоков {i['blocks']}, "
                  f"round-trip {'OK' if i['roundtrip_exact'] else 'СЛОМАН'}")
        if report['str']:
            print(f"  map.str: {report['str']['labels']} меток")
        for f in report['findings']:
            loc = f'стр {f["line"]}: ' if f['line'] else ''
            print(f'  [{f["level"]}] {loc}{f["message"]}')
            if f['hint']:
                print(f'         подсказка: {f["hint"]}')
        c = report['counts']
        print(f"итог: ошибок {c['error']}, предупреждений {c['warning']}, инфо {c['info']}")
    return 0 if report['ok'] else 1


# --------------------------------------------------------------------- sync --
def cmd_sync(args) -> int:
    src = args.src
    map_src = os.path.join(src, 'maps', args.map_name) if args.map_name else src
    manifest_path = os.path.join(map_src, 'map.manifest.json')
    str_manifest_path = os.path.join(map_src, 'str.manifest.json')

    if not os.path.isfile(manifest_path):
        jprint({'status': 'error', 'message': f'нет манифеста {manifest_path}'})
        return 1

    manifest = load_manifest(manifest_path)
    errors = validate_manifest(manifest)
    if errors:
        jprint({'status': 'error', 'message': 'манифест невалиден', 'errors': errors})
        return 1

    ini_path = os.path.join(args.map_dir, args.ini or 'map.ini')
    if not os.path.isfile(ini_path):
        jprint({'status': 'error', 'message': f'нет файла {ini_path}'})
        return 1

    original = read_text(ini_path)
    updated, changes = apply_manifest(original, manifest)

    out = {
        'status': 'ok',
        'map_name': manifest.get('map') or args.map_name,
        'ini': ini_path,
        'changed': updated != original,
        'changes': [str(c) for c in changes],
        'findings': [],
        'backup': None,
        'written': False,
    }

    if updated != original:
        diff = list(difflib.unified_diff(original.splitlines(), updated.splitlines(),
                                         fromfile='сейчас', tofile='манифест',
                                         lineterm='', n=1))
        out['diff'] = diff[:300]

    # map.str
    if os.path.isfile(str_manifest_path):
        str_path = os.path.join(args.map_dir, args.str or 'map.str')
        sm = load_manifest(str_manifest_path)
        if os.path.isfile(str_path):
            before = read_text(str_path)
            after, schanges = apply_str_manifest(before, sm)
            out['str'] = {'path': str_path, 'changed': after != before,
                          'changes': schanges}
            if after != before:
                if not args.check and not args.dry_run:
                    out['str_backup'] = backup(str_path)
                    write_text(str_path, after)
                out['changed'] = True
        else:
            out['str'] = {'path': str_path, 'missing': True}

    if args.check:
        out['written'] = False
    elif args.dry_run:
        out['written'] = False
    elif out['changed']:
        b = backup(ini_path)
        size = write_text(ini_path, updated)
        out['backup'] = b
        out['written'] = True
        out['size'] = size
        diags = lint_map_ini(parse(updated))
        out['findings'] = lint_to_json(diags, 'map.ini')
        errors = [f for f in out['findings'] if f['level'] == 'error']
        if errors:
            # откатываем: синтаксически битый map.ini ломает загрузку карты
            shutil.copy2(b, ini_path)
            out['status'] = 'rolled_back'
            out['written'] = False
            out['message'] = 'после правки остались ошибки — файл восстановлен из бэкапа'
    else:
        out['written'] = False

    if args.json or True:
        jprint(out)
    if out['status'] == 'error':
        return 1
    if args.check and out['changed']:
        return 2
    return 0


# ------------------------------------------------------------------- import --
def cmd_import(args) -> int:
    ini_path = os.path.join(args.map_dir, args.ini or 'map.ini')
    str_path = os.path.join(args.map_dir, args.str or 'map.str')
    if not os.path.isfile(ini_path):
        jprint({'status': 'error', 'message': f'нет файла {ini_path}'})
        return 1
    os.makedirs(args.out, exist_ok=True)

    text = read_text(ini_path)
    selected = None
    if args.objects:
        selected = [o.strip() for o in args.objects.split(',') if o.strip()]
        if os.path.isfile(args.objects):          # путь к файлу со списком имён
            with open(args.objects, 'r', encoding='utf-8') as fh:
                selected = [ln.strip() for ln in fh if ln.strip() and not ln.startswith('#')]
    manifest = import_map(text, selected)
    manifest['map'] = args.map_name or os.path.basename(args.map_dir)
    save_manifest(manifest, os.path.join(args.out, 'map.manifest.json'))

    result = {
        'status': 'ok',
        'out': os.path.join(args.out, 'map.manifest.json'),
        'objects': len(manifest.get('objects', [])),
        'ini_lines': text.count('\n') + 1,
    }

    if os.path.isfile(str_path):
        sf = parse_str(read_text(str_path))
        labels = {e.label: e.text for e in sf.entries}
        save_manifest({'map': manifest['map'], 'labels': labels},
                      os.path.join(args.out, 'str.manifest.json'))
        result['labels'] = len(labels)

    if args.copy_raw:
        raw_dir = os.path.join(args.out, 'raw')
        os.makedirs(raw_dir, exist_ok=True)
        for f in (ini_path, str_path):
            if os.path.isfile(f):
                shutil.copy2(f, os.path.join(raw_dir, os.path.basename(f)))
        result['raw'] = raw_dir

    jprint(result)
    return 0


# ---------------------------------------------------------------- catalogue --
def iter_ini_sources(game_dir: str):
    """Все INI: сначала из распакованной папки, потом прямо из .big архивов.

    Читать INI из архивов без распаковки быстрее и не мусорит на диске,
    поэтому это режим по умолчанию (--from-big / --no-big управляют).
    """
    for sub in ('extracted/data/ini', 'extracted/ini', 'extracted/data', 'data/ini', 'ini'):
        p = os.path.join(game_dir, sub.replace('/', os.sep))
        if os.path.isdir(p):
            for dirpath, _d, files in os.walk(p):
                for fn in files:
                    if fn.lower().endswith('.ini'):
                        yield os.path.join(dirpath, fn)

    big_mod = load_big()
    if big_mod is None:
        return

    for dirpath, _d, files in os.walk(game_dir):
        for fn in files:
            if not fn.lower().endswith('.big'):
                continue
            archive = os.path.join(dirpath, fn)
            try:
                a = big_mod.BigArchive(archive)
            except Exception:
                continue
            for e in a.entries:
                if e.ext == 'ini':
                    yield ('big', archive, e)


_BIG_CACHE: dict[str, object] = {}


def load_big():
    """Импорт tools/big/big.py лениво и один раз."""
    try:
        import importlib.util
        big_path = os.path.abspath(os.path.join(HERE, '..', 'big', 'big.py'))
        if 'bfme_big' in sys.modules:
            return sys.modules['bfme_big']
        spec = importlib.util.spec_from_file_location('bfme_big', big_path)
        mod = importlib.util.module_from_spec(spec)
        sys.modules['bfme_big'] = mod      # dataclasses ищет модуль в sys.modules
        spec.loader.exec_module(mod)
        return mod
    except Exception:
        return None


def _read_source(source):
    if isinstance(source, tuple):
        _tag, archive, entry = source
        arch = _BIG_CACHE.get(archive)
        if arch is None:
            mod = load_big()
            if mod is None:
                raise RuntimeError('нет tools/big/big.py')
            arch = mod.BigArchive(archive)
            _BIG_CACHE[archive] = arch
        return arch.read_entry(entry).decode(ENCODING, errors='replace')
    return read_text(source)


def cmd_catalogue(args) -> int:
    """Собрать каталог объектов/оружий/командсетов игры (для линта и поиска)."""
    found = {'objects': set(), 'weapons': set(), 'commandsets': set(), 'files': 0}
    per_source: dict[str, dict] = {}

    for source in iter_ini_sources(args.game_dir):
        text = None
        try:
            text = _read_source(source)
        except Exception:
            continue
        if text is None:
            continue
        found['files'] += 1
        label = source[1] if isinstance(source, tuple) else os.path.basename(source)
        bag = per_source.setdefault(label, {'objects': 0, 'weapons': 0, 'commandsets': 0})
        for line in text.splitlines():
                    s = line.strip()
                    if s.startswith(';') or not s:
                        continue
                    parts = s.split()
                    if len(parts) != 2:
                        continue
                    head = parts[0].lower()
                    if head == 'object':
                        found['objects'].add(parts[1]); bag['objects'] += 1
                    elif head == 'weapon':
                        found['weapons'].add(parts[1]); bag['weapons'] += 1
                    elif head == 'commandset':
                        found['commandsets'].add(parts[1]); bag['commandsets'] += 1

    data = {k: sorted(v) for k, v in found.items() if isinstance(v, set)}
    data['files'] = found['files']
    data['source'] = args.game_dir
    data['per_archive'] = per_source
    os.makedirs(os.path.dirname(args.out) or '.', exist_ok=True)
    with open(args.out, 'w', encoding='utf-8') as fh:
        json.dump(data, fh, ensure_ascii=False, indent=1)
    jprint({'status': 'ok', 'out': args.out, 'files': found['files'],
            'objects': len(found['objects']), 'weapons': len(found['weapons']),
            'commandsets': len(found['commandsets'])})
    return 0



# ------------------------------------------------------------------ search --
def _iter_roots(game_dir: str, extra_roots: list[str]):
    yield from iter_ini_sources(game_dir)
    for root in extra_roots:
        if not os.path.isdir(root):
            continue
        for dirpath, _d, files in os.walk(root):
            for fn in files:
                if fn.lower().endswith(('.ini', '.str')):
                    yield os.path.join(dirpath, fn)


def _source_name(source) -> str:
    if isinstance(source, tuple):
        _tag, archive, entry = source
        return f'{os.path.basename(archive)}::{entry.name}'
    return source


def cmd_search(args) -> int:
    """Поиск внутри INI/STR игры — в том числе прямо в .big, без распаковки."""
    import re
    pattern = re.compile(args.pattern, re.IGNORECASE)
    hits = []
    scanned = 0
    for source in _iter_roots(args.game_dir, args.extra_root or []):
        if args.grep and args.grep.lower() not in _source_name(source).lower():
            continue
        try:
            text = _read_source(source)
        except Exception:
            continue
        scanned += 1
        lines = text.splitlines()
        for i, line in enumerate(lines):
            if pattern.search(line):
                ctx_from = max(0, i - args.context)
                ctx_to = min(len(lines), i + args.context + 1)
                hits.append({
                    'file': _source_name(source),
                    'line': i + 1,
                    'text': line.rstrip(),
                    'context': [l.rstrip() for l in lines[ctx_from:ctx_to]],
                })
                if len(hits) >= args.limit:
                    break
        if len(hits) >= args.limit:
            break

    out = {'status': 'ok', 'pattern': args.pattern, 'scanned': scanned,
           'hits': hits, 'truncated': len(hits) >= args.limit}
    if args.json:
        jprint(out)
    else:
        if not hits:
            print(f'ничего не найдено ({scanned} файлов просмотрено)')
        for h in hits:
            print(f"{h['file']}:{h['line']}: {h['text']}")
            if args.context and args.json:
                for c in h['context']:
                    print(f'        {c}')
        print(f'--- {len(hits)} совпадений в {scanned} файлах', file=sys.stderr)
    return 0


def cmd_get(args) -> int:
    """Вытащить конкретные файлы из .big (или с диска) в папку — для чтения."""
    os.makedirs(args.out, exist_ok=True)
    import fnmatch
    norm = lambda v: v.replace('\\', '/').lstrip('/').lower()   # noqa: E731
    wanted = [norm(w) for w in (args.name or [])]
    patterns = [norm(p) for p in (args.pattern or [])]
    saved = []

    for source in _iter_roots(args.game_dir, args.extra_root or []):
        name = _source_name(source)
        inner = name.split('::', 1)[1] if '::' in name else os.path.basename(name)
        low = norm(inner)
        match = low in wanted or any(fnmatch.fnmatch(low, p) for p in patterns)
        if not match:
            continue
        try:
            text = _read_source(source)
        except Exception:
            continue
        flavour = name.split('::')[0] if '::' in name else 'loose'
        dst_dir = os.path.join(args.out, os.path.splitext(os.path.basename(flavour))[0])
        parts = [p for p in inner.replace('\\', '/').split('/') if p not in ('', '.', '..')]
        dst = os.path.join(dst_dir, *parts)
        write_text_helper(dst, text)
        saved.append(dst)

    jprint({'status': 'ok', 'saved': saved, 'count': len(saved)})
    return 0 if saved else 1


def cmd_batch(args) -> int:
    """Выполнить набор действий из JSON-файла одной командой агента.

    Формат:
        {"steps": [
            {"op": "search",  "pattern": "...", "grep": "object", "extra_root": []},
            {"op": "get",     "pattern": ["data/ini/object/*.ini"]},
            {"op": "lint",    "map_dir": "..."},
            {"op": "catalogue", "out": "data/bfme-catalogue.json"},
            {"op": "import",  "map_dir": "...", "out": "...", "map_name": "..."}
        ]}

    Зачем: агент в песочнице шлёт один файл, а не шлейф из десяти команд —
    меньше коммитов в repo и меньше перезапусков polling-цикла.
    """
    if not os.path.isfile(args.file):
        jprint({'status': 'error', 'message': f'нет файла {args.file}'})
        return 1
    with open(args.file, 'r', encoding='utf-8') as fh:
        spec = json.load(fh)

    results = []
    code = 0
    for i, step in enumerate(spec.get('steps', [])):
        op = step.get('op')
        argv = []
        if op == 'search':
            argv = ['search', '--game-dir', step.get('game_dir', args.game_dir),
                    '--pattern', step['pattern']]
            if step.get('grep'):
                argv += ['--grep', step['grep']]
            if step.get('limit'):
                argv += ['--limit', str(step['limit'])]
            for r in step.get('extra_root', []):
                argv += ['--extra-root', r]
        elif op == 'get':
            argv = ['get', '--game-dir', step.get('game_dir', args.game_dir),
                    '--out', step['out']]
            for n in step.get('name', []):
                argv += ['--name', n]
            for ptn in step.get('pattern', []):
                argv += ['--pattern', ptn]
            for r in step.get('extra_root', []):
                argv += ['--extra-root', r]
        elif op == 'lint':
            argv = ['lint', '--map-dir', step['map_dir']]
        elif op == 'catalogue':
            argv = ['catalogue', '--game-dir', step.get('game_dir', args.game_dir),
                    '--out', step.get('out', 'data/bfme-catalogue.json')]
        elif op == 'import':
            argv = ['import', '--map-dir', step['map_dir'], '--out', step['out'],
                    '--map-name', step.get('map_name', '')]
        elif op == 'sync':
            argv = ['sync', '--map-dir', step['map_dir'], '--src', step['src'],
                    '--map-name', step.get('map_name', '')]
        else:
            results.append({'op': op, 'status': 'unknown'})
            continue

        print(f'--- шаг {i}: {op}', file=sys.stderr)
        rc = main(argv)
        results.append({'op': op, 'exit': rc})
        if rc not in (0, 2):
            code = rc
    jprint({'status': 'ok' if code == 0 else 'error', 'steps': results})
    return code

# ---------------------------------------------------------------- entrypoint --
def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(prog='mapkit', description='BFME map.ini toolchain')
    ap.add_argument('--json', action='store_true', help='машинный вывод (по умолчанию для sync)')
    sub = ap.add_subparsers(dest='cmd', required=True)

    p = sub.add_parser('lint', help='проверить map.ini / map.str на диске')
    p.add_argument('--map-dir', required=True)
    p.add_argument('--ini', default='map.ini')
    p.add_argument('--str', default='map.str')
    p.set_defaults(func=cmd_lint)

    p = sub.add_parser('sync', help='привести map.ini в соответствие с манифестом')
    p.add_argument('--map-dir', required=True)
    p.add_argument('--src', required=True, help='папка репозитория (где maps/)')
    p.add_argument('--map-name', default='helms-deep')
    p.add_argument('--ini', default='map.ini')
    p.add_argument('--str', default='map.str')
    p.add_argument('--check', action='store_true', help='только сверить, код 2 при расхождении')
    p.add_argument('--dry-run', action='store_true')
    p.set_defaults(func=cmd_sync)

    p = sub.add_parser('import', help='снять манифест с существующего map.ini')
    p.add_argument('--map-dir', required=True)
    p.add_argument('--out', required=True)
    p.add_argument('--map-name', default='')
    p.add_argument('--objects', default='', help='список имён через запятую или путь к файлу')
    p.add_argument('--ini', default='map.ini')
    p.add_argument('--str', default='map.str')
    p.add_argument('--copy-raw', action='store_true')
    p.set_defaults(func=cmd_import)

    p = sub.add_parser('batch', help='выполнить набор действий из JSON')
    p.add_argument('--file', required=True)
    p.add_argument('--game-dir', default='C:\\RotWK')
    p.set_defaults(func=cmd_batch)

    p = sub.add_parser('search', help='поиск по INI/STR игры, включая .big без распаковки')
    p.add_argument('--game-dir', required=True)
    p.add_argument('--pattern', required=True, help='регулярное выражение')
    p.add_argument('--grep', default='', help='фильтр по имени файла')
    p.add_argument('--context', type=int, default=0)
    p.add_argument('--limit', type=int, default=60)
    p.add_argument('--extra-root', action='append', default=[],
                   help='доп. папка (например, My Rise of the Witch-king Files)')
    p.set_defaults(func=cmd_search)

    p = sub.add_parser('get', help='вытащить файл(ы) из .big в папку')
    p.add_argument('--game-dir', required=True)
    p.add_argument('--name', action='append', default=[], help='точное имя внутри архива')
    p.add_argument('--pattern', action='append', default=[], help='маска, например data/ini/object/*.ini')
    p.add_argument('--out', required=True)
    p.add_argument('--extra-root', action='append', default=[])
    p.set_defaults(func=cmd_get)

    p = sub.add_parser('catalogue', help='каталог объектов из папки игры (включая .big)')
    p.add_argument('--game-dir', required=True)
    p.add_argument('--out', default='data/bfme-catalogue.json')
    p.set_defaults(func=cmd_catalogue)
    return ap


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    return args.func(args)


if __name__ == '__main__':
    raise SystemExit(main())
