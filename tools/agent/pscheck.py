#!/usr/bin/env python3
"""Проверка синтаксиса PowerShell без Windows (tree-sitter).

    pip install tree_sitter tree_sitter_powershell
    python tools/agent/pscheck.py bridge/bridge.ps1 projects/bfme/project.ps1

Дополнительно требует UTF-8 BOM в .ps1 — иначе PowerShell 5.1 читает файл как
ANSI и кириллица в строках ломает парсер (ровно та ошибка, что мы поймали).
"""

from __future__ import annotations

import re
import sys


def check(path: str) -> list[str]:
    src = open(path, 'rb').read()
    problems: list[str] = []
    if not src.startswith(b'\xef\xbb\xbf'):
        problems.append('нет UTF-8 BOM (PowerShell 5.1 прочтёт файл как ANSI)')
    if b'\r\n' not in src:
        problems.append('нет CRLF переводов строк')

    try:
        from tree_sitter import Language, Parser
        import tree_sitter_powershell as tsp
    except ImportError:
        problems.append('нет tree_sitter (pip install tree_sitter tree_sitter_powershell)')
        return problems

    tree = Parser(Language(tsp.language())).parse(src)
    stack = [tree.root_node]
    while stack:
        node = stack.pop()
        if node.type == 'ERROR' or node.is_missing:
            row, col = node.start_point
            problems.append(f'ERROR {node.type} at {row + 1}:{col + 1}')
        stack.extend(node.children)
    return problems


PARAMS = {'Repo': 'owner/name', 'Token': '', 'MapDir': '', 'RepoDir': '',
          'MapName': '', 'GitHubUser': '', 'PollSeconds': ''}


# присваивание самому параметру легально и часто нужно (это не затенение,
# а «уточнение значения»); ошибкой было только переиспользование имени
# под совершенно другую сущность — путь вместо owner/name.
# Имена параметров, которые скрипт намеренно переустанавливает сам.
# Ключ -> (регэксп значения, пояснение). Пустой allow = разрешено любое значение.
SHADOW_ALLOW = {
    'Repo': (r'Creative36711/', 'только имя репозитория'),
    'Token': (r'.', 'токен можно уточнять'),
    'MapDir': (r'.', 'папку карты можно уточнять'),
    'RepoDir': (r'^(Get-RepoDirOf|\$fromRepo)$', 'значение приходит из резолвера/папки скрипта'),
}


DRIVE_TRAP = re.compile(r'\$([A-Za-z_][A-Za-z0-9_]*):(?![:\\])')
DRIVE_SAFE = {'env', 'script', 'global', 'local', 'private', 'function', 'variable', 'using',
              'scope', 'alias', 'args', 'input', 'this', 'psitem', 'error', 'host'}


def check_drive_trap(path: str) -> list[str]:
    """PowerShell читает `$name:` как переменную с именем диска (`$env:`, `$script:`).

    Именно так падал мост: `"*$sid:(F)"` -> InvalidVariableReferenceWithDrive.
    Спасает `${name}:`. Ловим все имена, кроме известных областей видимости.
    """
    problems = []
    text = open(path, encoding='utf-8-sig').read()
    for i, line in enumerate(text.splitlines(), 1):
        if line.lstrip().startswith('#'):
            continue
        for m in DRIVE_TRAP.finditer(line):
            if m.group(1).lower() not in DRIVE_SAFE:
                problems.append(f"{i}: ${m.group(1)}: - двоеточие читается как имя диска, нужно ${{{m.group(1)}}}:")
    return problems


def check_shadowing(path: str) -> list[str]:
    """PowerShell нечувствителен к регистру: `$repo = <путь>` затирает параметр $Repo.

    Ровно так self test однажды попытался ходить в API по пути
    ``C:\\Users\\Creative\\bfme-mod`` вместо имени репозитория.
    """
    text = open(path, encoding='utf-8-sig').read()
    problems = []
    for name, what in PARAMS.items():
        # объявление локальной переменной с тем же именем в любом регистре
        hits = re.findall(r'^\s*\$(%s)\s*=\s*(.+?)\s*$' % name, text, re.I | re.M)
        allow = SHADOW_ALLOW.get(name)
        for got, value in hits:
            value = value.strip()
            if allow and re.search(allow[0], value):
                continue
            problems.append(f'локальная ${got} затеняет параметр ${name} ({value[:40]})')
    return problems


def main(argv: list[str]) -> int:
    failed = 0
    for path in argv:
        problems = check(path) + check_shadowing(path) + check_drive_trap(path)
        if problems:
            failed += 1
            print(f'== {path}')
            for p in problems:
                print('  ', p)
        else:
            print(f'ok {path}')
    return 1 if failed else 0


if __name__ == '__main__':
    raise SystemExit(main(sys.argv[1:]))
