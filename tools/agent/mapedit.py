#!/usr/bin/env python3
"""Точечные правки map.ini: тот же набор операций, что у PowerShell-агента.

Зеркало функций `Set-MapValue` / `Set-MapTokens` из `projects/bfme/project.ps1`.
Зачем два раза: на ПК агент работает без python, но каждая операция обязана
быть проверяемой здесь, в тестах и в CI. Поведение обязано совпадать —
на это есть тесты `tools/agent/tests/test_mapedit.py`.

Операции:
    map_set    {object, type?, key, value, occurrence?, create?}
    map_token  {object, type?, key, remove: [слова]}
    map_read   {object, type?}            -> текст блока
    lint       {}                         -> баланс блоков и счётчики
"""

from __future__ import annotations

import argparse
import json
import os
import re
import shutil
import sys
import time

ENCODING = 'cp1251'

BLOCK_TYPES = (
    'Object', 'Weapon', 'CommandSet', 'Upgrade', 'ModifierList', 'Armor', 'Science',
    'SpecialPower', 'CommandButton', 'Locomotor', 'FXList', 'OCL', 'PlayerTemplate',
    'MappedImage', 'WeaponBonus', 'AIBudget', 'Team', 'Side',
)

BLOCK_TYPE_RE = re.compile(r'^(%s)\s+\S+' % '|'.join(BLOCK_TYPES), re.I)
# `Behavior = Body ModuleTag_X` — заголовок модуля (после '=' имя + ModuleTag_*)
MODULE_HEADER_EQ_RE = re.compile(
    r'^(Behavior|Draw|ClientBehavior|Weapon|Body|Module)\s*=\s*\S+\s+ModuleTag\S*', re.I)

# директивы правки объектов — это НЕ заголовки блоков
DIRECTIVES = {
    'removemodule', 'addmodule', 'replacemodule', 'addupgrade', 'removeupgrade',
    'removeallupgrades', 'addscience', 'removescience', 'addbehavior',
    'removebehavior', 'replacebehavior', 'removeweapon', 'removeallweapons',
}
MODULE_HEADER_RE = re.compile(r'^(Object|Module|Behavior|Draw|Body|Armor|ExperienceLevel|'
                              r'LocomotorSet|WeaponSet|ClientBehavior|Weapon)\s+\S+', re.I)
MODULE_EQ_RE = re.compile(r'^(Behavior|Draw|ClientBehavior|Weapon)\s*=', re.I)
END_RE = re.compile(r'^End\b', re.I)


def read_text(path: str) -> str:
    with open(path, 'rb') as fh:
        return fh.read().decode(ENCODING, errors='replace')


def write_text(path: str, text: str, backup: bool = True) -> str | None:
    bak = None
    if backup and os.path.isfile(path):
        bak = f'{path}.{time.strftime("%Y%m%d-%H%M%S")}.bak'
        shutil.copy2(path, bak)
    with open(path, 'wb') as fh:
        fh.write(text.encode(ENCODING, errors='replace'))
    return bak


def split_lines(text: str) -> list[str]:
    return re.split(r'\r\n|\n|\r', text)


def block_span(lines: list[str], name: str, block_type: str = 'Object',
               occurrence: int = 0) -> tuple[int, int] | None:
    spans: list[tuple[int, int]] = []
    depth = 0
    open_at = -1
    for i, line in enumerate(lines):
        t = line.strip()
        if not t or t.startswith(';') or t.startswith('//'):
            continue
        if depth == 0:
            parts = t.split()
            if len(parts) == 2 and parts[0] == block_type and parts[1] == name:
                open_at, depth = i, 1
                continue
            if len(parts) == 2 and BLOCK_TYPE_RE.match(t):
                depth = 1
                continue
        else:
            if END_RE.match(t):
                depth -= 1
                if depth == 0 and open_at >= 0:
                    spans.append((open_at, i))
                    open_at = -1
                continue
            if MODULE_HEADER_RE.match(t) or MODULE_EQ_RE.match(t):
                depth += 1
    if not spans:
        return None
    return spans[min(occurrence, len(spans) - 1)]


def is_block_header(line: str) -> bool:
    """Строка открывает блок? Учитывает `Object Foo 2`, `Behavior = Body ModuleTag_X`
    и не считает заголовком директивы вида `RemoveModule ModuleTag_X`."""
    t = line.strip()
    if not t or t.startswith(';') or t.startswith('//') or END_RE.match(t):
        return False
    if re.search(r'=(?!=)', t):
        return bool(MODULE_HEADER_EQ_RE.match(t))
    words = t.split()
    if len(words) < 2:
        return False
    if words[0].lower() in DIRECTIVES:
        return False
    return True


def body_indexes(lines: list[str], span: tuple[int, int]) -> list[int]:
    """Индексы строк, лежащих непосредственно в блоке (не во вложенных модулях)."""
    out: list[int] = []
    depth = 1
    for i in range(span[0] + 1, span[1]):
        t = lines[i].strip()
        if not t or t.startswith(';') or t.startswith('//'):
            if depth == 1:
                out.append(i)
            continue
        if END_RE.match(t):
            depth -= 1
            continue
        if MODULE_HEADER_RE.match(t) or MODULE_EQ_RE.match(t):
            depth += 1
            continue
        if depth == 1:
            out.append(i)
    return out


def balance_report(lines: list[str]) -> list[str]:
    depth = 0
    problems: list[str] = []
    for i, line in enumerate(lines):
        t = line.strip()
        if not t or t.startswith(';') or t.startswith('//'):
            continue
        if END_RE.match(t):
            depth -= 1
            if depth < 0:
                problems.append(f'line {i + 1}: лишний End')
                depth = 0
            continue
        if is_block_header(t):
            depth += 1
    if depth:
        problems.append(f'незакрытых блоков: {depth}')
    return problems


