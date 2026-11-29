"""Static checks that catch the failures map.ini silently swallows in game.

In game a map.ini error does not produce a message: the object just does not
get its change, the button shows as `Weird` in white, or the whole map fails to
load. So the checks below are deliberately conservative and report *level*:

    error   - will definitely not work
    warning - works in engine, but almost always a mistake
    info    - style / maintainability
"""

from __future__ import annotations

from dataclasses import dataclass

from .tokenizer import Block, Document, Entry

# Module types whose `ModuleTag` is referenced by other modules' fields.
_TAG_CARRIERS = {
    'Body', 'Behavior', 'Draw', 'ClientBehavior', 'LocomotorSet', 'WeaponSet',
    'ArmorSet', 'ExperienceLevel', 'LifetimeUpdate', 'SlowDeathBehavior',
    'DieMux', 'CommandSetUpgrade', 'ProductionUpdate', 'GarrisonContain',
    'HordeContain', 'TransportContain', 'TurretContain', 'SiegeEngineContain',
    'TunnelContain', 'CaveContain', 'CastleBehavior', 'AIUpdate', 'PhysicsBehavior',
    'MovementAudioBehavior', 'StatusDamage', 'AttributeModifierAuraUpdate',
    'UpgradeBehavior', 'AutoDepositUpdate', 'DeletionBehavior', 'FireWeaponUpdate',
    'MissileLauncherBuildingUpdate', 'DozerConstructionUpdate',
}

# Fields that must point at an existing ModuleTag inside the same object.
_TAG_REFERENCES = {
    'Body': ['Turret'],
    'Behavior': ['Turret', 'TargetingTurrets'],
    'Draw': ['Shadow', 'Turret'],
    'CommandSetUpgrade': [],
    'ProductionUpdate': ['Door'],
    'PhysicsBehavior': ['Turret'],
    'CastleBehavior': ['Turret'],
    'GarrisonContain': ['Turret'],
    'HordeContain': ['Turret'],
    'TransportContain': ['Turret'],
}

_KNOWN_ARMY = {
    'men', 'elves', 'dwarves', 'isengard', 'mordor', 'wild', 'angmar',
    'neutral', 'createahero',
}

_KNOWN_MAP_SECTIONS = {
    'object', 'weapon', 'fxlist', 'fxparticlesystem', 'ocl', 'upgrade',
    'modifierlist', 'armor', 'science', 'specialpower', 'commandbutton',
    'commandset', 'locomotor', 'multiplier', 'particlesystem', 'playerherobuildabilityupdate',
    'weather', 'skybox', 'mappedimage', 'playertemplate', 'team', 'side',
    'weaponbonus', 'gameslot', 'map', 'dialogevent', 'campaign', 'credits',
    'faction', 'objectcreationlist', 'nugget', 'animation', 'die_mux', 'draw',
}

# Attributes commonly typed wrong; value must be one of these.
_ENUMS = {
    'KindOf': None,  # free-form list, only checked for unknown words below
    'Armor': None,
}

_KNOWN_KINDS = {
    'ANY', 'SELECTABLE', 'CAN_ATTACK', 'PRELOAD', 'NO_GARRISON', 'IMMOBILE',
    'STRUCTURE', 'WALK_ON_TOP_OF_WALL', 'INFANTRY', 'CAVALRY', 'MACHINE',
    'SIEGEENGINE', 'HERO', 'MONSTER', 'MINE', 'HORDE', 'BANNER', 'HORDE_MEMBER',
    'DOZER', 'BUILDING', 'WALL_UPGRADE_HACK', 'DEFENSIVE_STRUCTURE', 'CASTLE_KEEP',
    'MP_COUNT_FOR_VICTORY', 'MP_ONLY', 'MP_COUNT_FOR_ TEAM_VICTORY',
    'IGNORE_FOR_VICTORY', 'NOT_AUTOACQUIRABLE', 'NO_COLLIDE', 'NO_ATTACK',
    'CAN_CAST_REFLECTIONS', 'PASS_EXPERIENCE_TO_PLAYER', 'REVEALS_ENEMY_PATHS',
    'PORTER', 'PASS_EXPERIENCE_TO_PRODUCER', 'CRUSHABLE_ALLIES', 'CRUSHABLE_ENEMIES',
    'HEROIC', 'CORPSE', 'TREE', 'ROCK', 'SHRUBBERY', 'SACKABLE', 'INERT',
    'SCORE', 'SCORE_CREATE', 'SCORE_DESTROY', 'NO_HEAL_ICON', 'CAN_BE_HEALED',
}


