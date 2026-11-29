"""Manifest <-> map.ini synchronization.

The map.ini on disk is treated as a *generated artifact*: the source of truth is
a JSON manifest committed in this repository. Applying a manifest is idempotent,
so "run it again" is always safe and the git diff shows exactly what changed.

Manifest shape
--------------
{
  "map": "helms deep ai",
  "objects": [
    {
      "name": "GondorFighter",          // object that already exists in the game
      "occurrence": 0,                  // which duplicate block to hit (default 0)
      "set": {"MaxHealth": "500"},      // block-level Key = Value
      "remove": ["SomeKey"],            // delete block-level keys
      "remove_tokens": {                // drop words from a multi-word value
        "BuildableHeroesMP": ["IsengardSaruman"]},
      "modules": [                      // nested module blocks
        {"type": "Behavior", "name": "Body", "tag": "ModuleTag_Body",
         "entries": {"MaxHealth": "500"}}
      ],
      "remove_modules": ["ModuleTag_LifetimeUpdate"],
      "append_lines": ["RemoveUpgrade = Upgrade_Foo"]
    }
  ],
  "new_blocks": [                       // brand-new top-level blocks
    {"type": "CommandSet", "name": "GondorFighter_Set",
     "entries": {"1": "Command_AttackMove"}}
  ]
}
"""

from __future__ import annotations

import json
from dataclasses import dataclass, field

from .parser import parse
from .tokenizer import Block, Document, render


@dataclass
class Change:
    kind: str        # set | add | remove | module_add | module_update | module_remove | block_add | block_replace
    where: str
    detail: str = ''

    def __str__(self) -> str:
        d = f' ({self.detail})' if self.detail else ''
        return f'{self.kind:14} {self.where}{d}'


# Поля, которые живут внутри модуля, а не в теле объекта. Ставим их на уровень
# объекта можно, но движок их проигнорирует — предупреждаем автора манифеста.
MODULE_ONLY_KEYS = {
    'maxhealth', 'armor', 'visionshrubbery', 'visionrange', 'shroudclearingrange',
    'bountymultiplier', 'weaponprimary', 'weaponsecondary',
}


def _ensure_blank(lines: list[str]) -> None:
    if lines and lines[-1].strip() != '':
        lines.append('')


def _indent_of(line: str) -> str:
    return line[:len(line) - len(line.lstrip(' \t'))]


def _object_span(lines: list[str], block_type: str, name: str, occurrence: int = 0):
    """(start, end) line indexes of `block_type name ... End` at depth 0."""
    spans = []
    depth = 0
    start = -1
    for i, line in enumerate(lines):
        stripped = line.strip()
        if not stripped or stripped.startswith(';') or stripped.startswith('//'):
            continue
        low = stripped.lower()
        if depth == 0:
            head = low.split()[0] if low.split() else ''
            if head == block_type.lower() and len(stripped.split()) >= 2 \
                    and stripped.split()[1].lower() == name.lower():
                start = i
                depth = 1
                continue
            if _looks_like_block_header(stripped):
                depth = 1
                continue
        else:
            if low.startswith('end'):
                depth -= 1
                if depth == 0 and start >= 0:
                    spans.append((start, i))
                    start = -1
                continue
            if _looks_like_block_header(stripped):
                depth += 1
    if not spans:
        return None
    return spans[min(occurrence, len(spans) - 1)]


_BLOCK_TYPES = (
    'object', 'weapon', 'commandset', 'upgrade', 'fxlist', 'ocl', 'modifierlist',
    'armor', 'science', 'specialpower', 'commandbutton', 'locomotor',
    'particlesystem', 'playertemplate', 'mappedimage', 'weaponbonus',
    'objectcreationlist', 'aidata', 'dialogevent', 'nugget', 'team', 'side',
)


def _looks_like_block_header(line: str) -> bool:
    parts = line.split()
    if not parts:
        return False
    head = parts[0].lower()
    if head == 'end':
        return False
    if head in _BLOCK_TYPES and len(parts) == 2:
        return True
    # `Behavior = Body ModuleTag_X`
    if len(parts) == 4 and parts[1] == '=' and parts[3].lower().startswith('moduletag'):
        return True
    return False


