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
import os
import re
import sys
from pathlib import Path

OPEN = {"{": "}", "[": "]", "(": ")"}
CLOSE = {v: k for k, v in OPEN.items()}
REGEX_ALLOWED_PREV_PUNCT = set("(=,:[!?;{[(+-*%<>|&^~")
REGEX_ALLOWED_PREV_IDENT = {"return", "case", "typeof", "in", "of",
                            "new", "delete", "void", "do", "else"}
IDENT_START = re.compile(r"[A-Za-z_$]")
IDENT_CHAR = re.compile(r"[\w$]")


def _regex_allowed(prev):
    if prev is None:
        return True
    kind, value, _line = prev
    if kind == "punct":
        return value in REGEX_ALLOWED_PREV_PUNCT
    if kind == "ident":
        return value in REGEX_ALLOWED_PREV_IDENT
    return False


def tokenize(text):
    """Manual scanner: strings, comments, template literals and regex
    literals (heuristic by previous token, so division still works and
    // or quotes inside a regex are not comment/string starts)."""
    tokens = []  # (kind, value, line)
    i, line, n = 0, 1, len(text)
    prev = None
    while i < n:
        c = text[i]
        if c in " \t\r":
            i += 1
            continue
        if c == "\n":
            line += 1
            i += 1
            continue
        start_line = line
        # Comments (// is never a regex start)
        if text.startswith("//", i):
            j = text.find("\n", i)
            i = n if j < 0 else j
            continue
        if text.startswith("/*", i):
            j = text.find("*/", i + 2)
            j = n if j < 0 else j + 2
            line += text[i:j].count("\n")
            i = j
            continue
        # Regex literal
        if c == "/" and _regex_allowed(prev):
            j = i + 1
            in_class = False
            ok = False
            while j < n:
                ch = text[j]
                if ch == "\\":
                    j += 2
                    continue
                if ch == "\n":
                    break
                if ch == "[":
                    in_class = True
                elif ch == "]":
                    in_class = False
                elif ch == "/" and not in_class:
                    ok = True
                    j += 1
                    break
                j += 1
            if ok:
                while j < n and IDENT_CHAR.match(text[j]):
                    j += 1  # flags
                prev = ("regex", text[i:j], start_line)
                tokens.append(prev)
                i = j
                continue
            # not a regex: fall through as punct division
        # Strings / template literals
        if c in "\"'`":
            j = i + 1
            while j < n:
                if text[j] == "\\":
                    j += 2
                    continue
                if text[j] == c:
                    j += 1
                    break
                if text[j] == "\n" and c != "`":
                    break
                j += 1
            line += text[i:j].count("\n")
            prev = ("string", text[i:j], start_line)
            tokens.append(prev)
            i = j
            continue
        if c.isdigit():
            j = i
            while j < n and (text[j].isdigit() or text[j] == "."):
                j += 1
            prev = ("number", text[i:j], start_line)
            tokens.append(prev)
            i = j
            continue
        if IDENT_START.match(c):
            j = i
            while j < n and IDENT_CHAR.match(text[j]):
                j += 1
            prev = ("ident", text[i:j], start_line)
            tokens.append(prev)
            i = j
            continue
        prev = ("punct", c, start_line)
        tokens.append(prev)
        i += 1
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
            if nxt and nxt[1] == ":" and (prev is None or prev[1] in
                    ("{", "}", ";", ",", ")", "]")
                    or (prev is not None and prev[0] in ("number", "string"))):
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
        if os.environ.get("GITHUB_ACTIONS"):
            print("::error::%s" % error)
    if all_errors:
        print("%d syntax error(s)" % len(all_errors), file=sys.stderr)
        return 1
    print("QML syntax OK (%d file(s))" % len(argv))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
