# Atelier

Atelier is a cohesive [Quickshell](https://quickshell.outfoxxed.me/) desktop shell for Hyprland: top bar, unified command center, AI Ask/Work panel, clipboard manager, notifications, connectivity/Bluetooth/audio/media/tray panels, display controls, battery/power management, desktop health diagnostics, and optional native greetd login & Wayland lock screens (**Atelier Access**).

## Quick start

Prerequisites (Arch/CachyOS):
- `quickshell>=0.3.2`, `stow`, `python`, `python-gobject`, `jq`, `inter-font`, `ttf-cascadia-code-nerd`
- Runtime tools used by panels: `networkmanager`, `bluez`, `bluez-utils`, `blueman`, `wireplumber`, `pavucontrol`, `brightnessctl`, `playerctl`, `polkit`, `wl-clipboard`, `libnotify`
- `xdg-terminal-exec` and a terminal for network settings, battery review and OpenCode. Set your preferred terminal desktop ID in `~/.config/xdg-terminals.list`. Captive portal links use `xdg-open` from `xdg-utils`.
- Optional: `nodejs` + `npm` + `opencode` (AI panel), `doubletake` + `gnome-network-displays` + GStreamer plugins (Screen sharing), `greetd` + `gcc` + `pam` (Atelier Access)

Install into `$HOME` via GNU Stow (preserves live-reload symlinks):

```sh
./install.sh           # stows shell, bin, and Hyprland Lua display helper
./install.sh --check   # read-only verification of installed links
desktop-shell start
```

Optional components:

```sh
./install.sh ai        # install pinned OpenCode AI client runtime
./install.sh access    # interactive wizard for root-owned login & lock screens
```

## Hyprland integration

Add Atelier's startup, bindings, and display controls adapter in your Hyprland Lua config:

```lua
local atelier_lua = os.getenv("HOME") .. "/.local/share/atelier/hypr/display_controls.lua"
local loaded, displays = pcall(dofile, atelier_lua)
if loaded and type(displays) == "table" then
    atelier_display_controls = displays
end

hl.on("hyprland.start", function()
    hl.exec_cmd("~/.local/bin/desktop-polkit start")
    hl.exec_cmd("sleep 1 && ~/.local/bin/desktop-shell start")
end)
```

Bind panels using `~/.local/bin/desktop-shell toggle <panel>` (`launcher`, `ai`, `updates`, `health`, `battery`, `displays`, `bindings`, `power`, `audio`, `audioDevices`, `bluetooth`, `media`, `tray`, `network`, `calendar`, `notifications`, `clipboard`, `sharing`) and hardware keys using `~/.local/bin/desktop-control <action>`.

## Configuration & Theming

Atelier ships with built-in defaults and reads external configuration without modifying this checkout:
- **Theme overrides**: `~/.config/atelier/theme.json` (live-reloaded automatically). See [docs/theming.md](docs/theming.md).
- **Runtime settings & providers**: `~/.config/atelier/config.json` (wallpaper path, fingerprint policy, external update & health providers). See [docs/providers.md](docs/providers.md).

## Verification

```sh
python -B scripts/test_atelier.py core
python -B scripts/test_atelier.py api
python -B scripts/test_atelier.py ui
python -B scripts/test_atelier.py all
```

See [docs/testing.md](docs/testing.md) for prerequisites, opt-in native tests, and manual verification boundaries.