def _body_indexes(lines: list[str], span: tuple[int, int]) -> list[int]:
    """Indexes of lines directly inside a block (depth 0 relative to it)."""
    out: list[int] = []
    depth = 0
    for i in range(span[0] + 1, span[1]):
        stripped = lines[i].strip()
        if not stripped or stripped.startswith(';') or stripped.startswith('//'):
            out.append(i)
            continue
        if stripped.lower().startswith('end'):
            depth -= 1
            continue
        if _looks_like_block_header(stripped):
            depth += 1
            continue
        if depth == 0:
            out.append(i)
    return out


def _module_span(lines: list[str], obj_start: int, obj_end: int, tag: str):
    """Range of a nested module block identified by ModuleTag inside an object."""
    depth = 0
    start = -1
    for i in range(obj_start + 1, obj_end):
        stripped = lines[i].strip()
        if not stripped or stripped.startswith(';') or stripped.startswith('//'):
            continue
        low = stripped.lower()
        if depth == 0 and _looks_like_block_header(stripped):
            start = i
            depth = 1
            parts = stripped.replace('=', ' ').split()
            if tag.lower() in [p.lower() for p in parts]:
                # walk to its End
                d = 1
                for j in range(i + 1, obj_end):
                    s2 = lines[j].strip().lower()
                    if not s2 or s2.startswith(';'):
                        continue
                    if s2.startswith('end'):
                        d -= 1
                        if d == 0:
                            return (i, j)
                    elif _looks_like_block_header(lines[j].strip()):
                        d += 1
            depth = 0
    return None


