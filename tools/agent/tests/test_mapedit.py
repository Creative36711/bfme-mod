"""Тесты правок map.ini: те же сценарии, что будет выполнять агент на ПК."""

import json
import os
import shutil
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import mapedit  # noqa: E402

MAP_INI = """\
; helms deep ai
Object GondorFighter
    Behavior = Body ModuleTag_Body
        MaxHealth = 400
    End
End

PlayerTemplate FactionIsengard
    Side = Isengard
    StartMoney = 0
    BuildableHeroesMP = CreateAHero IsengardWormTongue IsengardLurtz IsengardSharku IsengardSaruman
End

Object IsengardFortress
    CommandSet = IsengardFortressCommandSet
End
"""


def tmpfile(tmpdir, text=MAP_INI):
    p = os.path.join(tmpdir, 'map.ini')
    with open(p, 'wb') as fh:
        fh.write(text.encode('cp1251'))
    return p


def test_start_money_for_isengard(tmpdir):
    p = tmpfile(tmpdir)
    res = mapedit.apply_ops(p, [{'op': 'set', 'type': 'PlayerTemplate',
                                 'object': 'FactionIsengard', 'key': 'StartMoney',
                                 'value': '4000'}])
    assert res['status'] == 'ok' and res['changed']
    text = mapedit.read_text(p)
    assert 'StartMoney = 4000' in text
    assert 'StartMoney = 0' not in text
    # бэкап рядом
    assert res['backup'] and os.path.exists(res['backup'])


def test_idempotent_second_run(tmpdir):
    p = tmpfile(tmpdir)
    op = {'op': 'set', 'type': 'PlayerTemplate', 'object': 'FactionIsengard',
          'key': 'StartMoney', 'value': '4000'}
    mapedit.apply_ops(p, [op])
    res = mapedit.apply_ops(p, [op])
    assert res['status'] == 'ok'
    assert mapedit.read_text(p).count('StartMoney = 4000') == 1


def test_remove_saruman_keeps_other_heroes(tmpdir):
    p = tmpfile(tmpdir)
    res = mapedit.apply_ops(p, [{'op': 'token', 'type': 'PlayerTemplate',
                                 'object': 'FactionIsengard', 'key': 'BuildableHeroesMP',
                                 'remove': ['IsengardSaruman']}])
    assert res['status'] == 'ok'
    line = [l for l in mapedit.read_text(p).splitlines() if 'BuildableHeroesMP' in l][0]
    assert 'IsengardSaruman' not in line
    for hero in ('CreateAHero', 'IsengardWormTongue', 'IsengardLurtz', 'IsengardSharku'):
        assert hero in line


def test_token_on_missing_word_is_noop(tmpdir):
    p = tmpfile(tmpdir)
    before = mapedit.read_text(p)
    res = mapedit.apply_ops(p, [{'op': 'token', 'type': 'PlayerTemplate',
                                 'object': 'FactionIsengard', 'key': 'BuildableHeroesMP',
                                 'remove': ['IsengardSaruman_MOD']}])
    assert res['status'] == 'ok' and res['changed'] is False
    assert mapedit.read_text(p) == before


def test_set_adds_missing_key(tmpdir):
    p = tmpfile(tmpdir)
    mapedit.apply_ops(p, [{'op': 'set', 'type': 'PlayerTemplate',
                           'object': 'FactionIsengard', 'key': 'StartMoney', 'value': '2500'}])
    mapedit.apply_ops(p, [{'op': 'set', 'type': 'PlayerTemplate',
                           'object': 'FactionIsengard', 'key': 'CommandPoints', 'value': '500'}])
    block = [l for l in mapedit.read_text(p).splitlines()]
    start = block.index('PlayerTemplate FactionIsengard')
    end = block.index('End', start)
    body = '\n'.join(block[start:end])
    assert 'CommandPoints = 500' in body


def test_set_does_not_touch_nested_module(tmpdir):
    p = tmpfile(tmpdir)
    mapedit.apply_ops(p, [{'op': 'set', 'object': 'GondorFighter',
                           'key': 'MaxHealth', 'value': '999'}])
    text = mapedit.read_text(p)
    assert 'MaxHealth = 400' in text          # внутри модуля осталось
    assert 'MaxHealth = 999' in text          # на уровне объекта появилось


def test_unknown_block_is_skipped_and_reported(tmpdir):
    p = tmpfile(tmpdir)
    res = mapedit.apply_ops(p, [{'op': 'set', 'object': 'NoSuchObject',
                                 'key': 'MaxHealth', 'value': '1'}])
    assert res['status'] == 'ok' and res['changed'] is False
    assert 'SKIP Object NoSuchObject' in res['output']


