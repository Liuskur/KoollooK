#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Rait Liiv
"""djank-assistant: local inbox helper for the DJänk assistant plasmoid.

The plasmoid (com.koollook.djankassistant) only *displays* entries from
a local JSON inbox; this helper is the only writer. Nothing here
replaces, mirrors, or intercepts the system notification daemon
(org.freedesktop.Notifications): forwarding to it happens solely when
the caller passes --forward, and the D-Bus service this program can
serve is DJänk's own opt-in contract (org.koollook.DjankAssistant,
see PROTOCOL.md), never the freedesktop notifications name.

State (all local, no network):
  ${XDG_STATE_HOME:-~/.local/state}/koollook/djank-assistant/inbox.json
  ${XDG_STATE_HOME:-~/.local/state}/koollook/djank-assistant/dnd
      presence of the dnd file (or DJANK_ASSISTANT_DND=1, or --dnd on
      a single call) suppresses delivery, except critical urgency.

CLI:
  djank-assistant notify --title T [--body B] [--app A]
                         [--urgency low|normal|critical]
                         [--action-url URL] [--forward] [--dnd]
  djank-assistant booth-event TYPE [--json '{...}'] [--dnd]
  djank-assistant state ANIMATION|none [--ttl SECONDS]
                         transient avatar state for the plasmoid
                         (deploy/install progress; expires, never
                         stored as a message)
  djank-assistant thought [--lang en|et] [--json]
  djank-assistant list [--json]
  djank-assistant dismiss ID | dismiss --all
  djank-assistant dnd on|off|status
  djank-assistant serve        # D-Bus service (needs PyGObject/Gio)

Exit codes: 0 ok (including DND-suppressed, which prints
"suppressed-dnd"), 2 usage/validation error, 1 runtime failure.
"""
import argparse
import contextlib
import datetime
import fcntl
import json
import os
import random
import subprocess
import sys
import tempfile
import uuid
from pathlib import Path

PROTOCOL_VERSION = 1
INBOX_VERSION = 1
MAX_ENTRIES = 50
URGENCIES = ("low", "normal", "critical")
BOOTH_EVENT_TYPES = (
    "track-started", "beat", "clipping", "recording", "stream-live",
    "error",
)
# Transient event types are signalled but never stored in the inbox:
# a beat entry every half second would bury everything else.
TRANSIENT_BOOTH_EVENTS = {"beat"}

# Existing 5-second avatar animations (theme/mascot/avatar/, manifest
# shared/djank-animation/avatar-animations.json). Entries and the
# transient state carry one of these names (or "" = still pose); the
# plasmoid maps name -> transparent .webm and bounds playback.
# beat/error/idle deliberately map to "" (still): a video per beat
# would thrash, and errors get a badge, not a cute loop.
AVATAR_ANIMATIONS = (
    "waking", "working-waiting", "making-something",
    "milestone-level-up", "idle-connecting", "djank-wink",
)
BOOTH_ANIMATIONS = {
    "track-started": "milestone-level-up",
    "beat": "",
    "clipping": "working-waiting",
    "stream-live": "idle-connecting",
    "error": "",
}
# recording depends on payload state: started -> making-something,
# stopped (track finished) -> milestone-level-up.


def booth_animation(event_type, payload):
    if event_type == "recording":
        return ("milestone-level-up"
                if str(payload.get("state", "started")) == "stopped"
                else "making-something")
    return BOOTH_ANIMATIONS.get(event_type, "")

FALLBACK_THOUGHTS = [
    {"id": "djank-thought-01", "en": "Carrots first. Then the drop.",
     "et": "Esmalt porgandid. Siis drop."},
    {"id": "djank-thought-05", "en": "Hydrate. Even rabbits forget.",
     "et": "Joo vett. Isegi jänesed unustavad."},
    {"id": "djank-thought-12", "en": "Sunglasses on. Worries off.",
     "et": "Päikeseprillid ees. Mured maas."},
]


