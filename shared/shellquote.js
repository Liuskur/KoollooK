// SPDX-License-Identifier: MIT
// Copyright (c) 2026 Rait Liiv
// Canonical shell-quoting helper for KoollooK plasmoids.
//
// Why this is not imported by main.qml: store-update-while-running
// rules forbid main/full representations importing files that did
// not exist in earlier releases. Each plasmoid that builds an
// executable DataSource command therefore carries an identical
// inline copy of shellQuote() in its existing main.qml, and
// tests/test_shell_quoting.py asserts every inline copy is
// byte-identical to the function below and unit-tests it in node.
// Config pages (exempt from that rule) may import this file.
//
// POSIX single-quote quoting: wrap in single quotes and turn each
// embedded single quote into '\'' (close, escaped quote, reopen).
// Every other metacharacter ($ ` " \ ; & | < > ( ) newline, glob,
// tilde) is literal inside single quotes.
function shellQuote(t) {
    return "'" + String(t).replace(/'/g, "'\\''") + "'"
}
