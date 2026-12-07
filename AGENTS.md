# Atelier

Standalone Quickshell desktop shell for Hyprland (`shell/`, `bin/`, `hypr/`, `access/`, `ai/`, `scripts/`, `tests/`, `docs/`).

## Boundaries

- Keep Atelier standalone and host-agnostic: never hardcode personal machine names, personal wallpaper paths, or dotfiles repository paths inside Atelier.
- User customization enters strictly through documented contracts: `~/.config/atelier/theme.json`, `~/.config/atelier/config.json`, and root-staged `/etc/atelier/access/theme.json` for Access surfaces.
- Keep privileged operations and external protocols out of QML presentation code.
- Root-owned Access (`lock.qml`, `greeter.qml`) must never read unprivileged user theme/config files from `$HOME`.
- Keep private payloads out of logs. Attach files, clipboard or screen context to AI only when explicitly selected. Opening a UI never submits prompts or mutates system state.
- Code/test approval is not deployment approval: Stow installs, package installs, PAM/greetd staging, and service restarts require explicit authorization. Use disposable fixtures for tests.
- Commits, PRs and comments carry no AI-authorship attribution.

## Verification

Run targeted tests, then `python -B scripts/test_atelier.py core`, `api`, `ui`, or `all`. See [docs/testing.md](docs/testing.md).
