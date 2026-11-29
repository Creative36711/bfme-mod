"""Тесты sageini: round-trip, структура блоков, диагностика."""

import io
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..'))

from sageini import dump, lint_map_ini, lint_str, parse, parse_str, render_block  # noqa: E402
from sageini.manifest import apply_manifest, build_patch_inis, find_block_text  # noqa: E402
from sageini.manifest import build_patch_inis, find_block_text  # noqa: E402

SAMPLE = (
    '; helms deep ai\r\n'
    'Object MordorBalrog\r\n'
    '    RemoveModule ModuleTag_LifetimeUpdate\r\n'
    'End\r\n'
    '\r\n'
    'Object GondorFighter   ; tweak\r\n'
    '    CommandSet = GondorFighterCommandSet\r\n'
    '    KindOf = INFANTRY SELECTABLE\r\n'
    'End\r\n'
    '\r\n'
    'Weapon SwordGondor\r\n'
    '    AttackRange = 1.6\r\n'
    'End\r\n'
    '\r\n'
    'CommandSet GondorFighterCommandSet\r\n'
    '    1 = Command_AttackMove\r\n'
    '    3 = Command_SpecialAbility\r\n'
    'End\r\n'
)


def test_roundtrip_is_byte_exact():
    doc = parse(SAMPLE)
    assert dump(doc) == SAMPLE


def test_roundtrip_survives_broken_input():
    broken = 'Object Foo\n Key = 1\n  Object Bar\n  End\n'
    doc = parse(broken)
    assert dump(doc) == broken
    diags = lint_map_ini(doc)
    assert any('missing `End`' in str(d) for d in diags)


def test_blocks_and_nesting():
    doc = parse(SAMPLE)
    names = [(b.type, b.name) for b in doc.blocks]
    assert ('Object', 'MordorBalrog') in names
    assert ('CommandSet', 'GondorFighterCommandSet') in names
    balrog = doc.find_blocks('object', 'mordorbalrog')[0]
    assert balrog.get('RemoveModule') == 'ModuleTag_LifetimeUpdate'
    assert balrog.closed
    assert balrog.path() == [('object', 'mordorbalrog')]


def test_directive_without_equals_keeps_shape():
    doc = parse(SAMPLE)
    out = render_block(doc.find_blocks('object', 'mordorbalrog')[0])
    assert 'RemoveModule ModuleTag_LifetimeUpdate' in out
    assert 'RemoveModule = ' not in out


def test_inline_comment_kept():
    doc = parse(SAMPLE)
    g = doc.find_blocks('object', 'gondorfighter')[0]
    assert g.inline_comment == '; tweak'
    assert '; tweak' in render_block(g)


def test_nested_module_and_tag_references():
    src = (
        'Object GondorFighter\n'
        '    Behavior = Body ModuleTag_Body\n'
        '        MaxHealth = 200\n'
        '    End\n'
        '    Behavior = PhysicsBehavior ModuleTag_Phys\n'
        '        Turret = ModuleTag_Missing\n'
        '    End\n'
        'End\n'
    )
    doc = parse(src)
    diags = [str(d) for d in lint_map_ini(doc)]
    assert any('missing module `ModuleTag_Missing`' in d for d in diags)


def test_duplicate_moduletag_detected():
    src = (
        'Object Foo\n'
        '    Behavior = Body ModuleTag_X\n    End\n'
        '    Behavior = Body ModuleTag_X\n    End\n'
        'End\n'
    )
    diags = [str(d) for d in lint_map_ini(parse(src))]
    assert any('duplicate ModuleTag' in d for d in diags)


def test_unknown_object_warns_when_catalogue_given():
    diags = [str(d) for d in lint_map_ini(parse(SAMPLE), known_objects={'GondorFighter'})]
    assert any('MordorBalrog' in d and 'not found in base game' in d for d in diags)


def test_commandset_slot_validation():
    src = 'CommandSet Foo\n    1 = Command_A Command_B\n    99 = Command_C\nEnd\n'
    diags = [str(d) for d in lint_map_ini(parse(src))]
    assert any('has spaces' in d for d in diags)
    assert any('unknown slot' in d for d in diags)


def test_str_parse_and_rewrite():
    text = '// map strings\nHELMS_DEEP_NAME: Helms Deep\nHELMS_DEEP_DESC: The great fortress\n'
    f = parse_str(text)
    assert f.get('HELMS_DEEP_NAME') == 'Helms Deep'
    assert f.set('HELMS_DEEP_NAME', 'Helms Deep AI')
    out = f.render()
    assert 'HELMS_DEEP_NAME: Helms Deep AI' in out
    assert 'HELMS_DEEP_DESC: The great fortress' in out


def test_str_add_and_lint():
    f = parse_str('A: one\nA: two\n')
    f.add('B', 'three')
    assert f.get('B') == 'three'
    diags = [str(d) for d in lint_str(f, required_labels=['B', 'C'])]
    assert any('duplicate label' in d for d in diags)
    assert any('missing label `C`' in d for d in diags)


