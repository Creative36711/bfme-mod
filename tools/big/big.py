#!/usr/bin/env python3
"""BFME / RotWK .BIG archives — чтение и распаковка без внешних утилит.

Формат (проверено по OpenSAGE `BigArchive`):
    "BIGF" | "BIG4"     4 байта, четыре символа
    size                uint32 BE  — полный размер архива
    numEntries          uint32 BE
    firstFileOffset     uint32 BE
    далее numEntries записей: offset uint32 BE, size uint32 BE, name (ASCII, \\0)
    после записей — число (uint32 BE) и список архивов-«соседей» (для BIG4/патчей)

Данные не сжаты: файл = срез байтов по offset/size. Писать BIG4 не нужно, но
собирать «патч-архив» (только изменённые INI) добавим, если понадобится.

Использование:
    python big.py list  <архив.big> [--grep ini] [--csv]
    python big.py info  <архив.big>
    python big.py extract <архив.big> --out <папка> [--filter ini] [--grep data/ini]
    python big.py cat   <архив.big> <имя_внутри>
    python big.py list-all <папка> [--json]
"""

from __future__ import annotations

import json
import os
import struct
import sys
from dataclasses import dataclass


class BigError(Exception):
    pass


@dataclass
class Entry:
    name: str
    offset: int
    size: int

    @property
    def ext(self) -> str:
        base = self.name.replace('\\', '/').rsplit('/', 1)[-1]
        return base.rsplit('.', 1)[-1].lower() if '.' in base else ''


class BigArchive:
    def __init__(self, path: str):
        self.path = path
        self.entries: list[Entry] = []
        self.version = ''
        self.declared_size = 0
        self.first_file_offset = 0
        self._read()

    def _read(self) -> None:
        size = os.path.getsize(self.path)
        with open(self.path, 'rb') as fh:
            head = fh.read(4)
            if head not in (b'BIGF', b'BIG4'):
                raise BigError(f'{self.path}: не BIG-архив (первые байты {head!r})')
            self.version = head.decode('ascii')
            self.declared_size, count, self.first_file_offset = struct.unpack('>III', fh.read(12))

            # защита от мусорных заголовков
            if count > 5_000_000 or count * 12 > size:
                raise BigError(f'{self.path}: подозрительный заголовок (записей {count})')

            for _ in range(count):
                raw = fh.read(8)
                if len(raw) < 8:
                    raise BigError(f'{self.path}: внезапный конец таблицы записей')
                offset, length = struct.unpack('>II', raw)
                name_bytes = bytearray()
                while True:
                    b = fh.read(1)
                    if not b:
                        raise BigError(f'{self.path}: имя записи не завершено')
                    if b == b'\x00':
                        break
                    name_bytes += b
                self.entries.append(Entry(name_bytes.decode('latin-1'), offset, length))

    # ---------------------------------------------------------------- data --
    def read_entry(self, entry: Entry) -> bytes:
        with open(self.path, 'rb') as fh:
            if entry.offset + entry.size > os.path.getsize(self.path):
                raise BigError(f'{entry.name}: срез за пределами файла')
            fh.seek(entry.offset)
            return fh.read(entry.size)

    def find(self, name: str) -> Entry | None:
        target = name.replace('/', '\\').lower()
        for e in self.entries:
            if e.name.replace('/', '\\').lower() == target:
                return e
        return None

    # -------------------------------------------------------------- extract --
    def extract(self, out_dir: str, flt: str | None = None,
                grep: str | None = None) -> tuple[int, int]:
        written = skipped = 0
        for e in self.entries:
            if flt and e.ext != flt.lower().lstrip('.'):
                skipped += 1
                continue
            if grep and grep.lower() not in e.name.lower():
                skipped += 1
                continue
            rel = e.name.replace('\\', '/').lstrip('/')
            # защита от path traversal в именах внутри архива
            parts = [p for p in rel.split('/') if p not in ('', '.', '..')]
            if not parts:
                skipped += 1
                continue
            dst = os.path.join(out_dir, *parts)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            with open(dst, 'wb') as fh:
                fh.write(self.read_entry(e))
            written += 1
        return written, skipped


# ------------------------------------------------------------------ helpers --
def human(n: int) -> str:
    for unit in ('B', 'KB', 'MB', 'GB'):
        if n < 1024:
            return f'{n:.0f}{unit}' if unit == 'B' else f'{n:.1f}{unit}'
        n /= 1024
    return f'{n:.1f}TB'


def cmd_info(args) -> int:
    a = BigArchive(args.archive)
    total = sum(e.size for e in a.entries)
    print(f'архив   : {a.path}')
    print(f'версия  : {a.version}')
    print(f'размер  : {human(os.path.getsize(a.path))} (заявлено {human(a.declared_size)})')
    print(f'записей : {len(a.entries)}')
    print(f'данные  : {human(total)}')
    exts: dict[str, int] = {}
    for e in a.entries:
        exts[e.ext] = exts.get(e.ext, 0) + 1
    top = sorted(exts.items(), key=lambda kv: -kv[1])[:12]
    print('по типам: ' + ', '.join(f'{k or "—"}={v}' for k, v in top))
    return 0


def cmd_list(args) -> int:
    a = BigArchive(args.archive)
    rows = [e for e in a.entries
            if (not args.filter or e.ext == args.filter.lower().lstrip('.'))
            and (not args.grep or args.grep.lower() in e.name.lower())]
    for e in rows:
        print(f'{e.size:>9}  {e.name}')
    print(f'--- {len(rows)} из {len(a.entries)}', file=sys.stderr)
    if args.json:
        print(json.dumps([e.__dict__ for e in rows], ensure_ascii=False))
    return 0


