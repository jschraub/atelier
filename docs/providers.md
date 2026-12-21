# Atelier Configuration & Provider Contracts

Atelier reads optional runtime settings from `~/.config/atelier/config.json` (or `$XDG_CONFIG_HOME/atelier/config.json`, overridable via `ATELIER_CONFIG_FILE` for tests):

```json
{
  "version": 1,
  "wallpaper": {
    "path": "~/.config/backgrounds/example.png",
    "hyprpaperConfig": "~/.config/hypr/hyprpaper.conf"
  },
  "fingerprint": {
    "policy": "auto"
  },
  "providers": {
    "updates": "/abs/path/to/update-provider",
    "health": "/abs/path/to/health-provider"
  }
}
```

## Security & Validation

- Provider paths must be **absolute**, resolve to **regular executable files**, and must **not be world-writable**.
- Atelier invokes providers directly via `argv` (never through a shell).
- Missing or unconfigured providers degrade cleanly:
  - **Updates**: displays an explicit unconfigured state without error loops.
  - **Health**: runs Atelier's generic compositor, systemd user service, and storage checks and omits external setup findings cleanly.

## Updates Provider Protocol

`providers.updates` is spawned lazily by `update_bridge.py` and speaks line-delimited JSON on stdin/stdout:
- Requests: `{"action": "status"|"check"|"update"|"apply-setup"|"configure-setup"|"setup-<id>", "requestId": <int>}`
- Replies: `{"type": "result", "requestId": <int>, "ok": true|false, "data": {...}, "message": "..."}`

Flush one matching reply within 150 seconds for `status` or 210 seconds for
other actions. Report a review terminal handoff promptly and track it through
status reads. On timeout the bridge closes provider stdin, then terminates
the provider if it does not exit. A new bridge starts with `status` only.

Providers that manage a separate Atelier repository can include `atelier_revision`,
`atelier_last_verified_revision` and `atelier_remote` (with `revision`, `ahead`
and `behind`) in `data.status`. The panel shows these under Details and offers
review when either repository has incoming changes. Set `verified_current_checkout`
to true only when both checked-out revisions match the verified deployment.
Providers without these fields keep the single-checkout view.

## Health Provider Protocol

`providers.health` is invoked as `<provider> --json` (read-only) and returns exit code `0`, `1`, or `2` with JSON:

```json
{
  "machine": "host-profile",
  "findings": [
    {
      "component": "theme",
      "label": "theme check",
      "state": "OK",
      "detail": "matches checkout"
    }
  ]
}
```

States must be one of `OK`, `DRIFT`, or `UNKNOWN`.