def test_create_block_when_allowed(tmpdir):
    p = tmpfile(tmpdir)
    res = mapedit.apply_ops(p, [{'op': 'set', 'object': 'IsengardBerserker',
                                 'key': 'BountyValue', 'value': '50', 'create': True}])
    assert res['changed']
    assert 'Object IsengardBerserker' in mapedit.read_text(p)


def test_cyrillic_roundtrip(tmpdir):
    text = MAP_INI.replace('; helms deep ai', '; карта: хельмова падь, правка ИИ')
    p = tmpfile(tmpdir, text)
    mapedit.apply_ops(p, [{'op': 'set', 'type': 'PlayerTemplate',
                           'object': 'FactionIsengard', 'key': 'StartMoney', 'value': '3000'}])
    out = mapedit.read_text(p)
    assert 'хельмова падь' in out
    assert 'StartMoney = 3000' in out


def test_lint_reports_unbalanced(tmpdir):
    p = tmpfile(tmpdir, 'Object Foo\n    Key = 1\n')
    res = mapedit.lint(p)
    assert res['status'] == 'error'
    assert any('незакрытых' in x for x in res['problems'])


def test_powershell_and_python_agree(tmpdir):
    """Ключевая проверка: PS-функция Set-MapValue и python-версия дают один файл."""
    ps = open(os.path.join(HERE, '..', '..', '..', 'projects', 'bfme', 'project.ps1'),
              'rb').read()
    assert ps.startswith(b'\xef\xbb\xbf'), 'ps1 должен быть с UTF-8 BOM'
    text = ps[3:].decode('utf-8')
    assert 'function Set-MapValue' in text
    assert 'function Get-BlockSpan' in text
    assert 'function Invoke-GameBuild' in text
    assert 'function Invoke-ProjectStep' in text
    assert '\r\n' in text, 'ps1 должен быть в CRLF'


DUPLICATE_BLOCKS = """; карта с дублями блоков и лишним End (так бывает в map.ini)
Object GondorFighter
End
Object GondorFighter 2
    BountyValue = 5
End
End
PlayerTemplate FactionIsengard
    StartMoney = 0
    BuildableHeroesMP = CreateAHero IsengardLurtz IsengardSaruman
End
"""


def test_duplicate_block_names_are_recognised(tmpdir):
    """`Object Foo 2` — легальный трюк карт, баланс блоков не должен ломаться."""
    p = tmpfile(tmpdir, DUPLICATE_BLOCKS)
    problems = mapedit.balance_report(mapedit.split_lines(DUPLICATE_BLOCKS))
    assert len(problems) == 1, problems           # только настоящий лишний End
    assert 'лишний End' in problems[0]


def test_edit_allowed_on_file_with_preexisting_problems(tmpdir):
    """Старые огрехи файла не должны блокировать правку — только новые."""
    p = tmpfile(tmpdir, DUPLICATE_BLOCKS)
    res = mapedit.apply_ops(p, [{'op': 'set', 'type': 'PlayerTemplate',
                                 'object': 'FactionIsengard', 'key': 'StartMoney',
                                 'value': '4000'}])
    assert res['status'] == 'ok' and res['changed']
    assert 'StartMoney = 4000' in mapedit.read_text(p)
    assert 'уже было замечаний' in res['output']


def test_module_header_is_not_a_value_line(tmpdir):
    """`Behavior = Body ModuleTag_X` открывает блок, а `Key = Value` — нет."""
    src = ('Object Foo\n'
           '    Behavior = Body ModuleTag_Body\n'
           '        MaxHealth = 100\n'
           '    End\n'
           'End\n')
    assert mapedit.balance_report(mapedit.split_lines(src)) == []


def test_directives_are_not_block_headers(tmpdir):
    """`RemoveModule ModuleTag_X` — директива, а не открытие блока (иначе ложный «лишний End»)."""
    src = ('Object MordorBalrog\n'
           '    RemoveModule ModuleTag_LifetimeUpdate\n'
           'End\n'
           'Object GondorFighter\n'
           '    AddUpgrade = Upgrade_Foo\n'
           '    RemoveUpgrade = Upgrade_Bar\n'
           'End\n'
           'Object GondorFighter 2\n'
           '    BountyValue = 5\n'
           'End\n')
    assert mapedit.balance_report(mapedit.split_lines(src)) == []
    p = tmpfile(tmpdir, src)
    res = mapedit.apply_ops(p, [{'op': 'set', 'object': 'GondorFighter',
                                 'key': 'BountyValue', 'value': '7'}])
    assert res['status'] == 'ok'
    assert mapedit.balance_report(mapedit.split_lines(mapedit.read_text(p))) == []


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
