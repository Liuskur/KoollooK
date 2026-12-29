#!/usr/bin/env python3
"""Build/check plasmoid translations.

Plasma 6 loads a plasmoid's translations from
  contents/locale/<lang>/LC_MESSAGES/plasma_applet_<plasmoid-id>.mo
(domain plasma_applet_<id>). The .po files next to the .mo files are the
editable source. This script:

  --check   verify every i18n() source string (plasmoid + vendored shared
            strings) has an entry in each plasmoid's et .po, and that the
            .mo matches the .po
  (default) compile every .po to .mo, using msgfmt when available and a
            built-in MO writer otherwise. Read-only w.r.t. tracked .po:
            the refreshed header (Project-Id-Version from metadata) is
            applied in memory / on a temp copy, so install/package never
            dirties the git tree and blocks the next update.sh.
  --maintainer
            explicit maintainer sync: also write refreshed headers back
            into the tracked .po files (run after a version bump, commit
            the result). --check is read-only like the default.

Shared strings (shared/appearance, shared/location, shared/timekeeping)
are vendored into plasmoids by scripts/sync-shared.sh, so their strings
belong to each receiving plasmoid's domain. com.koollook.stt receives no
shared code.
"""
import ast
import datetime
import glob
import json
import os
import re
import struct
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LANG = "et"
SHARED_RECEIVERS = {
    "com.koollook.planisphere", "com.koollook.calendar",
    "com.koollook.weather", "com.koollook.sttclip",
    "com.koollook.audioviz", "com.koollook.muhurta", "com.koollook.hora",
}
# Shared subtrees each plasmoid actually receives (sync-shared.sh).
# Digital clock gets plasma/clock/mask, not glass/location/appearance.
SHARED_DIRS = {pid: ("glass", "location", "appearance", "timekeeping")
               for pid in SHARED_RECEIVERS}
SHARED_DIRS["com.koollook.digitalclock"] = ("plasma", "clock", "mask")
# The plasmoids that are part of the repo/package set — explicit list,
# mirroring package_one in scripts/package.sh (contract-tested equal).
# Never glob plasmoids/com.koollook.*: a leftover directory from a
# removed plasmoid (com.koollook.djankassistant, removed 2026-12-27,
# untracked files surviving git pull on Queen) has no .po and used to
# fail this script, silently aborting package.sh before dist/ was
# rebuilt — stale packages then looked like "changes not applying".
PLASMOID_IDS = (
    "com.koollook.planisphere",
    "com.koollook.calendar",
    "com.koollook.weather",
    "com.koollook.sttclip",
    "com.koollook.stt",
    "com.koollook.audioviz",
    "com.koollook.muhurta",
    "com.koollook.hora",
    "com.koollook.digitalclock",
)
I18N_RE = re.compile(r"""i18n(?:c|p|cp)?\(\s*(?:"((?:[^"\\]|\\.)*)"|'((?:[^'\\]|\\.)*)')""")


def extract(paths):
    out = set()
    for p in paths:
        src = open(p, encoding="utf-8", errors="replace").read()
        for m in I18N_RE.finditer(src):
            raw = m.group(1) if m.group(1) is not None else m.group(2)
            try:
                out.add(ast.literal_eval('"' + raw.replace('"', '\\"') + '"')
                        if m.group(2) is not None else
                        ast.literal_eval('"' + raw + '"'))
            except Exception:
                out.add(raw)
    return out


def plasmoid_ids():
    # Explicit repo/package set only (PLASMOID_IDS). Stray leftover
    # directories are warned about loudly but never processed, so a
    # removed plasmoid's remains cannot abort packaging; a listed
    # plasmoid missing its .po still fails in main().
    stray = sorted(os.path.basename(d) for d in
                   glob.glob(os.path.join(ROOT, "plasmoids",
                                          "com.koollook.*"))
                   if os.path.isdir(d)
                   and os.path.basename(d) not in PLASMOID_IDS)
    for pid in stray:
        print("WARNING: ignoring stray plasmoid directory "
              "plasmoids/%s (not in PLASMOID_IDS; leftover from a "
              "removed plasmoid? delete it)" % pid, file=sys.stderr)
    return list(PLASMOID_IDS)