@dataclass
class Diagnostic:
    level: str        # error | warning | info
    message: str
    line: int = 0
    hint: str = ''

    def __str__(self) -> str:
        loc = f'line {self.line}: ' if self.line else ''
        hint = f'\n      hint: {self.hint}' if self.hint else ''
        return f'[{self.level}] {loc}{self.message}{hint}'


def lint_map_ini(doc: Document, known_objects: set[str] | None = None) -> list[Diagnostic]:
    """Static analysis of a parsed map.ini."""
    out: list[Diagnostic] = []
    known = {o.lower() for o in (known_objects or set())}

    for tok in doc.stray:
        if tok.kind in ('word', 'string'):
            out.append(Diagnostic('error',
                                  f'top-level token outside any block: {tok.text!r}',
                                  tok.line,
                                  'map.ini must contain only Object/Weapon/... blocks'))

    for root in doc.blocks:
        _check_block(root, out, known, is_root=True)

    return out


def _check_block(block: Block, out: list[Diagnostic], known_objects: set[str],
                 is_root: bool = False) -> None:
    if not block.closed:
        out.append(Diagnostic('error',
                              f'{block.type} {block.name}: missing `End`',
                              block.line,
                              'everything nested after it is swallowed by the engine'))
    if is_root and block.type.lower() not in _KNOWN_MAP_SECTIONS:
        out.append(Diagnostic('warning',
                              f'unknown top-level section `{block.type}`',
                              block.line,
                              'engine ignores unknown sections, usually a typo'))

    if block.type.lower() == 'object':
        _check_object(block, out, known_objects)
    elif block.type.lower() == 'commandset':
        _check_commandset(block, out)

    seen_keys: dict[str, Entry] = {}
    for entry in block.entries:
        if entry.bare or not entry.key:
            continue
        key = entry.key.lower()
        # duplicated single-value keys: the engine keeps the LAST one, which is
        # almost never what the author intended in a map override
        if key in seen_keys and key not in ('moduletag', 'displayname', 'description'):
            out.append(Diagnostic('warning',
                                  f'duplicate key `{entry.key}` in {block.type} {block.name}',
                                  entry.line,
                                  f'first at line {seen_keys[key].line}; last wins in engine'))

        if key == 'commandset' and block.type.lower() == 'object':
            parts = entry.value.split()
            if not parts:
                out.append(Diagnostic('error',
                                      f'Object {block.name}: CommandSet has no value',
                                      entry.line,
                                      'correct form in map.ini: CommandSet = CommandSetFoo'))
            elif parts[0].lower() == 'name' and len(parts) > 1:
                out.append(Diagnostic('info',
                                      f'Object {block.name}: `CommandSet = Name {parts[1]}`',
                                      entry.line,
                                      'map.ini takes the bare set name: CommandSet = ' + parts[1]))

        if key == 'side' and entry.value.strip().lower() not in _KNOWN_ARMY:
            out.append(Diagnostic('warning',
                                  f'Object {block.name}: unknown Side `{entry.value.strip()}`',
                                  entry.line,
                                  f'known sides: {", ".join(sorted(_KNOWN_ARMY))}'))

        if key == 'kindof':
            for word in entry.value.replace(',', ' ').split():
                if word.upper() not in _KNOWN_KINDS and word[0].isupper():
                    out.append(Diagnostic('info',
                                          f'Object {block.name}: uncommon KindOf `{word}`',
                                          entry.line))

    # module tags must be unique inside an object, otherwise references break
    tags: dict[str, Block] = {}
    for child in block.children:
        tag = child.module_tag or child.get('ModuleTag') or ''
        if tag:
            lt = tag.lower()
            if lt in tags:
                out.append(Diagnostic('error',
                                      f'duplicate ModuleTag `{tag}` in Object {block.name}',
                                      child.line,
                                      f'first at line {tags[lt].line}; refs will hit the wrong module'))
            else:
                tags[lt] = child

    # referenced tags must exist
    for child in block.children:
        refs = _TAG_REFERENCES.get(child.type)
        if not refs:
            continue
        for ref in refs:
            for entry in child.get_entries(ref):
                val = entry.value.split()[0] if entry.value.split() else ''
                if val and val.startswith('ModuleTag_') and val.lower() not in tags:
                    out.append(Diagnostic('error',
                                          f'{child.type}: `{ref}` points at missing module `{val}`',
                                          entry.line,
                                          'the field is silently ignored, feature dies at runtime'))

    for child in block.children:
        _check_block(child, out, known_objects, is_root=False)