def state_dir():
    base = os.environ.get("XDG_STATE_HOME") or str(
        Path.home() / ".local" / "state")
    return Path(base) / "koollook" / "djank-assistant"


def inbox_path():
    return state_dir() / "inbox.json"


def dnd_active(extra_flag=False):
    if extra_flag:
        return True
    if os.environ.get("DJANK_ASSISTANT_DND") in ("1", "true", "yes"):
        return True
    return (state_dir() / "dnd").exists()


@contextlib.contextmanager
def inbox_lock():
    """Serialize read-modify-write cycles between CLI/D-Bus writers."""
    directory = state_dir()
    directory.mkdir(parents=True, exist_ok=True)
    lock_file = open(directory / "inbox.lock", "a+")
    try:
        fcntl.flock(lock_file, fcntl.LOCK_EX)
        yield
    finally:
        fcntl.flock(lock_file, fcntl.LOCK_UN)
        lock_file.close()


def read_inbox_data():
    """Return (entries, state); missing/corrupt inbox reads empty.
    state is the transient avatar state dict or None."""
    try:
        data = json.loads(inbox_path().read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return [], None
    if isinstance(data, dict):
        entries = data.get("entries")
        state = data.get("state")
        return (entries if isinstance(entries, list) else [],
                state if isinstance(state, dict) else None)
    return (data if isinstance(data, list) else []), None


def read_inbox():
    return read_inbox_data()[0]


def write_inbox(entries, state="keep"):
    """Atomically replace inbox.json (temp file + os.replace + fsync),
    so the plasmoid's poll can never observe a torn write."""
    directory = state_dir()
    directory.mkdir(parents=True, exist_ok=True)
    if state == "keep":
        state = read_inbox_data()[1]
    doc = {"version": INBOX_VERSION, "entries": entries}
    if state:
        doc["state"] = state
    payload = json.dumps(doc, ensure_ascii=False, indent=2) + "\n"
    fd, tmp_name = tempfile.mkstemp(
        dir=str(directory), prefix=".inbox-", suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as tmp:
            tmp.write(payload)
            tmp.flush()
            os.fsync(tmp.fileno())
        os.replace(tmp_name, inbox_path())
    except BaseException:
        with contextlib.suppress(OSError):
            os.unlink(tmp_name)
        raise
    with contextlib.suppress(OSError):
        dir_fd = os.open(str(directory), os.O_RDONLY)
        try:
            os.fsync(dir_fd)
        finally:
            os.close(dir_fd)


def prune(entries):
    """Cap the inbox, dropping oldest non-critical entries first."""
    while len(entries) > MAX_ENTRIES:
        for i, entry in enumerate(entries):
            if entry.get("urgency") != "critical":
                del entries[i]
                break
        else:
            del entries[0]
    return entries


def add_entry(entry):
    with inbox_lock():
        entries = read_inbox()
        entries.append(entry)
        write_inbox(prune(entries))
    return entry["id"]


def make_entry(kind, title, body="", app="", urgency="normal",
               action_url="", event_type="", payload=None,
               animation=""):
    entry = {
        "id": uuid.uuid4().hex,
        "kind": kind,
        "title": title,
        "body": body,
        "app": app,
        "urgency": urgency if urgency in URGENCIES else "normal",
        "actionUrl": action_url,
        "created": datetime.datetime.now(
            datetime.timezone.utc).isoformat(timespec="seconds"),
    }
    if animation in AVATAR_ANIMATIONS:
        entry["animation"] = animation
    if event_type:
        entry["eventType"] = event_type
    if payload is not None:
        entry["payload"] = payload
    return entry


def forward_to_daemon(entry):
    """Opt-in (--forward) delivery to the real notification daemon.

    Best-effort and non-fatal: the inbox entry already exists, so a
    missing gdbus/qdbus6 or a stopped daemon only warns on stderr.
    Argument lists only, never a shell.
    """
    urgency_hint = {"low": "0", "normal": "1", "critical": "2"}[
        entry["urgency"]]
    gdbus = [
        "gdbus", "call", "--session",
        "--dest", "org.freedesktop.Notifications",
        "--object-path", "/org/freedesktop/Notifications",
        "--method", "org.freedesktop.Notifications.Notify",
        entry["app"] or "DJänk Assistant", "0", "",
        entry["title"], entry["body"], "[]",
        "{'urgency': <byte %s>}" % urgency_hint, "5000",
    ]
    qdbus = [
        "qdbus6", "org.freedesktop.Notifications",
        "/org/freedesktop/Notifications",
        "org.freedesktop.Notifications.Notify",
        entry["app"] or "DJänk Assistant", "0", "",
        entry["title"], entry["body"],
    ]
    for argv in (gdbus, qdbus):
        try:
            result = subprocess.run(
                argv, capture_output=True, text=True, timeout=5)
        except (OSError, subprocess.TimeoutExpired):
            continue
        if result.returncode == 0:
            return True
    print("djank-assistant: warning: could not forward to "
          "org.freedesktop.Notifications (tried gdbus, qdbus6)",
          file=sys.stderr)
    return False


def deliver(entry, dnd_flag=False, forward=False):
    """Store an entry unless DND suppresses it. Critical bypasses DND.

    Returns the entry id, or None when suppressed.
    """
    if entry["urgency"] != "critical" and dnd_active(dnd_flag):
        return None
    add_entry(entry)
    if forward:
        forward_to_daemon(entry)
    return entry["id"]


def booth_entry(event_type, payload):
    """Map a Booth event to an inbox entry (see PROTOCOL.md schema)."""
    title = body = ""
    urgency = "normal"
    if event_type == "track-started":
        track = str(payload.get("title", "")).strip()
        artist = str(payload.get("artist", "")).strip()
        title = "Now playing: %s" % (track or "unknown track")
        body = artist
        urgency = "low"
    elif event_type == "clipping":
        title = "Clipping detected"
        peak = payload.get("peakDb")
        body = ("Peak %s dB" % peak) if peak is not None else \
            "Levels are hitting the ceiling."
    elif event_type == "recording":
        state = str(payload.get("state", "started"))
        title = "Recording %s" % state
        body = str(payload.get("file", ""))
        urgency = "low"
    elif event_type == "stream-live":
        title = "Stream is live"
        body = str(payload.get("url", ""))
        return make_entry(
            "booth", title, body, app="DJänk Booth", urgency=urgency,
            action_url=str(payload.get("url", "")),
            event_type=event_type, payload=payload,
            animation=booth_animation(event_type, payload))
    elif event_type == "error":
        title = "Booth error"
        body = str(payload.get("message", ""))
        urgency = "critical"
    elif event_type == "beat":
        title = "Beat"
        urgency = "low"
    return make_entry(
        "booth", title, body, app="DJänk Booth", urgency=urgency,
        event_type=event_type, payload=payload,
        animation=booth_animation(event_type, payload))


def load_thoughts():
    """Bundled thoughts.json from the installed plasmoid or this repo;
    a small embedded set keeps `thought` working standalone."""
    candidates = []
    env_path = os.environ.get("DJANK_THOUGHTS")
    if env_path:
        candidates.append(Path(env_path))
    data_home = Path(os.environ.get("XDG_DATA_HOME")
                     or Path.home() / ".local" / "share")
    candidates.append(
        data_home / "plasma" / "plasmoids" / "com.koollook.djankassistant"
        / "contents" / "thoughts.json")
    candidates.append(
        Path(__file__).resolve().parent.parent.parent / "plasmoids"
        / "com.koollook.djankassistant" / "contents" / "thoughts.json")
    for candidate in candidates:
        try:
            data = json.loads(candidate.read_text(encoding="utf-8"))
            thoughts = data.get("thoughts") if isinstance(data, dict) \
                else data
            if isinstance(thoughts, list) and thoughts:
                return thoughts
        except (OSError, ValueError):
            continue
    return FALLBACK_THOUGHTS


def pick_thought(lang="en"):
    thought = random.choice(load_thoughts())
    return thought.get(lang) or thought.get("en") or ""


# --- CLI commands ------------------------------------------------------

def cmd_notify(args):
    if not args.title.strip():
        print("djank-assistant: --title must not be empty",
              file=sys.stderr)
        return 2
    entry = make_entry(
        "notification", args.title, args.body, app=args.app,
        urgency=args.urgency, action_url=args.action_url,
        animation=args.animation or "working-waiting")
    entry_id = deliver(entry, dnd_flag=args.dnd, forward=args.forward)
    print(entry_id if entry_id else "suppressed-dnd")
    return 0


def cmd_booth_event(args):
    if args.type not in BOOTH_EVENT_TYPES:
        print("djank-assistant: unknown booth event type %r (one of: %s)"
              % (args.type, ", ".join(BOOTH_EVENT_TYPES)),
              file=sys.stderr)
        return 2
    try:
        payload = json.loads(args.json) if args.json else {}
    except ValueError as exc:
        print("djank-assistant: --json is not valid JSON: %s" % exc,
              file=sys.stderr)
        return 2
    if not isinstance(payload, dict):
        print("djank-assistant: --json payload must be a JSON object",
              file=sys.stderr)
        return 2
    if args.type in TRANSIENT_BOOTH_EVENTS:
        # Signalled to a running D-Bus service, never stored.
        print("transient")
        return 0
    entry = booth_entry(args.type, payload)
    entry_id = deliver(entry, dnd_flag=args.dnd, forward=args.forward)
    print(entry_id if entry_id else "suppressed-dnd")
    return 0


def set_state(animation, ttl=30):
    """Transient avatar state (deploy/install/editor progress).
    Stored beside the entries with an expiry; the plasmoid plays it
    bounded and ignores it after ttl seconds. Not a message: no
    badge, no history, DND does not suppress it (the plasmoid's own
    snooze/reduced-motion still gate playback)."""
    if animation in ("", "none", "idle"):
        state = None
    elif animation in AVATAR_ANIMATIONS:
        state = {
            "animation": animation,
            "created": datetime.datetime.now(
                datetime.timezone.utc).isoformat(timespec="seconds"),
            "ttlSec": max(1, min(600, int(ttl))),
        }
    else:
        raise ValueError("unknown animation %r (one of: %s, none)"
                         % (animation, ", ".join(AVATAR_ANIMATIONS)))
    with inbox_lock():
        entries = read_inbox()
        write_inbox(entries, state=state)
    return state


def cmd_state(args):
    try:
        state = set_state(args.animation, ttl=args.ttl)
    except ValueError as exc:
        print("djank-assistant: %s" % exc, file=sys.stderr)
        return 2
    print(state["animation"] if state else "none")
    return 0


def cmd_thought(args):
    text = pick_thought(args.lang)
    if args.json:
        print(json.dumps({"thought": text, "lang": args.lang},
                         ensure_ascii=False))
    else:
        print(text)
    return 0


def cmd_list(args):
    entries = read_inbox()
    if args.json:
        print(json.dumps(entries, ensure_ascii=False, indent=2))
    else:
        for entry in entries:
            print("%s  [%s/%s]  %s" % (
                entry.get("id", "?"), entry.get("kind", "notification"),
                entry.get("urgency", "normal"), entry.get("title", "")))
    return 0


def cmd_dismiss(args):
    if not args.all and not args.id:
        print("djank-assistant: dismiss needs an ID or --all",
              file=sys.stderr)
        return 2
    with inbox_lock():
        entries = read_inbox()
        if args.all:
            removed = len(entries)
            write_inbox([])
        else:
            kept = [e for e in entries if e.get("id") != args.id]
            removed = len(entries) - len(kept)
            if removed:
                write_inbox(kept)
    print("dismissed" if removed else "not-found")
    return 0


def cmd_dnd(args):
    flag = state_dir() / "dnd"
    if args.state == "on":
        flag.parent.mkdir(parents=True, exist_ok=True)
        flag.touch()
    elif args.state == "off":
        with contextlib.suppress(OSError):
            flag.unlink()
    print("on" if dnd_active() else "off")
    return 0


# --- D-Bus service (opt-in; see PROTOCOL.md) ---------------------------

INTERFACE_XML = """
<node>
  <interface name="org.koollook.DjankAssistant">
    <method name="Notify">
      <arg name="title" type="s" direction="in"/>
      <arg name="body" type="s" direction="in"/>
      <arg name="app" type="s" direction="in"/>
      <arg name="urgency" type="s" direction="in"/>
      <arg name="actionUrl" type="s" direction="in"/>
      <arg name="id" type="s" direction="out"/>
    </method>
    <method name="BoothEvent">
      <arg name="type" type="s" direction="in"/>
      <arg name="json" type="s" direction="in"/>
      <arg name="id" type="s" direction="out"/>
    </method>
    <method name="Thought">
      <arg name="text" type="s" direction="out"/>
    </method>
    <method name="State">
      <arg name="animation" type="s" direction="in"/>
      <arg name="ttlSec" type="i" direction="in"/>
      <arg name="animation" type="s" direction="out"/>
    </method>
    <method name="Dismiss">
      <arg name="id" type="s" direction="in"/>
      <arg name="dismissed" type="b" direction="out"/>
    </method>
    <method name="SetOutputLayout">
      <arg name="layoutJson" type="s" direction="in"/>
      <arg name="written" type="b" direction="out"/>
    </method>
    <method name="Ping">
      <arg name="version" type="s" direction="out"/>
    </method>
    <signal name="Delivered">
      <arg name="id" type="s"/>
      <arg name="kind" type="s"/>
    </signal>
  </interface>
</node>
"""


def set_output_layout(layout_json):
    """Validate + mirror output layout into kwinrc for the JS effect.

    The effect cannot enumerate outputs or call D-Bus; the companion
    KWin script sends the layout here and we write
    [Effect-koollook_djank] OutputLayoutJson (+ HelperAlive) with
    kwriteconfig6 when available, else keep a state-file copy.
    Returns True when kwinrc was written.
    """
    if len(layout_json) > 16384:
        raise ValueError("layout JSON too large")
    layout = json.loads(layout_json)
    if not isinstance(layout, list) or not layout:
        raise ValueError("layout must be a non-empty JSON list")
    for item in layout:
        if not isinstance(item, dict):
            raise ValueError("layout entries must be objects")
        for key in ("x", "y", "width", "height"):
            if not isinstance(item.get(key), (int, float)):
                raise ValueError("layout entry missing numeric %s" % key)
    state = state_dir()
    state.mkdir(parents=True, exist_ok=True)
    (state / "output-layout.json").write_text(layout_json, encoding="utf-8")
    import shutil
    import subprocess
    exe = shutil.which("kwriteconfig6") or shutil.which("kwriteconfig5")
    if not exe:
        return False
    ok = True
    for key, value in (("OutputLayoutJson", layout_json),
                       ("HelperAlive", "true")):
        result = subprocess.run(
            [exe, "--file", "kwinrc", "--group", "Effect-koollook_djank",
             "--key", key, value],
            capture_output=True, text=True, timeout=10)
        ok = ok and result.returncode == 0
    qdbus = shutil.which("qdbus6") or shutil.which("qdbus")
    if ok and qdbus:
        subprocess.run([qdbus, "org.kde.KWin", "/Effects",
                        "org.kde.kwin.Effects.reconfigureEffect",
                        "koollook_djank"],
                       capture_output=True, text=True, timeout=10)
    return ok


def cmd_set_output_layout(args):
    try:
        written = set_output_layout(args.json)
    except (ValueError, TypeError) as exc:
        print("invalid layout: %s" % exc, file=sys.stderr)
        return 2
    print("written" if written else "stored (kwriteconfig6 not found)")
    return 0


def cmd_serve(_args):
    """Serve org.koollook.DjankAssistant on the session bus.

    Requires PyGObject (gi.repository.Gio). Without it this exits
    with a clear message instead of a traceback; the CLI and inbox
    keep working, which is the whole point of the file-based design.
    """
    try:
        from gi.repository import Gio, GLib
    except ImportError:
        print("djank-assistant: serve needs PyGObject "
              "(python3-gi / python-gobject); CLI and inbox still work",
              file=sys.stderr)
        return 1

    node_info = Gio.DBusNodeInfo.new_for_xml(INTERFACE_XML)
    interface_info = node_info.interfaces[0]
    connection_holder = {}

    def emit_delivered(entry_id, kind):
        connection = connection_holder.get("connection")
        if connection is None or not entry_id:
            return
        connection.emit_signal(
            None, "/org/koollook/DjankAssistant",
            "org.koollook.DjankAssistant", "Delivered",
            GLib.Variant("(ss)", (entry_id, kind)))

    def handle_call(_conn, _sender, _path, _iface, method, params,
                    invocation):
        values = params.unpack()
        try:
            if method == "Notify":
                title, body, app, urgency, action_url = values
                entry = make_entry("notification", title, body, app=app,
                                   urgency=urgency,
                                   action_url=action_url)
                entry_id = deliver(entry) or ""
                emit_delivered(entry_id, "notification")
                invocation.return_value(GLib.Variant("(s)", (entry_id,)))
            elif method == "BoothEvent":
                event_type, payload_json = values
                if event_type not in BOOTH_EVENT_TYPES:
                    raise ValueError("unknown booth event type")
                payload = json.loads(payload_json) if payload_json else {}
                if not isinstance(payload, dict):
                    raise ValueError("payload must be a JSON object")
                if event_type in TRANSIENT_BOOTH_EVENTS:
                    emit_delivered("", "booth")
                    invocation.return_value(GLib.Variant("(s)", ("",)))
                else:
                    entry_id = deliver(
                        booth_entry(event_type, payload)) or ""
                    emit_delivered(entry_id, "booth")
                    invocation.return_value(
                        GLib.Variant("(s)", (entry_id,)))
            elif method == "State":
                animation, ttl = values
                state = set_state(str(animation), ttl=int(ttl))
                invocation.return_value(GLib.Variant(
                    "(s)", (state["animation"] if state else "",)))
            elif method == "Thought":
                invocation.return_value(
                    GLib.Variant("(s)", (pick_thought(),)))
            elif method == "Dismiss":
                (entry_id,) = values
                with inbox_lock():
                    entries = read_inbox()
                    kept = [e for e in entries
                            if e.get("id") != entry_id]
                    if len(kept) != len(entries):
                        write_inbox(kept)
                invocation.return_value(GLib.Variant(
                    "(b)", (len(kept) != len(entries),)))
            elif method == "SetOutputLayout":
                (layout_json,) = values
                written = set_output_layout(layout_json)
                invocation.return_value(GLib.Variant("(b)", (written,)))
            elif method == "Ping":
                invocation.return_value(GLib.Variant(
                    "(s)", (str(PROTOCOL_VERSION),)))
            else:
                invocation.return_dbus_error(
                    "org.freedesktop.DBus.Error.UnknownMethod", method)
        except (ValueError, TypeError) as exc:
            invocation.return_dbus_error(
                "org.koollook.DjankAssistant.Error.InvalidArgs",
                str(exc))

    def on_bus_acquired(connection, _name):
        connection_holder["connection"] = connection
        connection.register_object(
            "/org/koollook/DjankAssistant", interface_info,
            handle_call, None, None)

    def on_name_lost(_connection, _name):
        print("djank-assistant: could not own "
              "org.koollook.DjankAssistant (already running?)",
              file=sys.stderr)
        loop.quit()

    loop = GLib.MainLoop()
    Gio.bus_own_name(
        Gio.BusType.SESSION, "org.koollook.DjankAssistant",
        Gio.BusNameOwnerFlags.NONE, on_bus_acquired, None, on_name_lost)
    try:
        loop.run()
    except KeyboardInterrupt:
        pass
    return 0


def build_parser():
    parser = argparse.ArgumentParser(
        prog="djank-assistant",
        description="Local inbox helper for the DJänk assistant "
                    "plasmoid. See PROTOCOL.md.")
    sub = parser.add_subparsers(dest="command", required=True)

    p = sub.add_parser("notify", help="add a notification to the inbox")
    p.add_argument("--title", required=True)
    p.add_argument("--body", default="")
    p.add_argument("--app", default="")
    p.add_argument("--urgency", choices=URGENCIES, default="normal")
    p.add_argument("--action-url", default="")
    p.add_argument("--forward", action="store_true",
                   help="also forward to org.freedesktop.Notifications")
    p.add_argument("--dnd", action="store_true",
                   help="treat do-not-disturb as on for this call")
    p.add_argument("--animation", choices=AVATAR_ANIMATIONS, default="",
                   help="avatar animation for this entry "
                        "(default: working-waiting)")
    p.set_defaults(func=cmd_notify)

    p = sub.add_parser(
        "state", help="set transient avatar state (progress/success)")
    p.add_argument("animation",
                   help="one of: " + ", ".join(AVATAR_ANIMATIONS)
                   + ", none")
    p.add_argument("--ttl", type=int, default=30,
                   help="seconds the state stays fresh (1-600)")
    p.set_defaults(func=cmd_state)

    p = sub.add_parser("booth-event", help="record a DJ Booth event")
    p.add_argument("type", help="one of: " + ", ".join(BOOTH_EVENT_TYPES))
    p.add_argument("--json", default="",
                   help="JSON object payload (see PROTOCOL.md)")
    p.add_argument("--forward", action="store_true",
                   help="also forward to org.freedesktop.Notifications")
    p.add_argument("--dnd", action="store_true",
                   help="treat do-not-disturb as on for this call")
    p.set_defaults(func=cmd_booth_event)

    p = sub.add_parser("thought", help="print a random DJänk thought")
    p.add_argument("--lang", choices=("en", "et"), default="en")
    p.add_argument("--json", action="store_true")
    p.set_defaults(func=cmd_thought)

    p = sub.add_parser("list", help="list inbox entries")
    p.add_argument("--json", action="store_true")
    p.set_defaults(func=cmd_list)

    p = sub.add_parser("dismiss", help="dismiss one entry, or --all")
    p.add_argument("id", nargs="?", default="")
    p.add_argument("--all", action="store_true")
    p.set_defaults(func=cmd_dismiss)

    p = sub.add_parser("dnd", help="do-not-disturb flag file")
    p.add_argument("state", choices=("on", "off", "status"))
    p.set_defaults(func=cmd_dnd)

    p = sub.add_parser("set-output-layout",
                       help="mirror KWin output layout JSON into kwinrc")
    p.add_argument("--json", required=True)
    p.set_defaults(func=cmd_set_output_layout)

    p = sub.add_parser("serve",
                       help="serve org.koollook.DjankAssistant (D-Bus)")
    p.set_defaults(func=cmd_serve)
    return parser


def main(argv=None):
    args = build_parser().parse_args(argv)
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