def expected_strings(pid):
    base = os.path.join(ROOT, "plasmoids", pid)
    paths = (glob.glob(base + "/contents/**/*.qml", recursive=True) +
             glob.glob(base + "/contents/**/*.js", recursive=True))
    # vendored copies (gitignored) would double-count; skip them
    paths = [p for p in paths if "/contents/ui/org/" not in p
             and not p.endswith("contents/ui/config/ConfigAppearance.qml")]
    strings = extract(paths)
    for sub in SHARED_DIRS.get(pid, ()):
        shared = (glob.glob(os.path.join(ROOT, "shared", sub, "**", "*.qml"),
                            recursive=True) +
                  glob.glob(os.path.join(ROOT, "shared", sub, "**", "*.js"),
                            recursive=True))
        strings |= extract(shared)
    return strings


def parse_po(path):
    return parse_po_text(open(path, encoding="utf-8").read())


def parse_po_text(text):
    """Minimal .po parser: returns {msgid: msgstr} (no plurals/contexts)."""
    entries, msgid, msgstr, state = {}, None, None, None

    def flush():
        if msgid is not None:
            entries[msgid] = msgstr or ""

    for line in text.splitlines():
        line = line.strip()
        if line.startswith("msgid "):
            flush()
            msgid, msgstr, state = ast.literal_eval(line[6:]), None, "id"
        elif line.startswith("msgstr "):
            msgstr, state = ast.literal_eval(line[7:]), "str"
        elif line.startswith('"') and state:
            if state == "id":
                msgid += ast.literal_eval(line)
            else:
                msgstr = (msgstr or "") + ast.literal_eval(line)
        elif not line:
            state = None
    flush()
    return entries


def write_mo(entries, path):
    """Write a GNU gettext .mo file (little-endian, no hash table)."""
    items = sorted(entries.items())
    header = ("Content-Type: text/plain; charset=UTF-8\n"
              "Plural-Forms: nplurals=2; plural=(n != 1);\n"
              "Language: %s\n" % LANG)
    if "" not in entries:
        items = [("", header)] + items
    ids = b""
    strs = b""
    offsets = []
    base = 28 + 16 * len(items)
    for msgid, msgstr in items:
        b_id = msgid.encode("utf-8")
        b_str = msgstr.encode("utf-8")
        offsets.append((len(b_id), base + len(ids),
                        len(b_str), base + sum(len(i.encode()) + 1
                                               for i, _ in items)
                        + len(strs)))
        ids += b_id + b"\0"
        strs += b_str + b"\0"
    out = struct.pack("<7I", 0x950412DE, 0, len(items), 28,
                      28 + 8 * len(items), 0, 0)
    for len_id, off_id, _, _ in offsets:
        out += struct.pack("<2I", len_id, off_id)
    for _, _, len_str, off_str in offsets:
        out += struct.pack("<2I", len_str, off_str)
    out += ids + strs
    with open(path, "wb") as f:
        f.write(out)


def read_mo(path):
    data = open(path, "rb").read()
    magic, _rev, n, off_id, off_str, _h, _ho = struct.unpack("<7I", data[:28])
    assert magic == 0x950412DE, "bad MO magic"
    entries = {}
    for i in range(n):
        len_id, o_id = struct.unpack("<2I", data[off_id + 8 * i:off_id + 8 * i + 8])
        len_str, o_str = struct.unpack("<2I", data[off_str + 8 * i:off_str + 8 * i + 8])
        entries[data[o_id:o_id + len_id].decode("utf-8")] = \
            data[o_str:o_str + len_str].decode("utf-8")
    return entries


def po_header_fields(pid):
    """Complete gettext header (msgfmt warns on any missing field)."""
    version = ""
    meta = os.path.join(ROOT, "plasmoids", pid, "metadata.json")
    try:
        version = json.load(open(meta, encoding="utf-8"))["KPlugin"]["Version"]
    except Exception:
        pass
    today = datetime.date.today().isoformat()
    return [
        ("Project-Id-Version", ("%s %s" % (pid, version)).strip()),
        ("Report-Msgid-Bugs-To", ""),
        ("POT-Creation-Date", today),
        ("PO-Revision-Date", today),
        ("Last-Translator", "Rait Liiv"),
        ("Language-Team", "Estonian"),
        ("Language", LANG),
        ("MIME-Version", "1.0"),
        ("Content-Type", "text/plain; charset=UTF-8"),
        ("Content-Transfer-Encoding", "8bit"),
        ("Plural-Forms", "nplurals=2; plural=(n != 1);"),
    ]


