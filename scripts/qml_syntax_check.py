#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""QML syntax checker (stdlib only, no Qt required).

Catches the classes of error that broke the widget on Queen:
unbalanced braces/brackets/parens, missing commas between object
elements of a list (children: [ A {} B {} ]), and duplicate property
assignments in one object. String/comment/template aware.

This is not a full QML parser; when qmllint is available the test
suite runs it as well. Usage: qml_syntax_check.py file.qml [...]
Exit 0 = clean, 1 = errors (printed file:line: message).
"""
import re
import sys
from pathlib import Path

TOKEN_RE = re.compile(r"""
    (?P<ws>\s+)
  | (?P<comment>//[^\n]*|/\*.*?\*/)
  | (?P<string>"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|`(?:\\.|[^`\\])*`)
  | (?P<number>\b\d+(?:\.\d+)?\b)
  | (?P<ident>[A-Za-z_$][\w$]*)
  | (?P<punct>.)
""", re.VERBOSE | re.DOTALL)

OPEN = {"{": "}", "[": "]", "(": ")"}
CLOSE = {v: k for k, v in OPEN.items()}


def tokenize(text):
    tokens = []  # (kind, value, line)
    line = 1
    pos = 0
    for m in TOKEN_RE.finditer(text):
        kind = m.lastgroup
        value = m.group()
        if kind not in ("ws", "comment"):
            tokens.append((kind, value, line))
        line += value.count("\n")
        pos = m.end()
    if pos != len(text):
        tokens.append(("punct", text[pos:], line))
    return tokens


def check(text, name="<qml>"):
    errors = []
    tokens = tokenize(text)
    # stack frames: [open_char, line, set_of_property_names]
    stack = []
    for i, (kind, value, line) in enumerate(tokens):
        if kind == "punct" and value in OPEN:
            stack.append([value, line, set()])
            continue
        if kind == "punct" and value in CLOSE:
            if not stack or stack[-1][0] != CLOSE[value]:
                errors.append("%s:%d: unmatched '%s'" % (name, line, value))
                continue
            stack.pop()
            # Object element of a list followed by another element
            # without a comma:  children: [ A {} B {} ]
            if value == "}" and stack and stack[-1][0] == "[":
                nxt = tokens[i + 1] if i + 1 < len(tokens) else None
                after = tokens[i + 2] if i + 2 < len(tokens) else None
                if nxt and nxt[0] == "ident" and after and \
                        after[1] in ("{", "."):
                    errors.append(
                        "%s:%d: missing comma between list elements "
                        "(before '%s')" % (name, nxt[2], nxt[1]))
            continue
        # Duplicate property assignment at direct object level: name:
        if kind == "ident" and stack and stack[-1][0] == "{":
            nxt = tokens[i + 1] if i + 1 < len(tokens) else None
            prev = tokens[i - 1] if i > 0 else None
            if nxt and nxt[1] == ":" and \
                    (prev is None or prev[1] not in (".", "?", "case")):
                props = stack[-1][2]
                if value in props:
                    errors.append("%s:%d: duplicate property '%s'"
                                  % (name, line, value))
                props.add(value)
    if "import QtQuick.Controls as" in text:
        for m in re.finditer(r"(?m)(?:^|[\s{;])ToolTip\.", text):
            errors.append("%s:%d: bare 'ToolTip.' attached object; "
                          "use QQC2.ToolTip. with namespaced import"
                          % (name, text[:m.start()].count("\n") + 1))
    for open_char, line, _ in stack:
        errors.append("%s:%d: unclosed '%s'" % (name, line, open_char))
    return errors


def main(argv):
    if not argv:
        print("usage: qml_syntax_check.py file.qml [...]", file=sys.stderr)
        return 2
    all_errors = []
    for arg in argv:
        path = Path(arg)
        all_errors += check(path.read_text(encoding="utf-8"), str(path))
    for error in all_errors:
        print(error)
    if all_errors:
        print("%d syntax error(s)" % len(all_errors), file=sys.stderr)
        return 1
    print("QML syntax OK (%d file(s))" % len(argv))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
