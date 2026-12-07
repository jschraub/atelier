"""Root-install staging, greeter-policy preservation, and public account metadata."""
import importlib.util
import os
from pathlib import Path
import pwd
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, ROOT / path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


sys.path.insert(0, str(ROOT / 'access'))
installer = load('access_installer', 'access/install_access.py')
sys.path.pop(0)
identity = load('access_identity', 'shell/.config/quickshell/atelier/access_identity.py')


class AccessInstallTest(unittest.TestCase):
    def test_verifier_has_private_runtime_without_desktop_session_environment(self):
        original = dict(os.environ)
        for privileged in (False, True):
            with self.subTest(privileged=privileged), tempfile.TemporaryDirectory() as directory, \
                    patch.dict(os.environ, WAYLAND_DISPLAY='live-wayland', DISPLAY=':99',
                               HYPRLAND_INSTANCE_SIGNATURE='live-session', DBUS_SESSION_BUS_ADDRESS='private-bus'), \
                    patch.object(installer.os, 'geteuid', return_value=0 if privileged else 1000), \
                    patch.object(installer.os, 'chown') as chown, \
                    patch.object(installer.pwd, 'getpwnam', return_value=SimpleNamespace(pw_uid=977, pw_gid=977)):
                source = Path(directory) / 'original.lua'
                source.write_text('-- exact staged configuration\n')
                os.environ.pop('XDG_RUNTIME_DIR', None)  # sudo's actual failure mode
                def verify(command, *, env, check, **credentials):
                    runtime = Path(env['XDG_RUNTIME_DIR'])
                    self.assertTrue(runtime.is_dir())
                    self.assertEqual(runtime.stat().st_mode & 0o777, 0o700)
                    for key in ('WAYLAND_DISPLAY', 'DISPLAY', 'HYPRLAND_INSTANCE_SIGNATURE', 'DBUS_SESSION_BUS_ADDRESS'):
                        self.assertNotIn(key, env)
                    self.assertEqual(env['HOME'], str(runtime))
                    self.assertEqual(command, ['Hyprland', '--verify-config', '-c', str(runtime / 'hyprland.lua')])
                    self.assertEqual((runtime / 'hyprland.lua').read_bytes(), source.read_bytes())
                    self.assertEqual(credentials, {'user': 977, 'group': 977, 'extra_groups': []} if privileged else {})
                    self.assertTrue(check)
                with patch.object(installer.subprocess, 'run', side_effect=verify) as run:
                    installer.verify_config(source)
                    runtime = Path(run.call_args.kwargs['env']['XDG_RUNTIME_DIR'])
                self.assertEqual(chown.call_count, 2 if privileged else 0)
                self.assertFalse(runtime.exists())
        self.assertEqual(dict(os.environ), original)

    def test_greeter_reuses_all_existing_gpu_monitor_lid_policies(self):
        original = 'hl.on("hyprland.start", function()\n    hl.exec_cmd("regreet; hyprctl dispatch \'hl.dsp.exit()\'")\nend)\nhl.monitor({ output = "DP-1", cm = "hdr" })\n'
        generated = installer.greeter_config(original)
        expected = original.replace('regreet; hyprctl', '/usr/bin/qs -p /etc/atelier/access/greeter.qml; hyprctl')
        self.assertEqual(generated, expected)
        # Already-converted Atelier greeter configs pass through unchanged.
        self.assertEqual(installer.greeter_config(generated), generated)

    def test_stage_does_not_change_live_login_or_lock_selection_and_stages_theme(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(installer.subprocess, 'run'):
            root = Path(directory) / 'root'
            assets = Path(directory) / 'assets'
            root.mkdir()
            assets.mkdir()
            bg = assets / 'bg.jpg'
            avatar = assets / 'avatar.png'
            theme = assets / 'theme.json'
            bg.write_bytes(b'jpg-bytes')
            avatar.write_bytes(b'png-bytes')
            theme.write_text('{"version": 1, "colors": {"accent": "#ffaa00"}}\n')
            stage = installer.Installer(root, ROOT)
            stage.install(1000, background=bg, avatar=avatar, theme=theme)
            self.assertFalse((root / 'etc/greetd/config.toml').exists())
            for name in installer.FILES:
                path = root / 'etc/atelier/access' / name
                self.assertTrue(path.is_file())
                self.assertFalse(path.is_symlink())
                self.assertEqual(path.stat().st_mode & 0o777, 0o644)
            self.assertEqual((root / 'etc/atelier').stat().st_mode & 0o777, 0o755)
            self.assertEqual((root / 'usr/share/atelier/access/background.jpg').read_bytes(), b'jpg-bytes')
            self.assertEqual((root / 'usr/share/atelier/access/avatars/1000.png').read_bytes(), b'png-bytes')
            staged_theme = root / 'etc/atelier/access/theme.json'
            self.assertTrue(staged_theme.is_file())
            self.assertFalse(staged_theme.is_symlink())
            self.assertEqual(staged_theme.stat().st_mode & 0o777, 0o644)
            self.assertIn('#ffaa00', staged_theme.read_text())
            self.assertNotIn('pam_fprintd', (root / 'etc/pam.d/atelier-lock').read_text())
            self.assertNotIn('pam_unix', (root / 'etc/pam.d/atelier-fingerprint').read_text())

    def test_activation_preserves_vt_user_and_foreign_policy_is_rejected(self):
        source = '[terminal]\nvt = 3\n[default_session]\n# keep\ncommand = "' + installer.OLD + '"\nuser = "greeter"\n'
        updated = installer.activate_config(source)
        self.assertEqual(updated, source.replace(installer.OLD, installer.NEW))
        for foreign in (source.replace(installer.OLD, 'a-local-greeter'), source.replace('"greeter"', '"other"')):
            with self.assertRaises(ValueError):
                installer.activate_config(foreign)

    def test_installer_never_follows_a_greeter_writable_directory_symlink(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'etc').mkdir()
            (root / 'etc/atelier').symlink_to(root / 'user-owned')
            with self.assertRaisesRegex(ValueError, 'symlink'):
                installer.Installer(root).directory('/etc/atelier/access')

    def test_method_selection_requires_explicit_enable_and_preserves_recovery_policy(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(installer, 'verify_config'), \
                patch.object(installer, 'build_auth_method', return_value=b'compiled-selector') as build:
            root = Path(directory)
            stage = installer.Installer(root, ROOT)
            path = root / 'etc/pam.d/greetd'
            stage.write('/etc/pam.d/greetd', (ROOT / 'access/auth-setup/pam/greetd').read_bytes().replace(
                b'substack     atelier-login', b'include      system-local-login'))
            original = path.read_bytes()
            stage.install(1000)
            build.assert_not_called()
            self.assertEqual(path.read_bytes(), original)
            stage.write('/etc/atelier/access/greeter-selected', b'atelier\n')
            stage.write('/etc/greetd/config.toml', ('[default_session]\ncommand = "' + installer.NEW + '"\nuser = "greeter"\n').encode())
            stage.install(1000, login_methods=True)
            stage.enable_login_methods()
            self.assertEqual(path.read_bytes(), (ROOT / 'access/auth-setup/pam/greetd').read_bytes())
            self.assertEqual((root / 'etc/pam.d/greetd.before-atelier-methods').read_bytes(), original)
            stage.install(1000)  # Subsequent routine staging rebuilds the selected module.
            self.assertEqual(build.call_count, 2)
            path.write_text('# foreign policy\nauth required pam_deny.so\n')
            with self.assertRaisesRegex(ValueError, 'unfamiliar'):
                stage.enable_login_methods()
            self.assertIn('pam_deny', path.read_text())

    def test_lock_identity_uses_real_uid_not_environment_username(self):
        with patch.dict(os.environ, USER='not-the-current-account'):
            data = identity.identities('lock')
        self.assertEqual(data['users'][0]['user'], pwd.getpwuid(os.getuid()).pw_name)
        self.assertNotIn('password', str(data))
