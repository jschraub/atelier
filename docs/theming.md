# Atelier Theme Contract

Atelier ships with built-in neutral graphite and amber defaults in `Theme.qml` and requires no theme file to run.

To customize colors, fonts, or layout metrics externally (for example, from a dotfiles repository that themes multiple apps from one palette), write `~/.config/atelier/theme.json` (or `$XDG_CONFIG_HOME/atelier/theme.json`):

```json
{
  "version": 1,
  "colors": {
    "background": "#181818",
    "panel": "#222222",
    "raised": "#303030",
    "hover": "#3a3a3a",
    "line": "#484848",
    "text": "#e6e6e6",
    "muted": "#a6a6a6",
    "accent": "#e5a120",
    "good": "#65c18c",
    "danger": "#ef5350"
  },
  "fonts": {
    "ui": "Inter",
    "mono": "CaskaydiaCove Nerd Font"
  },
  "metrics": {
    "radius": 14,
    "barHeight": 40,
    "barButtonPadding": 10,
    "gap": 12
  }
}
```

## Behavior

- **Live reload**: `Theme.qml` watches `~/.config/atelier/theme.json` with `FileView` (`watchChanges: true`) and applies updates immediately without restarting the shell.
- **Validation**: Missing fields, malformed JSON, unsupported `version`, invalid hex strings, or out-of-range metrics safely fall back per-field to built-in defaults.
- **Test override**: Set `ATELIER_THEME_FILE=/path/to/theme.json` when running isolated test fixtures.
- **Atelier Access (greeter & lock)**: Root-owned surfaces loaded from `/etc/atelier/access/` ignore `$HOME` and `ATELIER_THEME_FILE` and read only `/etc/atelier/access/theme.json`. Stage a theme explicitly via:

```sh
sudo python3 -B access/install_access.py --account "$(id -un)" --theme ~/.config/atelier/theme.json
```
