# DJänk assistant protocol

Protocol version **1**. License: MIT, copyright Rait Liiv.

The DJänk assistant is deliberately boring plumbing: a local JSON
inbox file that one helper program writes and the
`com.koollook.djankassistant` plasmoid displays. An optional D-Bus
service and CLI feed the same inbox. Everything is local; nothing in
this protocol uses the network.

## Non-goals (read first)

- This is **not** a notification daemon. Nothing here claims, replaces,
  mirrors, or intercepts `org.freedesktop.Notifications`. The system
  daemon keeps doing its job untouched.
- Delivery into DJänk is **opt-in**: the plasmoid's
  `notificationDelivery` setting defaults to `false`, and the helper /
  D-Bus service are installed and enabled separately, never by the
  plasmoid package.
- Consumers **never steal focus**: new entries change the mascot pose
  and badge only. Popups open on user action only.
- Inbox content is **data, not instructions**: titles/bodies render as
  plain text, and `actionUrl` is opened only on an explicit click and
  only for `http://`, `https://`, or `mailto:` links.

## Pieces

| Piece | Role |
|---|---|
| `djank-assistant.py` | CLI + optional D-Bus service; the only inbox writer |
| inbox file | `${XDG_STATE_HOME:-~/.local/state}/koollook/djank-assistant/inbox.json` |
| `dnd` flag file | same directory; presence suppresses delivery (see DND) |
| plasmoid | polls the inbox (5 s), displays, dismisses via the helper |
| Booth (later) | produces Booth events via CLI or D-Bus; not modified here |

The plasmoid polls with a fixed `cat` command through the Plasma 6
executable DataSource (`org.kde.plasma.plasma5support`). A missing
inbox file is the normal no-helper state and reads as an empty inbox.

## Inbox file format

```json
{
  "version": 1,
  "entries": [
    {
      "id": "9f2c…(uuid4 hex)",
      "kind": "notification",
      "title": "Build finished",
      "body": "djank-booth compiled clean",
      "app": "Castle",
      "urgency": "normal",
      "actionUrl": "https://example.invalid/build/1",
      "created": "2026-12-24T02:15:00+00:00"
    }
  ]
}
```

- `kind`: `"notification"` or `"booth"`. Booth entries additionally
  carry `eventType` and the original `payload` object.
- `urgency`: `"low"`, `"normal"`, or `"critical"`.
- `created`: ISO 8601 UTC. The plasmoid shows newest first.
- Writes are atomic (temp file in the same directory, fsync,
  `os.replace`) and serialized with an `flock` on `inbox.lock`, so a
  poll never observes a torn file and concurrent writers cannot lose
  each other's entries.
- The inbox is capped at 50 entries; pruning drops the oldest
  non-critical entries first.
- Readers must tolerate a bare JSON array instead of the object form,
  unknown fields, and missing optional fields (the plasmoid does).

## D-Bus contract

Bus name `org.koollook.DjankAssistant`, object path
`/org/koollook/DjankAssistant`, interface
`org.koollook.DjankAssistant` (introspection XML:
`org.koollook.DjankAssistant.xml` next to this file).

| Member | Signature | Meaning |
|---|---|---|
| `Notify` | `(s title, s body, s app, s urgency, s actionUrl) -> s id` | store a notification; `""` when DND suppressed it |
| `BoothEvent` | `(s type, s json) -> s id` | record a Booth event; `""` for transient (`beat`) or DND-suppressed |
| `Thought` | `() -> s` | a random rotating thought |
| `State` | `(s animation, i ttlSec) -> s` | transient avatar state (below); `""` when cleared |
| `Dismiss` | `(s id) -> b` | remove one entry; true if it existed |
| `Ping` | `() -> s` | protocol version as a string (`"1"`) |
| `Delivered` signal | `(s id, s kind)` | after storing (`id != ""`), and for transient Booth events (`id == ""`, `kind == "booth"`) |

Invalid event types and non-object JSON payloads return
`org.koollook.DjankAssistant.Error.InvalidArgs`.

The service runs only when the user opts in: D-Bus activation
(`org.koollook.DjankAssistant.service` template), the systemd user
unit template (`djank-assistant.service`), or the autostart template
(`djank-assistant-autostart.desktop`). A deploy step installs these;
the plasmoid package installs none of them. `serve` needs PyGObject
(`gi.repository.Gio`); without it, it exits with a clear message and
the CLI/inbox keep working.

Examples:

```bash
gdbus call --session --dest org.koollook.DjankAssistant \
  --object-path /org/koollook/DjankAssistant \
  --method org.koollook.DjankAssistant.Notify \
  "Build finished" "djank-booth compiled clean" "Castle" "normal" ""

gdbus call --session --dest org.koollook.DjankAssistant \
  --object-path /org/koollook/DjankAssistant \
  --method org.koollook.DjankAssistant.BoothEvent \
  "track-started" '{"title":"Porgand","artist":"DJänk","bpm":128}'

qdbus6 org.koollook.DjankAssistant /org/koollook/DjankAssistant \
  org.koollook.DjankAssistant.Thought

gdbus monitor --session --dest org.koollook.DjankAssistant
```

