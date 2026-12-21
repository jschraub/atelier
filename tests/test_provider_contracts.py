"""Test Atelier config/provider contracts and standalone install.sh (fresh & legacy migration)."""
import importlib.util
import json
import os
import select
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / 'shell/.config/quickshell/atelier'


def load_module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    mod = importlib.util.module_from_spec(spec)
    with patch.object(sys, 'path', [str(CONFIG), *sys.path]):
        spec.loader.exec_module(mod)
    return mod


atelier_config = load_module('atelier_config', CONFIG / 'atelier_config.py')
health_mod = load_module('atelier_health_standalone', CONFIG / 'health.py')


class AtelierConfigContractTest(unittest.TestCase):
    def test_rejects_relative_and_world_writable_providers(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            ok_exec = root / 'provider.sh'
            ok_exec.write_text('#!/bin/sh\necho ok\n')
            ok_exec.chmod(0o755)
            bad_ww = root / 'world.sh'
            bad_ww.write_text('#!/bin/sh\necho bad\n')
            bad_ww.chmod(0o777)
            cfg = root / 'config.json'
            cfg.write_text(json.dumps({
                'version': 1,
                'providers': {
                    'updates': str(ok_exec),
                    'health': str(bad_ww),
                    'relative': 'relative/path.sh',
                },
            }))
            env = {'ATELIER_CONFIG_FILE': str(cfg)}
            self.assertEqual(atelier_config.provider_path('updates', env), ok_exec.resolve())
            self.assertIsNone(atelier_config.provider_path('health', env))
            self.assertIsNone(atelier_config.provider_path('relative', env))

    def test_update_bridge_standalone_reports_unconfigured_cleanly(self):
        with tempfile.TemporaryDirectory() as td:
            env = dict(os.environ, XDG_CONFIG_HOME=td, ATELIER_CONFIG_FILE=str(Path(td) / 'missing.json'))
            env.pop('ATELIER_UPDATES_PROVIDER', None)
            proc = subprocess.run([sys.executable, '-B', str(CONFIG / 'update_bridge.py')],
                                  input='', capture_output=True, text=True, env=env, timeout=5)
            self.assertEqual(proc.returncode, 0)
            reply = json.loads(proc.stdout.strip())
            self.assertEqual(reply['type'], 'unavailable')
            self.assertIn('providers.updates', reply['message'])

    def test_update_bridge_delegates_to_configured_provider(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            provider = root / 'fake-update-provider.py'
            provider.write_text('''#!/usr/bin/env python3
import json, sys
for line in sys.stdin:
    req = json.loads(line)
    print(json.dumps({
        "type": "result",
        "requestId": req.get("requestId"),
        "ok": True,
        "data": {"status": {"machine": "custom-host", "action": req["action"]}},
    }), flush=True)
''')
            provider.chmod(0o755)
            cfg = root / 'config.json'
            cfg.write_text(json.dumps({'version': 1, 'providers': {'updates': str(provider)}}))
            env = dict(os.environ, ATELIER_CONFIG_FILE=str(cfg))
            env.pop('ATELIER_UPDATES_PROVIDER', None)
            requests = (
                json.dumps({'action': 'status', 'requestId': 1}) + '\n'
                + json.dumps({'action': 'setup-custom-tool', 'requestId': 2}) + '\n'
                + json.dumps({'action': 'evil;rm', 'requestId': 3}) + '\n'
            )
            proc = subprocess.run([sys.executable, '-B', str(CONFIG / 'update_bridge.py')],
                                  input=requests, capture_output=True, text=True, env=env, timeout=5)
            self.assertEqual(proc.returncode, 0)
            replies = [json.loads(line) for line in proc.stdout.splitlines() if line.strip()]
            self.assertEqual(len(replies), 3)
            self.assertTrue(replies[0]['ok'])
            self.assertEqual(replies[0]['data']['status']['machine'], 'custom-host')
            self.assertTrue(replies[1]['ok'])
            self.assertEqual(replies[1]['data']['status']['action'], 'setup-custom-tool')
            self.assertFalse(replies[2]['ok'])

    def test_stopping_bridge_reaps_provider_blocked_mid_reply(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            provider = root / 'blocked.py'
            provider.write_text('''#!/usr/bin/env python3
import json, os, sys
for line in sys.stdin:
    request = json.loads(line)
    print(json.dumps(dict(type="result", requestId=request["requestId"], ok=True,
                          data=dict(pid=os.getpid()))), flush=True)
    print("{", end="", flush=True)
    sys.stdin.read()
''')
            provider.chmod(0o755)
            cfg = root / 'config.json'
            cfg.write_text(json.dumps({'version': 1, 'providers': {'updates': str(provider)}}))
            env = dict(os.environ, ATELIER_CONFIG_FILE=str(cfg))
            env.pop('ATELIER_UPDATES_PROVIDER', None)
            with subprocess.Popen([sys.executable, '-B', str(CONFIG / 'update_bridge.py')],
                                  stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                  env=env, text=True) as bridge:
                try:
                    bridge.stdin.write('{"action":"status","requestId":1}\n{"action":"status","requestId":2}\n')
                    bridge.stdin.flush()
                    self.assertTrue(select.select([bridge.stdout], [], [], 5)[0])
                    pid = json.loads(bridge.stdout.readline())['data']['pid']
                    bridge.terminate()
                    self.assertEqual(bridge.wait(timeout=7), 0)
                    self.assertFalse(Path(f'/proc/{pid}').exists())
                finally:
                    if bridge.poll() is None:
                        bridge.kill()

    def test_health_omits_setup_group_when_no_provider_configured(self):
        checks = health_mod.HealthChecks(provider=None)
        machine, findings = checks.setup()
        self.assertEqual(machine, '')
        self.assertEqual(findings, [])


@unittest.skipUnless(shutil.which('stow'), 'GNU stow required')
class InstallScriptTest(unittest.TestCase):
    def test_foreign_parent_blocks_all_packages_before_migration_or_backups(self):
        for parent in ('.config/quickshell/atelier', '.config/quickshell', '.local/share', '.config/hypr'):
            with self.subTest(parent=parent), tempfile.TemporaryDirectory() as td:
                root = Path(td)
                home, foreign, old = root / 'home', root / 'foreign', root / 'old'
                foreign.mkdir()
                link = home / parent
                link.parent.mkdir(parents=True)
                link.symlink_to(foreign)
                shell = home / '.config/quickshell/atelier/shell.qml'
                shell.parent.mkdir(parents=True, exist_ok=True)
                shell.write_text('personal shell')
                legacy = home / '.local/bin/desktop-shell'
                legacy.parent.mkdir(parents=True)
                legacy.symlink_to(old / 'desktop-shell')
                env = dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(home / '.config'))
                args = [] if parent == '.config/quickshell/atelier' else ['--migrate-from', str(old)]
                result = subprocess.run([str(ROOT / 'install.sh'), *args],
                                        env=env, capture_output=True, text=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(str(link), result.stderr)
                self.assertEqual(shell.read_text(), 'personal shell')
                self.assertEqual(legacy.readlink(), old / 'desktop-shell')
                self.assertEqual(link.readlink(), foreign)

    def test_fresh_install_check_and_legacy_live_and_dangling_migration(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            home = root / 'home'
            home.mkdir()
            old_dotfiles = root / 'old-dotfiles'
            (old_dotfiles / 'quickshell/.config/quickshell/atelier').mkdir(parents=True)
            (old_dotfiles / 'hyprland-common/.local/bin').mkdir(parents=True)
            (old_dotfiles / 'hyprland-common/.config/hypr').mkdir(parents=True)

            # Create BOTH live and dangling legacy dotfiles symlinks + a foreign file to preserve
            (home / '.config/quickshell').mkdir(parents=True)
            (home / '.local/bin').mkdir(parents=True)
            (home / '.config/hypr').mkdir(parents=True)
            (home / '.config/quickshell/atelier').symlink_to(old_dotfiles / 'quickshell/.config/quickshell/atelier')
            (home / '.local/bin/desktop-shell').symlink_to(old_dotfiles / 'hyprland-common/.local/bin/desktop-shell')  # dangling!
            (home / '.local/bin/dotfiles-keep-awake.sh').symlink_to(old_dotfiles / 'hyprland-common/.local/bin/dotfiles-keep-awake.sh')
            (home / '.config/hypr/display_controls.lua').symlink_to(old_dotfiles / 'hyprland-common/.config/hypr/display_controls.lua')
            foreign = home / '.local/bin/my-personal-script'
            foreign.write_text('#!/bin/sh\n')

            env = dict(os.environ, HOME=str(home), XDG_CONFIG_HOME=str(home / '.config'))
            # Dry-run should not mutate anything
            dry = subprocess.run([str(ROOT / 'install.sh'), '--dry-run', '--migrate-from', str(old_dotfiles)],
                                 env=env, capture_output=True, text=True, check=True)
            self.assertIn('would retire legacy symlink', dry.stdout)
            self.assertTrue((home / '.local/bin/desktop-shell').is_symlink())

            # Real install migrates legacy links and stows shell/bin/hypr
            subprocess.run([str(ROOT / 'install.sh'), '--migrate-from', str(old_dotfiles)],
                           env=env, capture_output=True, text=True, check=True)
            self.assertEqual((home / '.config/quickshell/atelier/shell.qml').resolve(),
                             (ROOT / 'shell/.config/quickshell/atelier/shell.qml').resolve())
            self.assertEqual((home / '.local/bin/desktop-shell').resolve(),
                             (ROOT / 'bin/.local/bin/desktop-shell').resolve())
            self.assertEqual((home / '.local/bin/atelier-keep-awake').resolve(),
                             (ROOT / 'bin/.local/bin/atelier-keep-awake').resolve())
            self.assertEqual((home / '.local/share/atelier/hypr/display_controls.lua').resolve(),
                             (ROOT / 'hypr/.local/share/atelier/hypr/display_controls.lua').resolve())
            self.assertFalse((home / '.local/bin/dotfiles-keep-awake.sh').exists())
            self.assertFalse((home / '.local/bin/dotfiles-keep-awake.sh').is_symlink())
            self.assertFalse((home / '.config/hypr/display_controls.lua').is_symlink())
            self.assertTrue(foreign.is_file())

            # --check should pass
            chk = subprocess.run([str(ROOT / 'install.sh'), '--check'], env=env, capture_output=True, text=True)
            self.assertEqual(chk.returncode, 0, chk.stdout + chk.stderr)