def cmd_extract(args) -> int:
    a = BigArchive(args.archive)
    w, s = a.extract(args.out, args.filter, args.grep)
    print(f'распаковано {w}, пропущено {s} -> {args.out}')
    return 0


def cmd_cat(args) -> int:
    a = BigArchive(args.archive)
    e = a.find(args.name)
    if not e:
        print(f'нет файла {args.name} в архиве', file=sys.stderr)
        return 1
    data = a.read_entry(e)
    enc = args.encoding or 'cp1251'
    sys.stdout.write(data.decode(enc, errors='replace'))
    return 0


def cmd_list_all(args) -> int:
    out = []
    for root, _dirs, files in os.walk(args.folder):
        for fn in files:
            if not fn.lower().endswith('.big'):
                continue
            p = os.path.join(root, fn)
            try:
                a = BigArchive(p)
            except BigError as exc:
                out.append({'path': p, 'error': str(exc)})
                continue
            exts: dict[str, int] = {}
            for e in a.entries:
                exts[e.ext] = exts.get(e.ext, 0) + 1
            out.append({
                'path': p,
                'version': a.version,
                'size': os.path.getsize(p),
                'entries': len(a.entries),
                'exts': dict(sorted(exts.items(), key=lambda kv: -kv[1])[:8]),
                'has_ini': any(e.ext == 'ini' for e in a.entries),
            })
    out.sort(key=lambda r: -r.get('size', 0))
    if args.json:
        print(json.dumps(out, ensure_ascii=False, indent=1))
    else:
        for r in out:
            if 'error' in r:
                print(f'[ошибка] {r["path"]}: {r["error"]}')
                continue
            ini = 'INI' if r['has_ini'] else '   '
            print(f'{human(r["size"]):>8} {r["entries"]:>6} {r["version"]} {ini}  {r["path"]}')
    return 0


# ------------------------------------------------------------------- writing --
def create_archive(path: str, files: dict[str, bytes], version: bytes = b'BIGF',
                   force: bool = False) -> int:
    """Собрать BIGF/BIG4 из словаря {имя_в_архиве: байты}.

    Формат записи обратен чтению: заголовок, таблица (offset,size,name\0),
    затем данные подряд. Для map.ini это не нужно, для «патч-архива INI» — да.
    """
    if os.path.exists(path) and not force:
        raise BigError(f'{path} уже существует (force=True чтобы перезаписать)')
    names = list(files)
    header_len = 16
    table_len = sum(8 + len(n.encode('latin-1', errors='replace')) + 1 for n in names)
    offset = header_len + table_len
    payload = bytearray()
    rows = []
    for n in names:
        data = files[n]
        rows.append((offset + len(payload), len(data), n))
        payload += data
    total = offset + len(payload)
    with open(path, 'wb') as fh:
        fh.write(version)
        fh.write(struct.pack('>III', total, len(names), offset))
        for off, length, n in rows:
            fh.write(struct.pack('>II', off, length))
            fh.write(n.encode('latin-1', errors='replace') + b'\x00')
        fh.write(bytes(payload))
    return total


def cmd_create(args) -> int:
    """Создать архив из папки: python big.py create out.big --from папка"""
    root = args.from_dir
    files: dict[str, bytes] = {}
    for dirpath, _dirs, filenames in os.walk(root):
        for fn in filenames:
            full = os.path.join(dirpath, fn)
            rel = os.path.relpath(full, root).replace('/', '\\')
            with open(full, 'rb') as fh:
                files[rel] = fh.read()
    if not files:
        print(f'в {root} нет файлов', file=sys.stderr)
        return 1
    if os.path.exists(args.archive) and not args.force:
        print(f'{args.archive} уже существует (--force чтобы перезаписать)', file=sys.stderr)
        return 1
    size = create_archive(args.archive, files, force=args.force)
    print(f'создан {args.archive}: {len(files)} файлов, {human(size)}')
    return 0


def build_parser():
    import argparse
    ap = argparse.ArgumentParser(prog='big', description='.BIG архивы BFME/RotWK')
    sub = ap.add_subparsers(dest='cmd', required=True)

    p = sub.add_parser('info')
    p.add_argument('archive')
    p.set_defaults(func=cmd_info)

    p = sub.add_parser('list')
    p.add_argument('archive')
    p.add_argument('--filter', help='расширение, например ini')
    p.add_argument('--grep', help='подстрока в имени')
    p.add_argument('--json', action='store_true')
    p.set_defaults(func=cmd_list)

    p = sub.add_parser('extract')
    p.add_argument('archive')
    p.add_argument('--out', required=True)
    p.add_argument('--filter')
    p.add_argument('--grep')
    p.set_defaults(func=cmd_extract)

    p = sub.add_parser('cat')
    p.add_argument('archive')
    p.add_argument('name')
    p.add_argument('--encoding')
    p.set_defaults(func=cmd_cat)

    p = sub.add_parser('create')
    p.add_argument('archive')
    p.add_argument('--from', dest='from_dir', required=True)
    p.add_argument('--force', action='store_true')
    p.set_defaults(func=cmd_create)

    p = sub.add_parser('list-all')
    p.add_argument('folder')
    p.add_argument('--json', action='store_true')
    p.set_defaults(func=cmd_list_all)
    return ap


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        return args.func(args)
    except BigError as exc:
        print(f'ошибка: {exc}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    raise SystemExit(main())
