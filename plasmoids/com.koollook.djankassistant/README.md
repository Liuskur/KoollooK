<!-- SPDX-License-Identifier: MIT -->
# DJänk Assistant (`com.koollook.djankassistant`)

A small rabbit helper for the panel or desktop: rotating thoughts
(English/Estonian) in a speech bubble, an optional sunglasses overlay,
a gentle idle bob that respects reduced motion and the system
animation duration factor, snooze, and — only if you opt in —
delivery of notifications and DJ Booth events into the bubble.

DJänk **never steals focus**: new entries change the mascot pose and
badge only; the popup opens on your click or the right-click
"Summon DJänk" action, and every button is `Qt.NoFocus`.

**Unverified on Queen.** This release (0.2.0) is static-checked
only (QML syntax checker, metadata/kcfg/i18n/thoughts contract tests,
helper CLI tests). Runtime behaviour on Queen (Plasma 6.8) — popup
placement, DataSource polling, image rendering — still needs a live
pass before anyone claims it works there.

## Install

From a clone of the KoollooK repo, once packaging includes this
plasmoid:

```bash
./scripts/package.sh   # builds dist/*.plasmoid
kpackagetool6 -t Plasma/Applet -u dist/com.koollook.djankassistant-0.2.0.plasmoid
```

Or directly from the source tree for testing:

```bash
kpackagetool6 -t Plasma/Applet -i plasmoids/com.koollook.djankassistant
# update an existing install with -u instead of -i
```

Then right-click panel/desktop → Add Widgets → **DJänk Assistant
(KoollooK)**. Adding the widget is the opt-in for the mascot and
thoughts; notification delivery stays off until you turn it on.

## Notification delivery (opt-in, explained)

DJänk does **not** replace, mirror, or intercept the system
notification daemon (`org.freedesktop.Notifications`). Your existing
notifications keep working exactly as before, whether DJänk is
installed or not.

What "delivery" means here, precisely:

1. A separate helper, `shared/djank-assistant/djank-assistant.py`,
   writes entries to a local inbox file:
   `${XDG_STATE_HOME:-~/.local/state}/koollook/djank-assistant/inbox.json`.
   Programs feed it explicitly, via its CLI or its own opt-in D-Bus
   service `org.koollook.DjankAssistant` — never by DJänk snooping on
   other applications' notifications.
2. The plasmoid polls that file every 5 seconds (a fixed `cat`
   command; a missing file simply means an empty inbox).
3. Entries appear in the speech bubble **only if** *Deliver helper
   notifications* is enabled in Configure (default: off). DJ Booth
   events are a separate toggle (default: on, but they only arrive
   if Booth/the helper is wired up).
4. Dismissing an entry asks the helper to remove it from the inbox.
   Without the helper installed, dismissal lasts for the session and
   the mascot/thoughts still work — graceful degradation, no error
   box.

The helper can optionally forward an entry to the real daemon, but
only when the caller passes `--forward` for that entry. Full contract,
Booth event schema, DND rules, and versioning:
`shared/djank-assistant/PROTOCOL.md`.

Helper/service installation is a separate, explicit step (deploy
tooling elsewhere): the plasmoid package installs no service, no
autostart entry, and no helper binary.

## Settings

Configure → General: enabled, sunglasses, reduced motion (no idle
bobbing; a system animation factor of 0 also stops it), preferred
corner (bubble alignment hint only — Plasma owns placement), rotating
thoughts + interval, snooze length, notification delivery (opt-in),
Booth events, and an optional helper path override (empty = standard
locations). Settings survive updates; kcfg entries are never renamed.

Thoughts live in `contents/thoughts.json` (EN+ET, stable ids,
editable). The widget loads that copy when local-file reads are
allowed and otherwise falls back to an identical embedded copy, so
editing the JSON is safe either way. A canonical copy may later live
in `shared/djank-animation/thoughts.json` with the same id style.

Avatar animations: the existing 5-second DJänk animations
(waking on greeting/first summon, working-waiting for unread/busy,
idle-connecting, making-something for progress, milestone-level-up
for success/dismiss-all, wink for a new thought) play bounded and
visibility-gated over the still pose, reduced-motion/snooze/config
off means still. Assets are not duplicated into this package:
`bash scripts/djank-animation-deploy.sh install --assistant`
installs the transparent variants to
`~/.local/share/koollook/djank-animation/avatar/` (Configure can
override the path); without them, or without QtMultimedia
(`qt6-multimedia` + `qt6-multimedia-ffmpeg`), the still mascot
shows — no error box.

Mascot images are self-contained placeholders
(`contents/images/djank-idle.svg`, `djank-deliver.svg`) so the Store
package stands alone; the full pose set is produced separately.

## Booth protocol (summary)

Booth will emit events such as `track-started`, `beat` (transient,
never stored), `clipping`, `recording`, `stream-live`, and `error`
through `djank-assistant booth-event <type> --json '{...}'` or the
D-Bus `BoothEvent` method. Booth itself is not modified by this
package. Schema and examples: `shared/djank-assistant/PROTOCOL.md`.

License: MIT, copyright Rait Liiv (see `/LICENSE`).
