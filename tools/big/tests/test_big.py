"""Тесты .BIG: собираем синтетический архив и проверяем чтение/распаковку."""

import os
import struct
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import big  # noqa: E402


def make_archive(path: str, files: dict[str, bytes], version: bytes = b'BIGF') -> None:
    """Пишет BIG в том же раскладке, что читает big.BigArchive."""
    names = list(files)
    header_len = 16
    table_len = sum(8 + len(n.encode('latin-1')) + 1 for n in names)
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
            fh.write(n.encode('latin-1') + b'\x00')
        fh.write(bytes(payload))


def test_read_synthetic_archive(tmpdir):
    p = os.path.join(tmpdir, 'test.big')
    files = {
        'data\\ini\\object\\gondorunits.ini': b'Object GondorFighter\nEnd\n',
        'data\\ini\\weapon.ini': b'Weapon Sword\nEnd\n',
        'art\\assets\\a.tga': b'\x00\x01\x02',
    }
    make_archive(p, files)
    a = big.BigArchive(p)
    assert a.version == 'BIGF'
    assert len(a.entries) == 3
    assert a.find('data/ini/weapon.ini').size == len(files['data\\ini\\weapon.ini'])
    assert a.read_entry(a.find('data\\ini\\object\\gondorunits.ini')).startswith(b'Object')


def test_extract_with_filter_keeps_tree(tmpdir):
    p = os.path.join(tmpdir, 'test.big')
    make_archive(p, {
        'data\\ini\\a.ini': b'Object A\nEnd\n',
        'art\\b.tga': b'x',
    })
    a = big.BigArchive(p)
    out = os.path.join(tmpdir, 'out')
    written, skipped = a.extract(out, flt='ini')
    assert (written, skipped) == (1, 1)
    assert os.path.isfile(os.path.join(out, 'data', 'ini', 'a.ini'))


def test_path_traversal_is_neutralised(tmpdir):
    p = os.path.join(tmpdir, 'evil.big')
    make_archive(p, {'..\\..\\evil.ini': b'boom'})
    out = os.path.join(tmpdir, 'out2')
    big.BigArchive(p).extract(out)
    assert not os.path.exists(os.path.join(tmpdir, '..', 'evil.ini'))
    assert os.path.isfile(os.path.join(out, 'evil.ini'))


def test_bad_magic_reports_error(tmpdir):
    p = os.path.join(tmpdir, 'bad.big')
    with open(p, 'wb') as fh:
        fh.write(b'NOPE' + b'\x00' * 12)
    try:
        big.BigArchive(p)
    except big.BigError as exc:
        assert 'не BIG-архив' in str(exc)
    else:
        raise AssertionError('ожидали BigError')


def test_cli_list_and_info(tmpdir):
    p = os.path.join(tmpdir, 'cli.big')
    make_archive(p, {'data\\ini\\x.ini': b'Object X\nEnd\n'})
    here = os.path.dirname(HERE)
    r = subprocess.run([sys.executable, os.path.join(here, 'big.py'), 'info', p],
                       capture_output=True, text=True)
    assert r.returncode == 0 and 'записей : 1' in r.stdout
    r = subprocess.run([sys.executable, os.path.join(here, 'big.py'), 'list', p, '--filter', 'ini'],
                       capture_output=True, text=True)
    assert 'x.ini' in r.stdout


def test_create_archive_roundtrip(tmpdir):
    files = {
        'data\\ini\\bfme_map_patch.ini': b'PlayerTemplate FactionIsengard\n  StartMoney = 4000\nEnd\n',
        'data\\ini\\lotr.str': 'привет'.encode('cp1251'),
    }
    p = os.path.join(tmpdir, 'out.big')
    big.create_archive(p, files)
    with open(p, 'rb') as fh:
        assert fh.read(4) == b'BIGF'
    arch = big.BigArchive(p)
    assert len(arch.entries) == 2
    for name, data in files.items():
        entry = next(e for e in arch.entries if e.name == name)
        assert arch.read_entry(entry) == data


def test_create_from_dir_cli(tmpdir):
    src = os.path.join(tmpdir, 'src')
    os.makedirs(os.path.join(src, 'data', 'ini'))
    with open(os.path.join(src, 'data', 'ini', 'x.ini'), 'wb') as fh:
        fh.write(b'Object X\nEnd\n')
    out = os.path.join(tmpdir, 'cli.big')
    r = subprocess.run([sys.executable, os.path.join(os.path.dirname(HERE), 'big.py'),
                        'create', out, '--from', src], capture_output=True, text=True)
    assert r.returncode == 0, r.stderr
    arch = big.BigArchive(out)
    assert [e.name for e in arch.entries] == ['data\\ini\\x.ini']


def test_create_refuses_overwrite_without_force(tmpdir):
    src = os.path.join(tmpdir, 'src2')
    os.makedirs(src)
    with open(os.path.join(src, 'a.txt'), 'wb') as fh:
        fh.write(b'a')
    out = os.path.join(tmpdir, 'dup.big')
    big.create_archive(out, {'a.txt': b'a'})
    try:
        big.create_archive(out, {'a.txt': b'b'})
    except big.BigError:
        pass
    else:
        raise AssertionError('ожидали отказ на существующем файле')
    big.create_archive(out, {'a.txt': b'b'}, force=True)
    arch = big.BigArchive(out)
    assert arch.read_entry(arch.entries[0]) == b'b'


if __name__ == '__main__':
    failed = 0
    with tempfile.TemporaryDirectory() as td:
        for name, fn in sorted(globals().items()):
            if name.startswith('test_') and callable(fn):
                sub = os.path.join(td, name)
                os.makedirs(sub, exist_ok=True)
                try:
                    fn(sub)
                    print(f'ok   {name}')
                except AssertionError as exc:
                    failed += 1
                    print(f'FAIL {name}: {exc}')
    sys.exit(1 if failed else 0)
