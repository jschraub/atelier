"""Verify Theme.qml built-in defaults, runtime theme.json overrides, live reload, and Access isolation."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]
CONFIG = ROOT / 'shell/.config/quickshell/atelier'
QS = os.environ.get('ATELIER_QS_BINARY', shutil.which('qs') or 'qs')

HARNESS = '''import QtQuick
import Quickshell
import Quickshell.Io
import "." as Atelier

ShellRoot {
    IpcHandler {
        target: "theme"
        function snapshot(): string {
            return JSON.stringify({
                background: Atelier.Theme.background.toString(),
                accent: Atelier.Theme.accent.toString(),
                text: Atelier.Theme.text.toString(),
                font: Atelier.Theme.font,
                mono: Atelier.Theme.mono,
                radius: Atelier.Theme.radius,
                barHeight: Atelier.Theme.barHeight,
                accessMode: Atelier.Theme._accessMode,
                themePath: Atelier.Theme.themePath
            });
        }
    }
}
'''


class ThemeContractStaticTest(unittest.TestCase):
    def test_access_mode_reads_only_root_owned_theme(self):
        source = (CONFIG / 'Theme.qml').read_text()
        self.assertIn('file:///etc/atelier/access/', source)
        self.assertIn('if (_accessMode) return "/etc/atelier/access/theme.json";', source)


@unittest.skipUnless(shutil.which('qs'), 'Quickshell required')
class ThemeRuntimeLoaderTest(unittest.TestCase):
    def run_harness(self, theme_file=None, update_fn=None):
        with tempfile.TemporaryDirectory(prefix='atelier-theme-test-') as directory:
            root = Path(directory)
            runtime = root / 'runtime'
            runtime.mkdir(mode=0o700)
            target = root / 'atelier'
            shutil.copytree(CONFIG, target, ignore=shutil.ignore_patterns('__pycache__', '*.pyc'))
            (target / 'test-theme.qml').write_text(HARNESS)
            env = dict(os.environ, QT_QPA_PLATFORM='offscreen', QT_QUICK_BACKEND='software',
                       XDG_RUNTIME_DIR=str(runtime), XDG_CONFIG_HOME=str(root / 'config'), HOME=str(root))
            env.pop('WAYLAND_DISPLAY', None)
            if theme_file is not None:
                env['ATELIER_THEME_FILE'] = str(theme_file)
            else:
                env.pop('ATELIER_THEME_FILE', None)
            proc = subprocess.Popen([QS, '-p', str(target / 'test-theme.qml'), '--no-color'],
                                    env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            try:
                def call():
                    return subprocess.run([QS, 'ipc', '--pid', str(proc.pid), 'call', 'theme', 'snapshot'],
                                          env=env, capture_output=True, text=True, timeout=3)
                deadline = time.monotonic() + 8
                first = None
                while time.monotonic() < deadline:
                    res = call()
                    if res.returncode == 0:
                        first = json.loads(res.stdout)
                        break
                    if proc.poll() is not None:
                        break
                    time.sleep(0.04)
                self.assertIsNotNone(first, f'Quickshell harness did not start: {proc.poll()}')
                second = None
                if update_fn is not None:
                    update_fn()
                    deadline = time.monotonic() + 4
                    while time.monotonic() < deadline:
                        res = call()
                        if res.returncode == 0:
                            current = json.loads(res.stdout)
                            if current != first:
                                second = current
                                break
                        time.sleep(0.05)
                return first, second
            finally:
                proc.terminate()
                try:
                    proc.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    proc.kill()
                    proc.wait(timeout=3)
                if proc.stdout:
                    proc.stdout.close()

    def test_defaults_apply_when_theme_file_is_absent(self):
        snap, _ = self.run_harness()
        self.assertEqual(snap['background'], '#181818')
        self.assertEqual(snap['accent'], '#e5a120')
        self.assertEqual(snap['font'], 'Inter')
        self.assertEqual(snap['radius'], 14)
        self.assertFalse(snap['accessMode'])

    def test_valid_override_and_live_reload_and_malformed_resilience(self):
        with tempfile.TemporaryDirectory() as td:
            tf = Path(td) / 'theme.json'
            tf.write_text(json.dumps({
                'version': 1,
                'colors': {'accent': '#33aaff', 'background': 'not-a-color'},
                'fonts': {'ui': 'IBM Plex Sans'},
                'metrics': {'radius': 8, 'barHeight': 999},
            }))
            first, second = self.run_harness(
                theme_file=tf,
                update_fn=lambda: tf.write_text(json.dumps({
                    'version': 1,
                    'colors': {'accent': '#ff5500'},
                    'metrics': {'radius': 10},
                })),
            )
            self.assertEqual(first['accent'], '#33aaff')
            self.assertEqual(first['background'], '#181818')  # invalid hex fell back to default
            self.assertEqual(first['font'], 'IBM Plex Sans')
            self.assertEqual(first['radius'], 8)
            self.assertEqual(first['barHeight'], 40)  # out-of-range metric fell back to default
            self.assertIsNotNone(second, 'Theme.qml did not live-reload after theme.json update')
            self.assertEqual(second['accent'], '#ff5500')
            self.assertEqual(second['radius'], 10)
            self.assertEqual(second['font'], 'Inter')  # omitted font fell back to default

    def test_malformed_json_falls_back_cleanly_to_defaults(self):
        with tempfile.TemporaryDirectory() as td:
            tf = Path(td) / 'theme.json'
            tf.write_text('{not valid json')
            snap, _ = self.run_harness(theme_file=tf)
            self.assertEqual(snap['accent'], '#e5a120')
            self.assertEqual(snap['background'], '#181818')
