"""Тесты faction_patch: правка PlayerTemplate в map.ini по данным .big."""

import os
import shutil
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..'))

import faction_patch  # noqa: E402

FIXTURE = os.path.join(HERE, '..', '..', 'big', 'fixtures', 'playertemplate.big')
MAP_BASE = (
    '; helms deep ai\r\n'
    'Object Foo\r\n'
    '    MaxHealth = 100\r\n'
    'End\r\n'
)


def _quiet(extra):
    import contextlib
    import io
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        rc = faction_patch.main(extra)
    return rc, out.getvalue()


def test_adds_block_when_missing(tmpdir):
    shutil.copy(FIXTURE, os.path.join(tmpdir, 'mod.big'))
    map_path = os.path.join(tmpdir, 'map.ini')
    with open(map_path, 'w', newline='') as fh:
        fh.write(MAP_BASE)
    rc, _ = _quiet(['--faction', 'FactionIsengard', '--start-money', '4000',
                       '--drop-hero', 'IsengardSaruman', '--source-big',
                       os.path.join(tmpdir, 'mod.big'), '--map-dir', tmpdir, '--write'])
    assert rc == 0
    text = open(map_path, newline='').read()
    assert 'PlayerTemplate FactionIsengard' in text
    assert 'StartMoney = 4000' in text
    assert 'IsengardSaruman' not in text
    assert 'IsengardLurtz' in text
    assert 'MaxHealth = 100' in text          # остальной map.ini не тронут
    assert text.count('End') == 2             # Object + PlayerTemplate, без дублей


def test_second_run_is_noop(tmpdir):
    shutil.copy(FIXTURE, os.path.join(tmpdir, 'mod.big'))
    map_path = os.path.join(tmpdir, 'map.ini')
    with open(map_path, 'w', newline='') as fh:
        fh.write(MAP_BASE)
    args = ['--faction', 'FactionIsengard', '--start-money', '4000',
            '--source-big', os.path.join(tmpdir, 'mod.big'), '--map-dir', tmpdir]
    _quiet(args + ['--write'])
    first = open(map_path, newline='').read()
    _quiet(args + ['--write'])
    second = open(map_path, newline='').read()
    assert first == second, 'повторный прогон не должен менять файл'


def test_dry_run_without_write_does_not_touch_file(tmpdir):
    shutil.copy(FIXTURE, os.path.join(tmpdir, 'mod.big'))
    map_path = os.path.join(tmpdir, 'map.ini')
    with open(map_path, 'w', newline='') as fh:
        fh.write(MAP_BASE)
    before = open(map_path, newline='').read()
    _quiet(['--faction', 'FactionIsengard', '--start-money', '4000',
            '--source-big', os.path.join(tmpdir, 'mod.big'), '--map-dir', tmpdir])
    assert open(map_path, newline='').read() == before


def test_backup_created(tmpdir):
    shutil.copy(FIXTURE, os.path.join(tmpdir, 'mod.big'))
    map_path = os.path.join(tmpdir, 'map.ini')
    with open(map_path, 'w', newline='') as fh:
        fh.write(MAP_BASE)
    _quiet(['--faction', 'FactionIsengard', '--start-money', '4000',
            '--source-big', os.path.join(tmpdir, 'mod.big'), '--map-dir', tmpdir, '--write'])
    baks = [f for f in os.listdir(tmpdir) if f.startswith('map.ini.') and f.endswith('.bak')]
    assert baks, 'ожидали .bak рядом с картой'
    assert open(os.path.join(tmpdir, baks[0]), newline='').read() == MAP_BASE


def test_ring_list_touched_only_when_present(tmpdir):
    shutil.copy(FIXTURE, os.path.join(tmpdir, 'mod.big'))
    map_path = os.path.join(tmpdir, 'map.ini')
    with open(map_path, 'w', newline='') as fh:
        fh.write(MAP_BASE)
    _quiet(['--faction', 'FactionIsengard', '--drop-hero', 'IsengardSaruman',
            '--source-big', os.path.join(tmpdir, 'mod.big'), '--map-dir', tmpdir, '--write'])
    text = open(map_path, newline='').read()
    # в фикстуре BuildableRingHeroesMP нет — ключ не должен появиться пустым
    assert 'BuildableRingHeroesMP' not in text
    assert 'IsengardSaruman' not in text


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