def _check_object(block: Block, out: list[Diagnostic], known_objects: set[str]) -> None:
    name = block.name
    if known_objects and name.lower() not in known_objects:
        out.append(Diagnostic('warning',
                              f'Object `{name}` not found in base game INI',
                              block.line,
                              'a map.ini can only override objects that already exist'))


def _check_commandset(block: Block, out: list[Diagnostic]) -> None:
    slots = {'1', '2', '3', '4', '5', '6', '7', '8', '9', '10', '11', '12', '13', '14',
             '15', 'revive1', 'revive2', 'revive3', 'revive4', 'revive5', 'revive6',
             'exitcontainer', 'commandslot0', 'toggle_formation', 'command_center',
             'purchase_science', 'unit_upgrade', 'select_all_units', 'cancel_unit',
             'cancel_unit_alt'}
    for entry in block.entries:
        if entry.bare or not entry.key:
            continue
        if entry.key.lower() not in slots:
            out.append(Diagnostic('warning',
                                  f'CommandSet {block.name}: unknown slot `{entry.key}`',
                                  entry.line,
                                  'valid: 1..15, Revive1..6, ExitContainer, Command_Center, ...'))
        value = entry.value.strip()
        if value and value.upper() != 'NONE' and value.count(' ') > 0:
            out.append(Diagnostic('error',
                                  f'CommandSet {block.name} slot {entry.key}: `{value}` has spaces',
                                  entry.line,
                                  'slot value is one CommandButton name: Command_Foo'))


def lint_str(strfile, required_labels: list[str] | None = None) -> list[Diagnostic]:
    out: list[Diagnostic] = []
    seen: dict[str, int] = {}
    for e in strfile.entries:
        k = e.full_label.lower()
        if k in seen:
            out.append(Diagnostic('warning',
                                  f'duplicate label `{e.full_label}`',
                                  e.line,
                                  f'first at line {seen[k]}'))
        seen[k] = e.line
        if '\t' in e.text:
            out.append(Diagnostic('info',
                                  f'`{e.full_label}` contains a TAB',
                                  e.line,
                                  'the str parser is whitespace sensitive'))
        if e.text != e.text.rstrip():
            out.append(Diagnostic('info',
                                  f'`{e.full_label}` ends with spaces',
                                  e.line,
                                  'harmless in game, but breaks diffing'))
    for label in required_labels or []:
        if label.lower() not in seen:
            out.append(Diagnostic('error', f'missing label `{label}`', 0,
                                  'map will show the raw label instead of the text'))
    return out
