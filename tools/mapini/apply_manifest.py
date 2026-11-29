#!/usr/bin/env python3
"""CLI: применить манифест из git к map.ini на диске.

    python apply_manifest.py --manifest maps/helms-deep/map.manifest.json \
        --ini "C:\\...\\helms deep ai\\map.ini" [--check] [--dry-run]

Коды выхода:
    0  успешно (или изменений не требуется)
    1  ошибка валидации / файл не найден
    2  --check: манифест расходится с файлом (в CI = падение)
"""

from __future__ import annotations

import argparse
import difflib
import json
import os
import shutil
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from sageini.manifest import (  # noqa: E402
    apply_manifest, diff_summary, load_manifest, validate_manifest,
)


def read_text(path: str, encoding: str) -> str:
    with open(path, 'rb') as fh:
        return fh.read().decode(encoding, errors='replace')


def write_text(path: str, text: str, encoding: str) -> None:
    with open(path, 'wb') as fh:
        fh.write(text.encode(encoding, errors='replace'))


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description='apply a map.ini manifest')
    ap.add_argument('--manifest', required=True)
    ap.add_argument('--ini', required=True)
    ap.add_argument('--encoding', default='cp1251')
    ap.add_argument('--check', action='store_true', help='только проверить расхождение')
    ap.add_argument('--dry-run', action='store_true', help='показать дифф, не писать')
    ap.add_argument('--no-backup', action='store_true')
    args = ap.parse_args(argv)

    if not os.path.isfile(args.manifest):
        print(f'нет манифеста: {args.manifest}')
        return 1
    if not os.path.isfile(args.ini):
        print(f'нет map.ini: {args.ini}')
        return 1

    manifest = load_manifest(args.manifest)
    errors = validate_manifest(manifest)
    if errors:
        print('манифест невалиден:')
        for e in errors:
            print('  -', e)
        return 1

    original = read_text(args.ini, args.encoding)
    updated, changes = apply_manifest(original, manifest)

    print(f'манифест : {args.manifest}')
    print(f'файл     : {args.ini}')
    print(f'изменений: {len(changes)}')
    print(diff_summary(changes))

    if original == updated:
        print('файл уже соответствует манифесту')
        return 0

    diff = list(difflib.unified_diff(
        original.splitlines(), updated.splitlines(),
        fromfile='map.ini (сейчас)', tofile='map.ini (после манифеста)', lineterm='', n=2))
    print('\n'.join(diff[:400]))
    if len(diff) > 400:
        print(f'... дифф обрезан ({len(diff)} строк)')

    if args.check:
        return 2
    if args.dry_run:
        print('--dry-run: файл не изменён')
        return 0

    if not args.no_backup:
        stamp = time.strftime('%Y%m%d-%H%M%S')
        backup = f'{args.ini}.{stamp}.bak'
        shutil.copy2(args.ini, backup)
        print(f'бэкап    : {backup}')

    write_text(args.ini, updated, args.encoding)
    print('записано')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