def _key_pattern(key: str) -> re.Pattern:
    return re.compile(r'^\s*%s\s*(=|$|\s)' % re.escape(key), re.I)


def set_value(lines: list[str], op: dict) -> tuple[list[str], list[str], bool]:
    btype = op.get('type', 'Object')
    name = op['object']
    report: list[str] = []
    span = block_span(lines, name, btype, int(op.get('occurrence', 0)))
    if span is None:
        if not op.get('create'):
            return lines, [f'SKIP {btype} {name}: блока нет в map.ini'], False
        while lines and lines[-1].strip() == '':
            lines.pop()
        lines = lines + ['', f'{btype} {name}', f'    {op["key"]} = {op["value"]}', 'End']
        return lines, [f'ADD {btype} {name} + {op["key"]} = {op["value"]}'], True

    pat = _key_pattern(op['key'])
    hit = -1
    for i in body_indexes(lines, span):
        if pat.match(lines[i]):
            hit = i               # последнее вхождение, как в движке
    if hit >= 0:
        indent = re.match(r'^\s*', lines[hit]).group(0)
        report.append(f'SET {btype} {name}: {lines[hit].strip()} -> {op["key"]} = {op["value"]}')
        lines[hit] = f'{indent}{op["key"]} = {op["value"]}'
    else:
        lines.insert(span[1], f'    {op["key"]} = {op["value"]}')
        report.append(f'ADD {btype} {name}: {op["key"]} = {op["value"]}')
    return lines, report, True


def set_tokens(lines: list[str], op: dict) -> tuple[list[str], list[str], bool]:
    btype = op.get('type', 'Object')
    name = op['object']
    span = block_span(lines, name, btype)
    if span is None:
        return lines, [f'SKIP {btype} {name}: блока нет'], False
    pat = re.compile(r'^\s*%s\s*=' % re.escape(op['key']), re.I)
    hit = -1
    for i in body_indexes(lines, span):
        if pat.match(lines[i]):
            hit = i
    if hit < 0:
        return lines, [f'SKIP {btype} {name}: нет ключа {op["key"]}'], False

    indent = re.match(r'^\s*', lines[hit]).group(0)
    head, value = lines[hit].split('=', 1)
    tokens = value.split()
    remove = list(op.get('remove', []))
    kept = [t for t in tokens if t not in remove]
    removed = [t for t in tokens if t in remove]
    if not removed:
        return lines, [f'NOOP {btype} {name} > {op["key"]}: нет слов {", ".join(remove)}',
                       f'     сейчас: {value.strip()}'], False
    lines[hit] = f'{head.rstrip()} = {" ".join(kept)}'
    return lines, [f'EDIT {btype} {name} > {op["key"]}',
                   f'     убрано : {" ".join(removed)}',
                   f'     осталось: {" ".join(kept)}'], True


def apply_ops(path: str, ops: list[dict], backup: bool = True) -> dict:
    if not os.path.isfile(path):
        return {'status': 'error', 'output': f'нет файла {path}'}
    original = read_text(path)
    lines = split_lines(original)
    original_lines = list(lines)
    report: list[str] = []
    changed = False

    for op in ops:
        kind = op['op']
        if kind == 'set':
            lines, rep, ch = set_value(lines, op)
        elif kind == 'token':
            lines, rep, ch = set_tokens(lines, op)
        else:
            rep, ch = [f'SKIP неизвестная операция {kind}'], False
        report += rep
        changed = changed or ch

    if not changed:
        return {'status': 'ok', 'changed': False, 'output': '\n'.join(report)}

    before = balance_report(original_lines)
    after = balance_report(lines)
    if len(after) > len(before):
        return {'status': 'rejected', 'changed': False,
                'output': '\n'.join(report) + '\nПРАВКА УХУДШИЛА БАЛАНС БЛОКОВ, файл не тронут:\n'
                          + '\n'.join(after)}

    text = '\r\n'.join(lines)
    bak = write_text(path, text, backup)
    note = f'\n(в файле уже было замечаний: {len(before)} — это нормально для карт)' \
        if before else ''
    return {'status': 'ok', 'changed': True, 'backup': bak,
            'output': '\n'.join(report) + f'\nзаписано: {path}' + note}


def lint(path: str) -> dict:
    text = read_text(path)
    lines = split_lines(text)
    problems = balance_report(lines)
    objects = sum(1 for l in lines if re.match(r'^Object\s+\S+\s*$', l))
    return {'status': 'ok' if not problems else 'error',
            'lines': len(lines), 'objects': objects, 'problems': problems}


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description='точечные правки map.ini')
    ap.add_argument('--ini', required=True)
    ap.add_argument('--ops', help='JSON-файл со списком операций')
    ap.add_argument('--op', action='append', default=[], help='операция как JSON-строка')
    ap.add_argument('--lint', action='store_true')
    ap.add_argument('--no-backup', action='store_true')
    args = ap.parse_args(argv)

    if args.lint:
        print(json.dumps(lint(args.ini), ensure_ascii=False, indent=2))
        return 0

    ops: list[dict] = []
    if args.ops:
        with open(args.ops, encoding='utf-8') as fh:
            data = json.load(fh)
        ops = data['ops'] if isinstance(data, dict) else data
    for raw in args.op:
        ops.append(json.loads(raw))
    if not ops:
        print('нет операций: --ops файл или --op json', file=sys.stderr)
        return 1

    res = apply_ops(args.ini, ops, backup=not args.no_backup)
    print(json.dumps(res, ensure_ascii=False, indent=2))
    return 0 if res['status'] == 'ok' else 1


if __name__ == '__main__':
    raise SystemExit(main())
