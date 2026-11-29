"""sageini — byte-safe tooling for Sage engine text files (BFME2 / RotWK).

Public API:
    parse(text) -> Document          lossless block structure
    dump(doc) -> str                 exact original text
    render_block(block) -> str       plain text of one subtree
    lint_map_ini(doc, known) -> list[Diagnostic]
    parse_str(text) -> StrFile       map.str
    merge(...)                       three-way merge, see merge.py
"""

from .tokenizer import (  # noqa: F401
    Block, Document, Entry, Token, render, render_block, split_value, tokenize,
)
from .parser import dump, entry_parts, parse, parse_file, quote, unquote  # noqa: F401
from .strfile import (  # noqa: F401
    StrEntry, StrFile, apply_str_manifest, parse_str, parse_str_file,
)
from .diagnostics import Diagnostic, lint_map_ini, lint_str  # noqa: F401
from .manifest import (  # noqa: F401
    Change, apply_manifest, import_map, validate_manifest,
)

__version__ = '0.3.0'