def refreshed_po_text(pid, text):
    """PO text with a complete header: missing fields inserted
    (existing values preserved), Project-Id-Version refreshed from
    metadata. Pure function; caller decides whether to write it."""
    fields = po_header_fields(pid)
    m = re.search(r'msgid ""\nmsgstr ""\n((?:"[^"]*"\n)+)', text)
    if not m:
        return text
    present = dict(re.findall(r'"([^:"]+): ([^\\]*)\\n"', m.group(1)))
    merged = [(name, value if name == "Project-Id-Version"
               else present.get(name, value)) for name, value in fields]
    for name, value in present.items():
        if name not in dict(fields):
            merged.append((name, value))
    block = 'msgid ""\nmsgstr ""\n' + "".join(
        '"%s: %s\\n"\n' % (name, value) for name, value in merged)
    return text[:m.start()] + block + text[m.end():]


def new_po_text(pid):
    fields = po_header_fields(pid)
    return ("# Estonian translation for %s\n"
            "# SPDX-License-Identifier: MIT\n"
            'msgid ""\nmsgstr ""\n' % pid
            + "".join('"%s: %s\\n"\n' % (name, value)
                      for name, value in fields))


def ensure_po_header(pid, po, write=False):
    """Return .po text with a complete, current header.

    Default (install/package/check) is read-only: the tracked .po is
    never mutated, so a version bump cannot dirty the tree and block
    update.sh. Only explicit maintainer mode (write=True) creates or
    rewrites the tracked file. Returns None if the .po is missing and
    write is False."""
    if not os.path.exists(po):
        if not write:
            return None
        text = new_po_text(pid)
        os.makedirs(os.path.dirname(po), exist_ok=True)
        with open(po, "w", encoding="utf-8") as f:
            f.write(text)
        return text
    text = open(po, encoding="utf-8").read()
    refreshed = refreshed_po_text(pid, text)
    if write and refreshed != text:
        with open(po, "w", encoding="utf-8") as f:
            f.write(refreshed)
    return refreshed


def po_path(pid):
    return os.path.join(ROOT, "plasmoids", pid, "contents", "locale",
                        LANG, "LC_MESSAGES", "plasma_applet_%s.po" % pid)


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    check = "--check" in argv
    maintainer = "--maintainer" in argv or "--sync-headers" in argv
    failures = 0
    for pid in plasmoid_ids():
        po = po_path(pid)
        mo = po[:-3] + ".mo"
        po_text = ensure_po_header(pid, po, write=maintainer)
        if po_text is None:
            failures += 1
            print("%s: MISSING .po (run with --maintainer to create)" % pid)
            continue
        entries = parse_po_text(po_text)
        expected = expected_strings(pid)
        missing = sorted(s for s in expected if not entries.get(s))
        extra = sorted(s for s in entries if s and s not in expected)
        if missing:
            failures += 1
            print("%s: %d untranslated/missing:" % (pid, len(missing)))
            for s in missing:
                print("   %r" % s)
        if extra:
            print("%s: %d extra entries (kept, e.g. dynamic JS strings): %s"
                  % (pid, len(extra), ", ".join(repr(s) for s in extra[:5])))
        if check:
            if not os.path.exists(mo):
                print("%s: MISSING .mo" % pid)
                failures += 1
            else:
                mo_entries = read_mo(mo)
                stale = [s for s, t in entries.items()
                         if s and mo_entries.get(s) != t]
                if stale:
                    failures += 1
                    print("%s: .mo stale for %d entries; rebuild" % (pid, len(stale)))
                else:
                    print("%s: OK %d/%d strings" % (pid, len(expected & set(entries)),
                                                    len(expected)))
        else:
            if subprocess.run(["which", "msgfmt"], capture_output=True).returncode == 0:
                # msgfmt needs a file: compile a temp copy carrying the
                # refreshed header, never the tracked .po in place.
                with tempfile.NamedTemporaryFile(
                        "w", suffix=".po", encoding="utf-8",
                        delete=False) as tmp:
                    tmp.write(po_text)
                    tmp_po = tmp.name
                try:
                    subprocess.run(["msgfmt", "--check", "-o", mo, tmp_po],
                                   check=True)
                finally:
                    os.unlink(tmp_po)
            else:
                write_mo(entries, mo)
            print("%s: wrote %s (%d entries)" % (pid, os.path.relpath(mo, ROOT),
                                                 len(entries)))
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
