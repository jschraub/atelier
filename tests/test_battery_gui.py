"""Rendered laptop controls use a recording helper, never host hardware."""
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


@unittest.skipUnless(os.environ.get('ATELIER_GUI_TESTS') == '1', 'opt-in: isolated battery panel')
class BatteryGuiTest(unittest.TestCase):
    def test_capabilities_keyboard_selection_and_reviewed_charge_limit_at_all_scales(self):
        for scale in ('1', '1.5', '2'):
            with self.subTest(scale=scale):
                self.exercise(scale)

    def test_desktop_has_no_fake_battery_controls(self):
        self.exercise('1', 'desktop')

    def test_compact_charging_info_and_selectable_diagnostics(self):
        for scale in ('1', '1.5', '2'):
            with self.subTest(scale=scale):
                self.exercise(scale, 'charging')

    def test_warnings_stay_in_the_overview(self):
        self.exercise('1', 'warning')

    def test_refused_profile_action_is_visible_and_not_replayed(self):
        self.exercise('1', 'failed')

    def test_disconnected_profile_action_is_not_replayed_on_refresh(self):
        self.exercise('1', 'stopped')

    def exercise(self, scale, mode=''):
        with tempfile.TemporaryDirectory() as directory, tempfile.TemporaryFile(mode='w+') as log:
            target = Path(directory) / 'atelier'
            shutil.copytree(CONFIG, target)
            shutil.copyfile(ROOT / 'tests/atelier-battery.qml', target / 'test.qml')
            shutil.copyfile(ROOT / 'tests/battery-fake-bridge.py', target / 'battery.py')
            record = Path(directory) / 'requests.jsonl'
            process = subprocess.Popen(
                [QS, '-p', str(target / 'test.qml'), '--no-color'], stdout=log, stderr=subprocess.STDOUT,
                env=dict(os.environ, QT_SCALE_FACTOR=scale, ATELIER_FAKE_BATTERY_MODE=mode,
                         ATELIER_FAKE_BATTERY_RECORD=str(record)))
            try:
                def ipc(*args):
                    result = subprocess.run([QS, 'ipc', '--pid', str(process.pid), 'call', 'test', *args],
                                            text=True, capture_output=True, timeout=3)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    return result.stdout
                deadline = time.monotonic() + 8
                while time.monotonic() < deadline:
                    ready = subprocess.run([QS, 'ipc', '--pid', str(process.pid), 'call', 'test', 'status'],
                                           capture_output=True, text=True, timeout=3)
                    if ready.returncode == 0 or process.poll() is not None:
                        break
                    time.sleep(.03)
                self.assertIsNone(process.poll())
                state = lambda: json.loads(ipc('status'))
                def wait_for(predicate):
                    deadline = time.monotonic() + 5
                    while time.monotonic() < deadline:
                        current = state()
                        if predicate(current):
                            return current
                        time.sleep(.02)
                    self.fail('Battery UI did not reach state: ' + json.dumps(state()))
                self.assertFalse(state()['started'])
                ipc('open')
                current = wait_for(lambda s: s['available'] and not s['busy'])
                actions = lambda: [json.loads(line)['action'] for line in record.read_text().splitlines()]
                self.assertEqual(actions(), ['status'])
                if mode == 'charging':
                    self.assertFalse(current['targetVisible'])
                    summary = '\n'.join(current['text'])
                    self.assertLess(current['height'], 380)
                    for label in ('22%', '3h 51m until full', 'External power connected', '99.4% · 36 cycles'):
                        self.assertIn(label, summary)
                    for label in ('ucsi-', 'amd_pstate', 'Charge limit', 'FRANDBA', 'degraded'):
                        self.assertNotIn(label, summary)
                    ipc('focusControl', 'battery-health-info-BAT1')
                    wait_for(lambda s: s['healthHint'])
                    ipc('key', 'Return')
                    wait_for(lambda s: not s['healthHint'] and 'FRANDBA' in '\n'.join(s['text']))
                    ipc('key', 'Escape')
                    wait_for(lambda s: 'FRANDBA' not in '\n'.join(s['text']))
                    time.sleep(.7)  # Longer than the shared 600 ms hint delay.
                    self.assertFalse(state()['healthHint'])
                    ipc('focusControl', 'battery-details')
                    ipc('key', 'Return')
                    details = wait_for(lambda s: 'amd_pstate' in '\n'.join(s['text']))
                    self.assertGreater(details['height'], current['height'])
                    self.assertIn('Charge limit\nUnsupported', '\n'.join(details['text']))
                    self.assertIn('ucsi-source-psy-USBC000:004\nConnected', '\n'.join(details['text']))
                    ipc('key', 'Return')
                    wait_for(lambda s: s['height'] < 380 and 'amd_pstate' not in '\n'.join(s['text']))
                    self.assertEqual(actions(), ['status'])
                    ipc('key', 'Alt+R')
                    wait_for(lambda s: not s['busy'] and actions() == ['status', 'status'])
                    return
                if mode == 'warning':
                    self.assertIn('Low battery', '\n'.join(current['text']))
                    self.assertIn('Performance degraded: high operating temperature', current['text'])
                    return
                if mode == 'desktop':
                    self.assertTrue(any('No system battery' in text for text in current['text']))
                    self.assertFalse(any(text in ('60%', '80%', '100%') for text in current['text']))
                    return
                self.assertTrue(any('92.5%' in text and '120' in text for text in current['text']))
                self.assertTrue(current['targetVisible'])
                self.assertIn('2h remaining', current['text'])
                ipc('focusControl', 'battery-profile-power-saver')
                self.assertEqual(state()['focused'], 'battery-profile-power-saver')
                self.assertEqual(actions(), ['status'])
                ipc('key', 'Return')
                if mode in ('failed', 'stopped'):
                    wait_for(lambda s: not s['busy'] and bool(s['message']) and not s['available'])
                    ipc('refresh')
                    wait_for(lambda s: s['available'] and not s['busy'])
                    self.assertEqual(actions().count('set-profile'), 1)
                    return
                wait_for(lambda s: not s['busy'] and s['data']['profiles']['active'] == 'power-saver')
                ipc('focusControl', 'battery-limit-BAT1-100')
                self.assertEqual(actions().count('set-limit'), 0)
                ipc('key', 'Return')
                wait_for(lambda s: not s['busy'] and s['data']['terminal_active'])
                ipc('key', 'Return')
                self.assertEqual(actions().count('set-limit'), 1)
            finally:
                process.terminate()
                process.wait(timeout=5)
                log.seek(0)
                output = log.read()
                for error in ('ERROR', 'ReferenceError', 'TypeError', 'Binding loop', 'Unable to assign', 'recursive rearrange'):
                    self.assertNotIn(error, output, output)
