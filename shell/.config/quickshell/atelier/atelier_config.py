"""Shared stdlib configuration and provider-path loader for Atelier."""
import json
import os
from pathlib import Path
import stat


def config_home(environment=None, home=None):
    env = os.environ if environment is None else environment
    if env.get('XDG_CONFIG_HOME'):
        return Path(env['XDG_CONFIG_HOME'])
    return (Path.home() if home is None else Path(home)) / '.config'


def config_path(environment=None, home=None):
    env = os.environ if environment is None else environment
    explicit = env.get('ATELIER_CONFIG_FILE')
    if explicit:
        return Path(explicit).expanduser()
    return config_home(env, home) / 'atelier/config.json'


def load_config(environment=None, home=None):
    path = config_path(environment, home)
    try:
        data = json.loads(path.read_text())
    except (OSError, ValueError):
        return {}
    if not isinstance(data, dict) or data.get('version') != 1:
        return {}
    return data


def _validated_executable(raw):
    if not isinstance(raw, str) or not raw.strip():
        return None
    candidate = Path(os.path.expandvars(raw)).expanduser()
    if not candidate.is_absolute():
        return None
    try:
        resolved = candidate.resolve(strict=True)
        metadata = resolved.stat()
    except OSError:
        return None
    if not stat.S_ISREG(metadata.st_mode):
        return None
    if metadata.st_mode & stat.S_IWOTH:
        return None
    if not os.access(resolved, os.X_OK):
        return None
    return resolved


def provider_path(name, environment=None, home=None):
    env = os.environ if environment is None else environment
    env_key = f'ATELIER_{name.upper()}_PROVIDER'
    if env_key in env:
        return _validated_executable(env[env_key])
    providers = load_config(env, home).get('providers')
    if not isinstance(providers, dict):
        return None
    return _validated_executable(providers.get(name))


def wallpaper_settings(environment=None, home=None):
    wallpaper = load_config(environment, home).get('wallpaper')
    if not isinstance(wallpaper, dict):
        return '', ''
    direct = wallpaper.get('path')
    hyprpaper = wallpaper.get('hyprpaperConfig')
    return (
        direct if isinstance(direct, str) else '',
        hyprpaper if isinstance(hyprpaper, str) else '',
    )


def fingerprint_policy(environment=None, home=None):
    fp = load_config(environment, home).get('fingerprint')
    if not isinstance(fp, dict):
        return ''
    value = fp.get('policy')
    return value if value in ('auto', 'on', 'off') else ''
