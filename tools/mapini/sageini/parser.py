"""Block-structure parser for Sage .ini (BFME2 / RotWK).

The parser is built on top of the lossless tokenizer: it never rewrites text,
it only annotates it. Anything the parser does not understand stays in
`Document.stray` and is rendered back untouched.
"""

from __future__ import annotations

from .tokenizer import Block, Document, Entry, render, tokenize

# One-line directives that carry a value without '=' (map.ini overrides).
DIRECTIVES = {
    'removemodule', 'addmodule', 'replacemodule',
    'addupgrade', 'removeupgrade', 'addscience', 'removescience',
    'addaction', 'removeaction', 'addbehavior', 'removebehavior',
    'replacebehavior', 'removeallupgrades', 'removeweapon',
}


def parse(text: str) -> Document:
    tokens = tokenize(text)
    doc_blocks: list[Block] = []
    stray = []
    stack: list[Block] = []
    pending = []
    i = 0
    n = len(tokens)

    def current() -> Block | None:
        return stack[-1] if stack else None

    def append_token(tok) -> None:
        target = current()
        if target is None:
            stray.append(tok)
        elif target.entries:
            target.entries[-1].tokens.append(tok)
        else:
            stray.append(tok)

    while i < n:
        tok = tokens[i]

        if tok.kind == 'newline':
            i += 1
            continue

        if tok.kind in ('comment', 'semi_comment'):
            target = current()
            if target is None:
                stray.append(tok)
            elif target.entries and target.entries[-1].tokens and \
                    target.entries[-1].tokens[-1].line == tok.line:
                target.entries[-1].tokens.append(tok)
                target.entries[-1].inline_comment = tok.text
            else:
                target.entries.append(Entry(key=tok.text, key_token=tok,
                                            tokens=[tok], bare=True))
            i += 1
            continue

        if tok.kind == 'ws':
            i += 1
            continue

        # ---------------------------------------------------------- End -----
        if tok.kind == 'word' and tok.text.lower() == 'end':
            if stack:
                block = stack.pop()
                block.closed = True
                block.end_tokens = [tok]
                j = i + 1
                while j < n and tokens[j].kind == 'ws':
                    block.end_tokens.append(tokens[j])
                    j += 1
                if j < n and tokens[j].kind in ('comment', 'semi_comment'):
                    block.end_tokens.append(tokens[j])
                    j += 1
                i = j
            else:
                stray.append(tok)
                i += 1
            continue

        if tok.kind not in ('word', 'string'):
            append_token(tok)
            i += 1
            continue

        # ------------------------------------- `Type Name` or `Key = Value` ---
        j = i + 1
        while j < n and tokens[j].kind == 'ws':
            j += 1
        # nested modules are written `Behavior = Body ModuleTag_X`, so a block
        # header may carry one optional '=' between type and name
        has_eq = False
        if j < n and tokens[j].kind == 'eq':
            has_eq = True
            j += 1
            while j < n and tokens[j].kind == 'ws':
                j += 1
        second = tokens[j] if j < n and tokens[j].kind in ('word', 'string') else None

        is_header = False
        tag = ''
        if second is not None and tok.text.lower() not in DIRECTIVES:
            line_end = n
            for k2 in range(j, n):
                if tokens[k2].kind == 'newline':
                    line_end = k2
                    break
            words = [t for t in tokens[i:line_end] if t.kind in ('word', 'string')]
            if not has_eq:
                is_header = len(words) == 2
            else:
                is_header = (len(words) == 3
                             and words[2].text.lower().startswith('moduletag'))
                if is_header:
                    tag = words[2].text
            if is_header:
                header = tokens[i:line_end]
                comment = next((t.text for t in header
                                if t.kind in ('comment', 'semi_comment')), '')
                blk = Block(type=tok.text, name=second.text, header_tokens=header,
                            module_tag=tag, inline_comment=comment)
                parent = current()
                if parent is not None:
                    blk.parent = parent
                    parent.children.append(blk)
                else:
                    doc_blocks.append(blk)
                stack.append(blk)
                k = line_end
                if k < n and tokens[k].kind == 'newline':
                    k += 1
                i = k
                continue

        # entry (Key = Value, Key Value, or bare directive)
        if current() is None:
            stray.append(tok)
            i += 1
            continue

        entry = Entry(key=tok.text, key_token=tok, tokens=[tok])
        j = i + 1
        saw_eq = False
        parts: list[str] = []
        while j < n and tokens[j].kind != 'newline':
            t2 = tokens[j]
            if t2.kind == 'ws':
                entry.tokens.append(t2)
                j += 1
                continue
            if t2.kind == 'eq' and not saw_eq:
                saw_eq = True
                entry.tokens.append(t2)
                j += 1
                continue
            if t2.kind in ('comment', 'semi_comment'):
                entry.tokens.append(t2)
                entry.inline_comment = t2.text
                j += 1
                while j < n and tokens[j].kind == 'ws':
                    entry.tokens.append(tokens[j])
                    j += 1
                break
            parts.append(t2.text)
            entry.tokens.append(t2)
            j += 1
        entry.value = ' '.join(parts)
        current().entries.append(entry)
        i = j

    for blk in stack:
        blk.closed = False

    return Document(tokens=tokens, blocks=doc_blocks, stray=stray)


def parse_file(path: str, encoding: str = 'cp1252') -> tuple[Document, str]:
    with open(path, 'rb') as fh:
        text = fh.read().decode(encoding, errors='replace')
    return parse(text), text


def dump(doc: Document) -> str:
    """Re-emit the original bytes (lossless check / safe write-back)."""
    return render(doc.tokens)


def entry_parts(entry: Entry) -> list[str]:
    from .tokenizer import split_value
    return split_value(entry.value)


def unquote(value: str) -> str:
    v = value.strip()
    if len(v) >= 2 and v[0] == '"' and v[-1] == '"':
        return v[1:-1]
    return v


def quote(value: str) -> str:
    return value if (value.startswith('"') and value.endswith('"')) else f'"{value}"'
