"""Rendered display controls use a recording fake, never the live compositor."""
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


@unittest.skipUnless(os.environ.get('ATELIER_GUI_TESTS') == '1', 'opt-in: isolated display controls')
class DisplaysGuiTest(unittest.TestCase):
    def test_review_cancel_explicit_apply_and_duplicate_guard_at_all_scales(self):
        for scale in ('1', '1.5', '2'):
            with self.subTest(scale=scale):
                self.exercise(scale)

    def test_failure_disconnect_hotplug_and_read_only_capabilities(self):
        for mode in ('failed', 'stopped', 'hotplug', 'unsupported'):
            with self.subTest(mode=mode):
                self.exercise('1', mode)

    def exercise(self, scale, mode=''):
        with tempfile.TemporaryDirectory() as directory, tempfile.TemporaryFile(mode='w+') as log:
            target = Path(directory) / 'atelier'
            shutil.copytree(CONFIG, target)
            shutil.copyfile(ROOT / 'tests/atelier-displays.qml', target / 'test.qml')
            shutil.copyfile(ROOT / 'tests/displays-fake-bridge.py', target / 'displays.py')
            record = Path(directory) / 'requests.jsonl'
            process = subprocess.Popen(
                [QS, '-p', str(target / 'test.qml'), '--no-color'], stdout=log, stderr=subprocess.STDOUT,
                env=dict(os.environ, QT_SCALE_FACTOR=scale, ATELIER_FAKE_DISPLAY_MODE=mode,
                         ATELIER_FAKE_DISPLAY_RECORD=str(record)))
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
                    self.fail('Display UI did not settle: ' + json.dumps(state()))
                actions = lambda: [json.loads(line)['action'] for line in record.read_text().splitlines()]
                self.assertFalse(state()['started'])
                ipc('open')
                current = wait_for(lambda s: s['available'] and not s['busy'])
                self.assertEqual(actions(), ['status'])
                self.assertFalse(any('hdr' in text for text in current['text']))
                def activate(name):
                    ipc('focusControl', name)
                    self.assertEqual(state()['focused'], name)
                    ipc('key', 'Return')
                activate('display-details')
                self.assertTrue(any('hdr' in text for text in state()['text']))
                activate('display-details')
                activate('display-map-DP-4')
                self.assertEqual(state()['monitors'], [dict(number='1', selected=False), dict(number='2', selected=True)])
                self.assertEqual(state()['outputIndex'], 1)
                self.assertIn('3840 × 2160', '\n'.join(state()['text']))
                activate('display-map-eDP-2')
                if mode == 'unsupported':
                    self.assertEqual(actions(), ['status'])
                    return
                if not mode:
                    ipc('selectControl', 'display-mode', '1')
                    activate('display-review-mode')
                    wait_for(lambda s: bool(s['data']['review']) and not s['busy'])
                    request = json.loads(record.read_text().splitlines()[-1])
                    self.assertEqual(request['value'], '1920x1200@60.00Hz')
                    activate('display-cancel')
                    wait_for(lambda s: not s['data']['review'] and not s['busy'])
                    activate('display-edit-position')
                    activate('display-review-position')
                    wait_for(lambda s: bool(s['data']['review']) and not s['busy'])
                    request = json.loads(record.read_text().splitlines()[-1])
                    self.assertEqual((request['value'], request['reference']), ('right', 'DP-4'))
                    activate('display-cancel')
                    wait_for(lambda s: not s['data']['review'] and not s['busy'])
                reviews = actions().count('review')
                activate('display-edit-scale')
                ipc('selectControl', 'display-scale', '1')
                ipc('focusControl', 'display-review-scale')
                self.assertEqual(state()['focused'], 'display-review-scale')
                self.assertEqual(actions().count('review'), reviews, 'Focus must never mutate or prepare a change')
                ipc('key', 'Return')
                wait_for(lambda s: bool(s['data']['review']) and not s['busy'])
                request = json.loads(record.read_text().splitlines()[-1])
                self.assertEqual((request['output'], request['operation'], request['value']), ('eDP-2', 'scale', 1.25))
                self.assertNotIn('apply', actions())
                if mode == 'hotplug':
                    ipc('refresh')
                    wait_for(lambda s: not s['data']['review'] and 'cancelled' in s['message'])
                    self.assertNotIn('apply', actions())
                    return
                if not mode:
                    ipc('focusControl', 'display-cancel')
                    ipc('key', 'Return')
                    wait_for(lambda s: not s['data']['review'] and not s['busy'])
                    ipc('focusControl', 'display-review-scale')
                    ipc('key', 'Return')
                    wait_for(lambda s: bool(s['data']['review']) and not s['busy'])
                ipc('focusControl', 'display-apply')
                ipc('key', 'Return')
                ipc('key', 'Return')
                if mode:
                    wait_for(lambda s: not s['busy'] and not s['available'] and bool(s['message']))
                    ipc('refresh')
                    wait_for(lambda s: s['available'] and not s['busy'])
                else:
                    wait_for(lambda s: not s['busy'] and s['data']['outputs'][0]['scale'] == 1.25)
                self.assertEqual(actions().count('apply'), 1)
                self.assertFalse(state()['data']['review'])
            finally:
                process.terminate()
                process.wait(timeout=5)
                log.seek(0)
                output = log.read()
                for error in ('ERROR', 'ReferenceError', 'TypeError', 'Binding loop', 'Unable to assign'):
                    self.assertNotIn(error, output, output)
