#!/usr/bin/env python3
"""Собрать локальную документацию по модулям Sage INI из исходников OpenSAGE.

Зачем: у каждого модуля (`Behavior = AutoHealBehavior ModuleTag_X`) в OpenSAGE
есть C# класс, внутри которого — `FieldParseTable` (точные имена полей и их
типы) и XML-комментарии. Это самый надёжный справочник «какие ключи принимает
модуль», точнее вики и точнее форумов.

Запуск:
    python build.py --list AutoHealBehavior PhysicsBehavior ...   # выбранные
    python build.py --all                                         # всё под Logic/Object
    python build.py --search heal                                 # что есть по теме

Нужен доступ к api.github.com. В песочнице используется `gh`, на ПК —
обычный HTTPS (по желанию с GITHUB_TOKEN, чтобы не ловить лимиты).
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import re
import subprocess
import sys
import urllib.request

REPO = 'OpenSAGE/OpenSAGE'
BRANCH = 'master'
TREE_GLOB = 'src/OpenSage.Game/Logic/Object/'
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'docs', 'sage-modules')

_cache: dict[str, str] = {}


def _api(path: str) -> dict | list:
    if 'gh' in os.environ.get('SAGE_DOCS_USE', 'gh') and _have_gh():
        res = subprocess.run(['gh', 'api', f'repos/{REPO}/{path}'],
                             capture_output=True, text=True)
        if res.returncode != 0:
            raise RuntimeError(res.stderr.strip()[:300])
        return json.loads(res.stdout)
    url = f'https://api.github.com/repos/{REPO}/{path}'
    req = urllib.request.Request(url, headers={'User-Agent': 'bfme-sage-docs'})
    token = os.environ.get('GITHUB_TOKEN')
    if token:
        req.add_header('Authorization', f'Bearer {token}')
    with urllib.request.urlopen(req, timeout=60) as fh:
        return json.load(fh)


def _have_gh() -> bool:
    try:
        return subprocess.run(['gh', '--version'], capture_output=True).returncode == 0
    except OSError:
        return False


def list_files() -> list[str]:
    tree = _api(f'git/trees/{BRANCH}?recursive=1')
    return [t['path'] for t in tree.get('tree', [])
            if t['path'].startswith(TREE_GLOB) and t['path'].endswith('.cs')
            and not t['path'].endswith('.Tests.cs')]


def fetch(path: str) -> str:
    if path in _cache:
        return _cache[path]
    data = _api(f'contents/{path}?ref={BRANCH}')
    text = base64.b64decode(data['content']).decode('utf-8', errors='replace')
    _cache[path] = text
    return text


# ------------------------------------------------------------------ parsing --
CLASS_RE = re.compile(r'public\s+(?:sealed\s+)?class\s+(\w+)\s*(?::\s*([\w<>, ]+))?')
FIELDS_RE = re.compile(r'\{\s*"([^"]+)"\s*,\s*\(parser,\s*x\)\s*=>\s*(.+?)\s*\}')
# комментарии ищем блоком, который стоит непосредственно перед объявлением
DOC_BLOCK_RE = re.compile(
    r'((?:[ \t]*///[^\n]*\n)+)[ \t]*public\s+[\w<>\[\], .?]+\s+(?P<name>\w+)\s*[{;]')


def clean_doc(block: str) -> str:
    m = re.search(r'<summary>\s*(.*?)\s*</summary>', block, re.S)
    body = m.group(1) if m else block
    body = re.sub(r'<see cref="[^"]*"\s*/>', '', body)
    body = re.sub(r'<[^>]+>', '', body)
    body = ' '.join(line.strip().lstrip('/').strip() for line in body.splitlines())
    return ' '.join(body.split())


def module_name_from_file(path: str) -> str:
    base = os.path.basename(path)[:-3]
    return re.sub(r'ModuleData$', '', base)


def parse_module(path: str) -> dict | None:
    text = fetch(path)
    cls = None
    for m in CLASS_RE.finditer(text):
        if m.group(1).endswith('ModuleData'):
            cls = m
            break
    if cls is None:
        m = CLASS_RE.search(text)
        if not m:
            return None
        cls = m
    class_name = cls.group(1)
    base = (cls.group(2) or '').split(',')[0].strip()

    # XML-док по свойствам: имя -> текст
    docs: dict[str, str] = {}
    for dm in DOC_BLOCK_RE.finditer(text):
        docs[dm.group('name')] = clean_doc(dm.group(1))

    fields = []
    for fm in FIELDS_RE.finditer(text):
        key = fm.group(1)
        expr = fm.group(2)
        ptype = ''
        pm = re.search(r'parser\.(\w+)', expr)
        if pm:
            ptype = pm.group(1)
        target = ''
        tm = re.search(r'x\.(\w+)\s*=', expr)
        if tm:
            target = tm.group(1)
        fields.append({'key': key, 'parser': ptype, 'prop': target, 'doc': docs.get(target, '')})

    return {
        'module': module_name_from_file(path),
        'class': class_name,
        'base': base,
        'path': path,
        'fields': fields,
    }


TYPE_RU = {
    'ParseFloat': 'число',
    'ParseInteger': 'целое',
    'ParseBoolean': 'да/нет',
    'ParseTimeMillisecondsToLogicFrames': 'время, мс',
    'ParseAssetReference': 'ссылка на ассет',
    'ParseEnumBitArray': 'набор флагов',
    'ParseEnum': 'одно значение из списка',
    'ParseString': 'строка',
    'ParseQuotedString': 'строка в кавычках',
    'ParseAngle': 'угол',
    'ParsePercentage': 'процент',
    'ParseColorRgb': 'цвет',
}


def render(module: dict) -> str:
    lines = [f"# {module['module']}", '']
    lines.append(f"`{module['class']}` : `{module['base'] or '—'}`  ")
    lines.append(f"источник: OpenSAGE `{module['path']}`")
    lines.append('')
    if not module['fields']:
        lines.append('Поля не найдены (модуль без `FieldParseTable` или унаследован).')
        return '\n'.join(lines) + '\n'
    lines.append('| поле | тип | пояснение |')
    lines.append('|---|---|---|')
    for f in module['fields']:
        t = TYPE_RU.get(f['parser'], f['parser'])
        doc = (f['doc'] or '').replace('|', '\\|')
        lines.append(f"| `{f['key']}` | {t} | {doc} |")
    lines.append('')
    lines.append('```ini')
    lines.append(f"Behavior = {module['module']} ModuleTag_Example")
    for f in module['fields'][:6]:
        sample = {'ParseFloat': '1.0', 'ParseInteger': '1', 'ParseBoolean': 'No',
                  'ParseTimeMillisecondsToLogicFrames': '1000',
                  'ParseAssetReference': 'FX_Foo'}.get(f['parser'], '...')
        lines.append(f"    {f['key']} = {sample}")
    lines.append('End')
    lines.append('```')
    return '\n'.join(lines) + '\n'


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description='документация модулей Sage из OpenSAGE')
    ap.add_argument('--all', action='store_true')
    ap.add_argument('--list', nargs='*', default=[])
    ap.add_argument('--search', default='')
    ap.add_argument('--out', default=OUT_DIR)
    ap.add_argument('--json', default='')
    args = ap.parse_args(argv)

    files = list_files()
    if args.search:
        pat = re.compile(args.search, re.I)
        for f in files:
            if pat.search(os.path.basename(f)):
                print(f)
        print(f'--- {len(files)} файлов в индексе', file=sys.stderr)
        return 0

    wanted = files if args.all else [
        f for f in files
        if module_name_from_file(f).lower() in {w.lower() for w in args.list}
    ]
    if not wanted:
        print('нечего собирать: укажи --list <ИмяМодуля,...> или --all', file=sys.stderr)
        return 1

    os.makedirs(args.out, exist_ok=True)
    summary = []
    for path in sorted(wanted):
        try:
            mod = parse_module(path)
        except Exception as exc:
            print(f'  [!] {path}: {exc}', file=sys.stderr)
            continue
        if not mod:
            continue
        with open(os.path.join(args.out, f"{mod['module']}.md"), 'w', encoding='utf-8') as fh:
            fh.write(render(mod))
        summary.append(mod)
        print(f"  {mod['module']:<40} полей: {len(mod['fields'])}")

    index = ['# Модули Sage — локальный справочник', '',
             'Сгенерировано из исходников OpenSAGE (`tools/sage-docs/build.py`).',
             'Точные имена полей и типы — из `FieldParseTable`, пояснения — из XML-доков.', '',
             '| модуль | полей | базовый класс |', '|---|---|---|']
    for mod in sorted(summary, key=lambda m: m['module'].lower()):
        index.append(f"| [{mod['module']}]({mod['module']}.md) | {len(mod['fields'])} | `{mod['base'] or '—'}` |")
    with open(os.path.join(args.out, 'INDEX.md'), 'w', encoding='utf-8') as fh:
        fh.write('\n'.join(index) + '\n')

    if args.json:
        with open(args.json, 'w', encoding='utf-8') as fh:
            json.dump(summary, fh, ensure_ascii=False, indent=1)

    print(f'готово: {len(summary)} модулей -> {args.out}')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