## CLI

```bash
djank-assistant notify --title "Build finished" --body "clean" \
    --app Castle --urgency normal --action-url https://example.invalid/
djank-assistant booth-event track-started \
    --json '{"title":"Porgand","artist":"DJänk","bpm":128}'
djank-assistant thought --lang et
djank-assistant state making-something --ttl 60   # or: state none
djank-assistant list --json
djank-assistant dismiss <id>        # or: dismiss --all
djank-assistant dnd on|off|status
djank-assistant serve               # D-Bus service (opt-in)
```

`notify`/`booth-event` print the entry id, `suppressed-dnd` when DND
held it back, or `transient` for `beat`. `--forward` additionally
forwards that one entry to the real `org.freedesktop.Notifications`
via `gdbus` (falling back to `qdbus6`); forwarding is best-effort,
never fatal, and never happens without the flag.

## Booth events

Booth integration is future work on the Booth side; this protocol is
the contract it will consume/produce against. Booth is not modified
by this package.

| `type` | Stored? | Urgency | Payload fields (all optional unless noted) |
|---|---|---|---|
| `track-started` | yes | low | `title`, `artist`, `album`, `bpm` (number), `key`, `deck` |
| `beat` | **no, transient** | low | `bpm` (number), `beat` (int, position in bar), `deck` |
| `clipping` | yes | normal | `peakDb` (number), `deck`, `channel` |
| `recording` | yes | low | `state` (`"started"`/`"stopped"`), `file`, `durationSec` (number) |
| `stream-live` | yes | normal | `url` (becomes `actionUrl`), `title`, `listeners` (int) |
| `error` | yes | critical | `message`, `code`, `deck` |

Payload rules:

- The payload is one JSON **object**; unknown fields are preserved in
  the inbox entry's `payload` and ignored by the plasmoid.
- Numbers stay numbers (no `"128"` strings for `bpm`).
- `beat` is signal-only: it emits `Delivered("", "booth")` from a
  running service and is never written to the inbox, so a 128 BPM set
  cannot bury real messages. Producers should still throttle `beat`
  to at most one call per beat.
- `error` is critical urgency and therefore bypasses DND. Producers
  must reserve it for things the DJ must see now.
- Display text is derived by the helper (e.g. `track-started` →
  title `Now playing: <title>`, body `<artist>`), so Booth never
  formats UI strings.

## Avatar animations + transient state

Entries carry an optional `animation` field naming one of the
existing 5-second avatar animations (`waking`, `working-waiting`,
`making-something`, `milestone-level-up`, `idle-connecting`,
`djank-wink`; manifest `shared/djank-animation/avatar-animations.json`).
The helper derives it: Booth `track-started` →
`milestone-level-up`, `clipping` → `working-waiting`, `recording`
started → `making-something`, recording stopped →
`milestone-level-up`, `stream-live` → `idle-connecting`, `beat` /
`error` → none (still pose + badge); notifications default to
`working-waiting` (`notify --animation` overrides). Readers ignore
unknown animation names (still pose).

Transient progress (deploy/install/editor/Booth session start) is
not a message: `state <animation> [--ttl SECONDS]` / D-Bus `State`
writes a top-level `state` object `{animation, created, ttlSec}`
beside `entries` in the inbox file. The plasmoid plays it bounded
if fresh, ignores it after expiry, and never badges it. `state
none` clears it. Additive in protocol v1; old readers ignore both
`animation` and `state`.

## Do not disturb

Delivery is suppressed when any of these hold, except for `critical`
urgency, which always delivers:

1. the `dnd` flag file exists in the state directory
   (`djank-assistant dnd on|off`),
2. `DJANK_ASSISTANT_DND=1` in the helper's environment,
3. `--dnd` on that single CLI call.

Suppressed entries are **not stored** and not forwarded; the caller
learns about it from the `suppressed-dnd` output / empty D-Bus id.
The plasmoid's own snooze is separate and purely presentational: it
pauses thoughts and popups, unread entries still wait in the inbox.

## Versioning

- `Ping` returns the protocol version; the inbox carries its own
  `"version"` field. Both are `1`.
- Compatible evolution is additive only: new optional payload/entry
  fields, new Booth event types, new D-Bus methods. Existing field
  meanings, event type names, and method signatures never change.
- A breaking change bumps the protocol version, keeps the old D-Bus
  interface name working for one release where feasible, and is
  recorded here before it ships.
- Readers ignore unknown fields and unknown `kind` values are treated
  as notifications by the plasmoid; writers must not invent kinds
  outside this document without a version bump.

## Privacy

Local files and the session bus only. No network, no telemetry, no
reading of other applications' notifications. The inbox is plain JSON
in the user's state directory; deleting it deletes the history.
