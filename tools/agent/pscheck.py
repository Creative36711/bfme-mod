#!/usr/bin/env python3
"""Проверка синтаксиса PowerShell без Windows (tree-sitter).

    pip install tree_sitter tree_sitter_powershell
    python tools/agent/pscheck.py agent/build-agent.ps1

Дополнительно требует UTF-8 BOM в .ps1 — иначе PowerShell 5.1 читает файл как
ANSI и кириллица в строках ломает парсер (ровно та ошибка, что мы поймали).
"""

from __future__ import annotations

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


def main(argv: list[str]) -> int:
    failed = 0
    for path in argv:
        problems = check(path)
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