def apply_manifest(text: str, manifest: dict) -> tuple[str, list[Change]]:
    """Apply manifest to ini text. Returns (new_text, changes)."""
    lines = [ln for ln in text.replace('\r\n', '\n').replace('\r', '\n').split('\n')]
    changes: list[Change] = []

    for obj in manifest.get('objects', []):
        name = obj['name']
        bt = obj.get('block', 'Object')
        occ = int(obj.get('occurrence', 0))
        span = _object_span(lines, bt, name, occ)
        if span is None:
            if not obj.get('create'):
                changes.append(Change('skip', f'{bt} {name}', 'блок не найден'))
                continue
            _ensure_blank(lines)
            lines.append(f'{bt} {name}')
            lines.append('End')
            span = (len(lines) - 2, len(lines) - 1)
            changes.append(Change('block_add', f'{bt} {name}'))

        for key, value in (obj.get('set') or {}).items():
            span = _object_span(lines, bt, name, occ)  # recompute after edits
            target = None
            for i in _body_indexes(lines, span):
                low = lines[i].lstrip().lower()
                if low.startswith(key.lower() + ' ') or low.startswith(key.lower() + '='):
                    target = i          # last occurrence wins, like the engine
            if target is not None:
                indent = _indent_of(lines[target]) or '    '
                if lines[target].strip() == f'{key} = {value}':
                    changes.append(Change('noop', f'{bt} {name} > {key}', str(value)))
                else:
                    changes.append(Change('set', f'{bt} {name} > {key}', str(value)))
                lines[target] = f'{indent}{key} = {value}'
            else:
                span = _object_span(lines, bt, name, occ)
                lines.insert(span[1], f'    {key} = {value}')
                changes.append(Change('add', f'{bt} {name} > {key}', str(value)))
                if key.lower() in MODULE_ONLY_KEYS:
                    changes.append(Change('note', f'{bt} {name} > {key}',
                                          'поле принадлежит модулю, а не объекту — '
                                          'скорее всего нужен modules[]'))

        for key in obj.get('remove', []) or []:
            span = _object_span(lines, bt, name, occ)
            removed = 0
            while True:
                hit = None
                for i in _body_indexes(lines, span):
                    low = lines[i].lstrip().lower()
                    if low.startswith(key.lower() + ' ') or low.startswith(key.lower() + '='):
                        hit = i
                        break
                if hit is None:
                    break
                del lines[hit]
                removed += 1
            kind = 'remove' if removed else 'skip'
            changes.append(Change(kind, f'{bt} {name} > {key}', f'{removed} строк'))

        for key, tokens in (obj.get('remove_tokens') or {}).items():
            span = _object_span(lines, bt, name, occ)
            target = None
            for i in _body_indexes(lines, span):
                low = lines[i].lstrip().lower()
                if low.startswith(key.lower() + ' ') or low.startswith(key.lower() + '='):
                    target = i          # last occurrence wins, like the engine
            if target is None:
                changes.append(Change('skip', f'{bt} {name} > {key}', 'нет ключа'))
                continue
            line = lines[target]
            indent = _indent_of(line) or '    '
            value = line.split('=', 1)[1] if '=' in line else ''
            words = value.split()
            kept = [w for w in words if w not in set(tokens)]
            dropped = [w for w in words if w in set(tokens)]
            if not dropped:
                changes.append(Change('noop', f'{bt} {name} > {key}',
                                      f'нет слов: {", ".join(tokens)}'))
                continue
            lines[target] = f'{indent}{key} = {" ".join(kept)}'
            changes.append(Change('set', f'{bt} {name} > {key}',
                                  f'убрано [{" ".join(dropped)}]'))

        for mod in obj.get('modules', []) or []:
            tag = mod.get('tag') or mod.get('name')
            span = _object_span(lines, bt, name, occ)
            rng = _module_span(lines, span[0], span[1], tag)
            body = [f'    {mod.get("type", "Behavior")} = {mod["name"]} {tag}']
            for k, v in (mod.get('entries') or {}).items():
                body.append(f'        {k} = {v}')
            body.append('    End')
            if rng:
                same = [l.strip() for l in lines[rng[0]:rng[1] + 1]] == [l.strip() for l in body]
                if same:
                    changes.append(Change('noop', f'{bt} {name} > {tag}'))
                else:
                    lines[rng[0]:rng[1] + 1] = body
                    changes.append(Change('module_update', f'{bt} {name} > {tag}'))
            else:
                lines[span[1]:span[1]] = body
                changes.append(Change('module_add', f'{bt} {name} > {tag}'))

        for tag in obj.get('remove_modules', []) or []:
            span = _object_span(lines, bt, name, occ)
            rng = _module_span(lines, span[0], span[1], tag)
            if rng:
                del lines[rng[0]:rng[1] + 1]
                changes.append(Change('module_remove', f'{bt} {name} > {tag}'))
            else:
                changes.append(Change('skip', f'{bt} {name} > {tag}', 'нет такого модуля'))

        for raw in obj.get('append_lines', []) or []:
            span = _object_span(lines, bt, name, occ)
            lines.insert(span[1], f'    {raw}')
            changes.append(Change('append', f'{bt} {name}', raw))

    for nb in manifest.get('new_blocks', []) or []:
        bt, name = nb['type'], nb['name']
        if _object_span(lines, bt, name) is not None:
            changes.append(Change('noop', f'{bt} {name}', 'уже есть'))
            continue
        _ensure_blank(lines)
        lines.append(f'{bt} {name}')
        for k, v in (nb.get('entries') or {}).items():
            lines.append(f'    {k} = {v}')
        for raw in nb.get('lines', []) or []:
            lines.append(f'    {raw}')
        lines.append('End')
        changes.append(Change('block_add', f'{bt} {name}'))

    while lines and lines[-1] == '':
        lines.pop()
    return '\n'.join(lines) + '\n', changes


def import_map(text: str, object_names: list[str] | None = None) -> dict:
    """Build a manifest out of an existing map.ini (bootstrap for a new project)."""
    doc = parse(text)
    wanted = {n.lower() for n in object_names} if object_names else None
    manifest: dict = {'map': '', 'objects': []}
    for blk in doc.blocks:
        if blk.type.lower() != 'object':
            continue
        if wanted and blk.name.lower() not in wanted:
            continue
        entry: dict = {'name': blk.name}
        sets = {e.key: e.value for e in blk.entries if not e.bare and e.key and e.value}
        if sets:
            entry['set'] = sets
        mods = []
        for child in blk.children:
            tag = child.module_tag or child.get('ModuleTag') or ''
            mods.append({
                'type': child.type,
                'name': child.name,
                'tag': tag,
                'entries': {e.key: e.value for e in child.entries if not e.bare and e.key},
            })
        if mods:
            entry['modules'] = mods
        manifest['objects'].append(entry)
    return manifest


