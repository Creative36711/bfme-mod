"""Parsing and merging of Sage `.str` translation files (map.str).

Syntax
------
    LABEL: Value text up to end of line
    // comment

Labels may be prefixed with a language scope:

    ENG:SomeLabel   : English text
    GER:SomeLabel   : German text

or a section header written as `LANGUAGE "English"` in RotWK-era files. Both are
handled; text is kept verbatim (Sage tolerates trailing spaces, and MapCache
depends on exact label order).
"""

from __future__ import annotations

import re
from dataclasses import dataclass, field

_LABEL_RE = re.compile(
    r'^(?P<prefix>(?:[A-Za-z]{3}:)?)(?P<label>[A-Za-z0-9_\-\.#\[\] ]+?)\s*:\s?(?P<text>.*)$'
)


@dataclass
class StrEntry:
    label: str
    text: str
    prefix: str = ''          # e.g. 'ENG:'
    line: int = 0
    raw: str = ''             # original line, for lossless rewrite

    @property
    def full_label(self) -> str:
        return f'{self.prefix}{self.label}'

    def __repr__(self) -> str:
        return f'<StrEntry {self.full_label!r}={self.text!r} line={self.line}>'


@dataclass
class StrFile:
    entries: list[StrEntry] = field(default_factory=list)
    lines: list[str] = field(default_factory=list)   # original file, line by line

    def _render_line(self, entry: StrEntry) -> str:
        return f'{entry.full_label}: {entry.text}'

    def render(self) -> str:
        if not self.lines:
            return '\n'.join(self._render_line(e) for e in self.entries) + '\n'
        out = list(self.lines)
        # entries remember their index through `line` (1-based); appended
        # entries already exist in `lines`, so nothing extra to do
        for e in self.entries:
            idx = e.line - 1
            if 0 <= idx < len(out):
                out[idx] = self._render_line(e)
        text = '\n'.join(out)
        if not text.endswith('\n'):
            text += '\n'
        return text

    def get(self, label: str) -> str | None:
        target = label.lower()
        for e in reversed(self.entries):
            if e.full_label.lower() == target or e.label.lower() == target:
                return e.text
        return None

    def set(self, label: str, text: str) -> bool:
        """Update an existing label; return False when absent."""
        target = label.lower()
        for e in reversed(self.entries):
            if e.full_label.lower() == target or e.label.lower() == target:
                e.text = text
                return True
        return False

    def add(self, label: str, text: str, prefix: str = '') -> StrEntry:
        entry = StrEntry(label=label, text=text, prefix=prefix)
        self.entries.append(entry)
        rendered = self._render_line(entry)
        # держим файл завершённым переводом строки: вставляем перед «пустой» строкой
        if self.lines and self.lines[-1] == '':
            self.lines.insert(len(self.lines) - 1, rendered)
            entry.line = len(self.lines) - 1
        else:
            self.lines.append(rendered)
            entry.line = len(self.lines)
        return entry


def parse_str(text: str) -> StrFile:
    file = StrFile()
    for i, raw in enumerate(text.replace('\r\n', '\n').replace('\r', '\n').split('\n'), start=1):
        file.lines.append(raw)
        stripped = raw.strip()
        if not stripped or stripped.startswith('//') or stripped.startswith(';'):
            continue
        if stripped.upper().startswith('LANGUAGE '):
            continue
        m = _LABEL_RE.match(stripped)
        if not m:
            continue
        file.entries.append(StrEntry(
            label=m.group('label').strip(),
            text=m.group('text'),
            prefix=m.group('prefix'),
            line=i,
            raw=raw,
        ))
    return file


def parse_str_file(path: str, encoding: str = 'cp1252') -> StrFile:
    with open(path, 'rb') as fh:
        return parse_str(fh.read().decode(encoding, errors='replace'))


# --------------------------------------------------------------------------
# map.str как артефакт: метки берутся из манифеста в git
# --------------------------------------------------------------------------
def apply_str_manifest(text: str, manifest: dict) -> tuple[str, list[str]]:
    """Идемпотентно применить {"labels": {"LABEL": "текст"}} к map.str.

    Возвращает (новый текст, список человекочитаемых изменений).
    Существующие метки обновляются на месте, новые добавляются в конец,
    порядок остальных строк не трогается (MapCache любит стабильность).
    """
    f = parse_str(text)
    changes: list[str] = []
    labels = manifest.get('labels') or {}
    translate = manifest.get('translate') or {}

    for label, value in labels.items():
        current = f.get(label)
        if current == value:
            changes.append(f'noop  {label}')
            continue
        if f.set(label, value):
            changes.append(f'set   {label}')
        else:
            f.add(label, value)
            changes.append(f'add   {label}')

    # необязательный словарь для будущих языков: {"RU": {"LABEL": "текст"}}
    for prefix, mapping in translate.items():
        for label, value in mapping.items():
            full = f'{prefix}:{label}'
            if f.get(full) == value:
                changes.append(f'noop  {full}')
                continue
            if f.set(full, value):
                changes.append(f'set   {full}')
            else:
                f.add(label, value, prefix=f'{prefix}:')

    return f.render(), changes
