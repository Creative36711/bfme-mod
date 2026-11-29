"""Sage .ini tokenizer with byte-exact round-trip.

Design goals
------------
1. Never lose information: every byte of the input is owned by exactly one
   token, so `render(parse(text)) == text` for any input, including broken ones.
2. Never raise on malformed input: the modding community's files are full of
   missing End, stray semicolons, duplicated blocks. A strict parser would just
   refuse to work on exactly the files we need to fix.
3. Track the *path* of every block (`Object MordorBalrog > Module Tag`), because
   BFME map.ini overrides are matched by type+name, not by line number.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from typing import Iterator


@dataclass
class Token:
    kind: str          # ws | comment | newline | string | word | eq | semi | sep
    text: str
    line: int          # 1-based
    col: int           # 1-based


_WORD_STOP = set(' \t\r\f\v=;')


def tokenize(text: str) -> list[Token]:
    """Split `text` into lossless tokens."""
    tokens: list[Token] = []
    i = 0
    n = len(text)
    line = 1
    line_start = 0

    def col(pos: int) -> int:
        return pos - line_start + 1

    while i < n:
        c = text[i]

        # newline (keep \r\n as a single token so round-trip is trivial)
        if c == '\n':
            tokens.append(Token('newline', '\n', line, col(i)))
            i += 1
            line += 1
            line_start = i
            continue
        if c == '\r':
            if i + 1 < n and text[i + 1] == '\n':
                tokens.append(Token('newline', '\r\n', line, col(i)))
                i += 2
            else:
                tokens.append(Token('newline', '\r', line, col(i)))
                i += 1
            line += 1
            line_start = i
            continue

        # horizontal whitespace
        if c in ' \t\f\v':
            j = i
            while j < n and text[j] in ' \t\f\v':
                j += 1
            tokens.append(Token('ws', text[i:j], line, col(i)))
            i = j
            continue

        # comment: ';' or '//' to end of line
        if c == ';' or (c == '/' and i + 1 < n and text[i + 1] == '/'):
            j = i
            while j < n and text[j] not in '\r\n':
                j += 1
            kind = 'semi_comment' if c == ';' else 'comment'
            tokens.append(Token(kind, text[i:j], line, col(i)))
            i = j
            continue

        if c == '=':
            tokens.append(Token('eq', '=', line, col(i)))
            i += 1
            continue

        if c == ';':
            tokens.append(Token('semi', ';', line, col(i)))
            i += 1
            continue

        # quoted string: "..." (Sage allows unterminated, treat gracefully)
        if c == '"':
            j = i + 1
            while j < n and text[j] != '"' and text[j] not in '\r\n':
                if text[j] == '\\' and j + 1 < n:
                    j += 2
                    continue
                j += 1
            if j < n and text[j] == '"':
                j += 1
            tokens.append(Token('string', text[i:j], line, col(i)))
            i = j
            continue

        # every other run is a word; ':' separates label from value, so it is
        # kept inside the word ('Behavior = Foo ModuleTag' style keys never
        # contain ':' but '#define' and paths do).
        j = i
        while j < n and text[j] not in _WORD_STOP and text[j] not in '\r\n':
            j += 1
        if j == i:
            # only possible for a lone separator we do not know
            tokens.append(Token('sep', c, line, col(i)))
            i += 1
            continue
        tokens.append(Token('word', text[i:j], line, col(i)))
        i = j

    return tokens


@dataclass
class Entry:
    """One `Key = Value` (or bare `Word`) inside a block."""
    key: str
    value: str = ''
    key_token: Token | None = None
    tokens: list[Token] = field(default_factory=list)
    inline_comment: str = ''
    bare: bool = False

    @property
    def line(self) -> int:
        return self.key_token.line if self.key_token else 0

    def value_tokens(self) -> list[str]:
        """Whitespace-separated parts of the value, quotes preserved."""
        return split_value(self.value)


def split_value(value: str) -> list[str]:
    """Split a raw value into parts, keeping quoted strings intact."""
    parts: list[str] = []
    buf = ''
    in_quote = False
    i = 0
    while i < len(value):
        c = value[i]
        if c == '"':
            in_quote = not in_quote
            buf += c
        elif c in ' \t' and not in_quote:
            if buf:
                parts.append(buf)
                buf = ''
        else:
            buf += c
        i += 1
    if buf:
        parts.append(buf)
    return parts


@dataclass
class Block:
    """A `Type Name` ... `End` region."""
    type: str
    name: str
    header_tokens: list[Token] = field(default_factory=list)
    entries: list[Entry] = field(default_factory=list)
    children: list['Block'] = field(default_factory=list)
    closed: bool = True                 # False => `End` missing
    end_tokens: list[Token] = field(default_factory=list)
    parent: 'Block | None' = None
    module_tag: str = ''                # `Behavior = Body ModuleTag_X` -> ModuleTag_X
    inline_comment: str = ''            # comment on the header line

    @property
    def line(self) -> int:
        return self.header_tokens[0].line if self.header_tokens else 0

    @property
    def key(self) -> tuple[str, str]:
        return (self.type.lower(), self.name.lower())

    def path(self) -> list[tuple[str, str]]:
        node: Block | None = self
        out: list[tuple[str, str]] = []
        while node is not None:
            out.append(node.key)
            node = node.parent
        return list(reversed(out))

    def find_children(self, block_type: str, name: str | None = None) -> list['Block']:
        t = block_type.lower()
        n = name.lower() if name is not None else None
        return [b for b in self.children
                if b.type.lower() == t and (n is None or b.name.lower() == n)]

    def get_entries(self, key: str) -> list[Entry]:
        k = key.lower()
        return [e for e in self.entries if not e.bare and e.key.lower() == k]

    def get(self, key: str, default: str | None = None) -> str | None:
        found = self.get_entries(key)
        return found[-1].value if found else default

    def walk(self) -> Iterator['Block']:
        yield self
        for child in self.children:
            yield from child.walk()

    def __repr__(self) -> str:
        return f'<Block {self.type} {self.name!r} line={self.line} entries={len(self.entries)} children={len(self.children)}{"" if self.closed else " UNCLOSED"}>'


@dataclass
class Document:
    tokens: list[Token]
    blocks: list[Block]
    stray: list[Token] = field(default_factory=list)   # tokens outside any block

    def find_blocks(self, block_type: str, name: str | None = None) -> list[Block]:
        t = block_type.lower()
        n = name.lower() if name is not None else None
        out: list[Block] = []
        for root in self.blocks:
            for b in root.walk():
                if b.type.lower() == t and (n is None or b.name.lower() == n):
                    out.append(b)
        return out

    def walk(self) -> Iterator[Block]:
        for root in self.blocks:
            yield from root.walk()


def render(tokens: list[Token]) -> str:
    return ''.join(t.text for t in tokens)


def render_block(block: Block, indent: str = '    ') -> str:
    """Plain text form of a block subtree (2-space/Sage style, no comments)."""
    lines: list[str] = []
    _render_block_into(block, lines, indent, 0)
    return '\n'.join(lines)


def _render_block_into(block: Block, lines: list[str], indent: str, depth: int) -> None:
    pad = indent * depth
    head = f'{pad}{block.type} {block.name}'
    if block.inline_comment:
        head += f'  {block.inline_comment}'
    lines.append(head)
    for e in block.entries:
        if e.bare:
            lines.append(f'{pad}{indent}{e.key}')
            continue
        has_eq = any(t.kind == 'eq' for t in e.tokens)
        sep = ' = ' if has_eq else ' '
        body = f'{pad}{indent}{e.key}{sep}{e.value}'.rstrip()
        if e.inline_comment:
            body += f'  {e.inline_comment}'
        lines.append(body)
    for child in block.children:
        _render_block_into(child, lines, indent, depth + 1)
    lines.append(f'{pad}End')