def validate_manifest(manifest: dict) -> list[str]:
    errors: list[str] = []
    if not isinstance(manifest.get('objects', []), list):
        errors.append('objects должен быть списком')
    for i, obj in enumerate(manifest.get('objects', [])):
        if not obj.get('name'):
            errors.append(f'objects[{i}]: нет name')
        for mod in obj.get('modules', []) or []:
            if not mod.get('name'):
                errors.append(f'objects[{i}].modules: нет name')
            tag = mod.get('tag', '')
            if tag and not tag.startswith('ModuleTag'):
                errors.append(f'objects[{i}].modules[{mod.get("name")}]: tag должен начинаться с ModuleTag')
    for i, nb in enumerate(manifest.get('new_blocks', []) or []):
        if not nb.get('type') or not nb.get('name'):
            errors.append(f'new_blocks[{i}]: нужны type и name')
    return errors


def diff_summary(changes: list[Change]) -> str:
    if not changes:
        return 'изменений нет (манифест уже применён)'
    counts: dict[str, int] = {}
    for c in changes:
        counts[c.kind] = counts.get(c.kind, 0) + 1
    head = ', '.join(f'{k}={v}' for k, v in sorted(counts.items()))
    return head + '\n' + '\n'.join(f'  {c}' for c in changes)


# ---------------------------------------------------------------------------
# Патч-архив: положить изменённые PlayerTemplate / Object в .big мода,
# чтобы правка работала на всей карте, а не только в её папке.
# ---------------------------------------------------------------------------
def find_block_text(text: str, name: str, block_type: str = 'PlayerTemplate') -> str | None:
    """Вырезать текст блока `<type> <name> ... End` (вместе с вложенными)."""
    lines = text.replace('\r\n', '\n').replace('\r', '\n').split('\n')
    from .manifest import _object_span  # локальный импорт: избегаем циклов
    span = _object_span(lines, block_type, name)
    if not span:
        return None
    return '\n'.join(lines[span[0]:span[1] + 1]) + '\n'


def build_patch_inis(base_ini_text: str, manifest: dict,
                     patch_objects: list[str] | None = None,
                     patch_templates: list[str] | None = None) -> dict[str, str]:
    """Вернуть {имя_файла_в_архиве: текст} для патч-архива.

    Логика: берём исходный INI (из .big мода), применяем к нему manifest
    (objects + new_blocks) и кладём изменённые блоки отдельным файлом
    `data/ini/bfme_map_patch.ini`, который игра читает после основных.
    """
    updated, _changes = apply_manifest(base_ini_text, manifest)
    chunks: list[str] = [
        '; сгенерировано mapkit: патч карты, читается движком после основных INI',
    ]
    for name in (patch_templates or []):
        blk = find_block_text(updated, name, 'PlayerTemplate')
        if blk:
            chunks.append(blk.rstrip())
    for name in (patch_objects or []):
        blk = find_block_text(updated, name, 'Object')
        if blk:
            chunks.append(blk.rstrip())
    for nb in manifest.get('new_blocks', []) or []:
        if nb['type'] in ('PlayerTemplate', 'Object'):
            continue
        lines = [f"{nb['type']} {nb['name']}"]
        for k, v in (nb.get('entries') or {}).items():
            lines.append(f'    {k} = {v}')
        lines.append('End')
        chunks.append('\n'.join(lines))
    return {'data/ini/bfme_map_patch.ini': '\n\n'.join(chunks) + '\n'}


def load_manifest(path: str) -> dict:
    with open(path, 'r', encoding='utf-8') as fh:
        return json.load(fh)


def save_manifest(manifest: dict, path: str) -> None:
    with open(path, 'w', encoding='utf-8', newline='\n') as fh:
        json.dump(manifest, fh, ensure_ascii=False, indent=2)
        fh.write('\n')