def test_cp1251_cyrillic_roundtrip(tmp_path=None):
    text = 'Object Foo\n    DisplayName = TEST:Тест\nEnd\n'
    doc = parse(text)
    assert dump(doc) == text




# ---------------------------------------------------------------- manifest ---

from sageini.manifest import apply_manifest, import_map, validate_manifest  # noqa: E402

BASE_INI = (
    '; helms deep ai\n'
    'Object GondorFighter\n'
    '    Behavior = Body ModuleTag_Body\n'
    '        MaxHealth = 300\n'
    '    End\n'
    'End\n'
)


def test_manifest_is_idempotent():
    manifest = {'objects': [{'name': 'GondorFighter', 'set': {'BountyValue': '10'},
                             'modules': [{'type': 'Behavior', 'name': 'Body',
                                          'tag': 'ModuleTag_Body',
                                          'entries': {'MaxHealth': '450'}}]}]}
    once, ch1 = apply_manifest(BASE_INI, manifest)
    twice, ch2 = apply_manifest(once, manifest)
    assert once == twice
    assert any(c.kind == 'module_update' for c in ch1)
    assert all(c.kind in ('noop', 'skip') for c in ch2)


def test_manifest_roundtrip_of_a_realistic_map():
    text = BASE_INI.replace('\n', '\r\n')
    manifest = {'objects': [{'name': 'GondorFighter', 'set': {'MaxHealth': '500'}}]}
    out, _ = apply_manifest(text, manifest)
    lines = out.splitlines()
    assert lines[0] == '; helms deep ai'          # комментарий сохранён
    assert lines[-1] == 'End'
    assert '    MaxHealth = 500' in lines         # добавлено на уровень объекта
    assert '\r' not in out                        # файл остаётся CRLF-совместимым


def test_manifest_does_not_touch_nested_keys():
    manifest = {'objects': [{'name': 'GondorFighter', 'remove': ['MaxHealth']}]}
    out, changes = apply_manifest(BASE_INI, manifest)
    assert 'MaxHealth = 300' in out          # module entry untouched
    assert any('0 строк' in str(c) for c in changes)


def test_manifest_bootstrap_from_existing_ini():
    manifest = import_map(BASE_INI)
    assert manifest['objects'][0]['name'] == 'GondorFighter'
    assert manifest['objects'][0]['modules'][0]['tag'] == 'ModuleTag_Body'
    assert validate_manifest(manifest) == []


def test_manifest_validation_catches_bad_tag():
    bad = {'objects': [{'name': 'X', 'modules': [{'name': 'Body', 'tag': 'MyTag'}]}]}
    assert validate_manifest(bad)


BASE_TEMPLATES = (
    'PlayerTemplate FactionIsengard\r\n'
    '    StartMoney = 0\r\n'
    '    BuildableHeroesMP = CreateAHero IsengardLurtz IsengardSaruman\r\n'
    'End\r\n'
    '\r\n'
    'PlayerTemplate FactionGondor\r\n'
    '    StartMoney = 0\r\n'
    'End\r\n'
)


def test_find_block_text_locates_template():
    text = find_block_text(BASE_TEMPLATES, 'FactionIsengard', 'PlayerTemplate')
    assert text and 'IsengardSaruman' in text and 'FactionGondor' not in text
    assert find_block_text(BASE_TEMPLATES, 'FactionNope', 'PlayerTemplate') is None


def test_remove_tokens_drops_hero_from_list():
    manifest = {'objects': [{'name': 'FactionIsengard', 'block': 'PlayerTemplate',
                             'set': {'StartMoney': '4000'},
                             'remove_tokens': {'BuildableHeroesMP': ['IsengardSaruman']}}]}
    out, changes = apply_manifest(BASE_TEMPLATES, manifest)
    assert 'StartMoney = 4000' in out
    assert 'IsengardSaruman' not in out
    assert 'IsengardLurtz' in out and 'CreateAHero' in out
    assert any('IsengardSaruman' in str(c.detail) for c in changes)


def test_build_patch_inis_contains_only_requested():
    manifest = {'objects': [{'name': 'FactionIsengard', 'block': 'PlayerTemplate',
                             'set': {'StartMoney': '4000'},
                             'remove_tokens': {'BuildableHeroesMP': ['IsengardSaruman']}}]}
    out = build_patch_inis(BASE_TEMPLATES, manifest, [], ['FactionIsengard'])
    text = out['data/ini/bfme_map_patch.ini']
    assert 'PlayerTemplate FactionIsengard' in text
    assert 'StartMoney = 4000' in text
    assert 'IsengardSaruman' not in text
    assert 'FactionGondor' not in text        # чужая фракция не попала в патч
    assert text.rstrip().endswith('End')


if __name__ == '__main__':
    failed = 0
    for name, fn in sorted(globals().items()):
        if name.startswith('test_') and callable(fn):
            try:
                fn()
                print(f'ok   {name}')
            except AssertionError as e:
                failed += 1
                print(f'FAIL {name}: {e}')
    sys.exit(1 if failed else 0)
