<!-- SPDX-License-Identifier: MIT -->
# djank-assistant (shared helper)

Local inbox helper + opt-in D-Bus service for the
`com.koollook.djankassistant` plasmoid. Protocol, Booth event schema,
DND rules, and versioning: [PROTOCOL.md](PROTOCOL.md).

Contents:

- `djank-assistant.py` — CLI (`notify`, `booth-event`, `thought`,
  `list`, `dismiss`, `dnd`, `serve`); the only writer of
  `${XDG_STATE_HOME:-~/.local/state}/koollook/djank-assistant/inbox.json`.
  Stdlib only, except `serve`, which needs PyGObject/Gio and says so
  clearly when it is missing.
- `org.koollook.DjankAssistant.xml` — D-Bus introspection for the
  opt-in service contract.
- `org.koollook.DjankAssistant.service` — D-Bus activation template
  (deploy replaces `/home/USER`).
- `djank-assistant.service` — systemd user unit template.
- `djank-assistant-autostart.desktop` — autostart fallback template.

None of the templates is installed by the plasmoid package; a deploy
step elsewhere installs them only when the user opts in. Nothing here
replaces or mirrors `org.freedesktop.Notifications`; forwarding to the
real daemon happens solely with the CLI's explicit `--forward` flag.

License: MIT, copyright Rait Liiv.
