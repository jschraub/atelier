"""Real keyboard events over fake clipboard history; never accesses the clipboard."""
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile
import time
import unittest
import zlib

ROOT = Path(__file__).resolve().parents[1]
QS = os.environ.get('ATELIER_QS_BINARY', shutil.which('qs') or 'qs')


@unittest.skipUnless(os.environ.get('ATELIER_GUI_TESTS') == '1', 'opt-in: fake clipboard picker UI')
class ClipboardUiTest(unittest.TestCase):
    def test_delayed_search_and_copy_replies_cannot_retarget_actions(self):
        with tempfile.TemporaryDirectory() as directory:
            config = Path(directory) / 'atelier'
            shutil.copytree(ROOT / 'shell/.config/quickshell/atelier', config)
            shutil.copyfile(ROOT / 'tests/clipboard-ownership.qml', config / 'test.qml')
            (config / 'clipboard.py').write_text("""
import json, sys
from pathlib import Path
for line in sys.stdin:
    r = json.loads(line)
    action = r['action']
    with Path(__file__).with_name('actions').open('a') as log:
        print(action, r.get('id', r.get('query', '')), file=log)
    if action == 'copy' and r['id'] == 'old':
        print(json.dumps(dict(type='copied', data=dict(generation=r['generation'],
                                                      requestId=r['requestId']))), flush=True)
    if action != 'list' or r['query'] == 'missing':
        continue
    item = dict(id=r['query'] or 'old', kind='text', text='fixture', label='fixture', size=7)
    print(json.dumps(dict(type='state', data=dict(generation=r['generation'], ready=True,
                                                items=[item], count=1))), flush=True)
""")
            run = subprocess.run([QS, '-p', str(config / 'test.qml'), '--no-color'],
                                 env=dict(os.environ, QT_QPA_PLATFORM='offscreen', XDG_CONFIG_HOME=directory),
                                 capture_output=True, text=True, timeout=8)
            log = run.stdout + run.stderr
            self.assertEqual(run.returncode, 0, log)
            self.assertIn('OWNERSHIP_OK', log, log)
            for error in ('OWNERSHIP_FAILED', 'TypeError', 'ReferenceError', 'Unable to assign', 'Binding loop'):
                self.assertNotIn(error, log, log)
            actions = (config / 'actions').read_text().splitlines()
            self.assertIn('list missing', actions)
            self.assertEqual([a for a in actions if a.startswith(('copy', 'delete'))],
                             ['copy current', 'copy old'])

    def test_search_keyboard_copy_delete_pause_clear_and_dismissal(self):
        with tempfile.TemporaryDirectory() as directory, tempfile.TemporaryFile(mode='w+') as log:
            config = Path(directory) / 'atelier'
            shutil.copytree(ROOT / 'shell/.config/quickshell/atelier', config)
            shutil.copyfile(ROOT / 'tests/atelier-clipboard.qml', config / 'test.qml')
            if os.environ.get('QT_QPA_PLATFORM') == 'offscreen':
                shutil.copyfile(ROOT / 'tests/menu-offscreen.qml', config / 'MenuWindow.qml')
            def chunk(kind, data):
                return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
            (config / 'clipboard.png').write_bytes(b'\x89PNG\r\n\x1a\n' +
                chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 8, 2, 0, 0, 0)) +
                chunk(b'IDAT', zlib.compress(b'\x00\x20\x20\x20')) + chunk(b'IEND', b''))
            process = subprocess.Popen([QS, '-p', str(config / 'test.qml'), '--no-color'], stdout=log, stderr=subprocess.STDOUT)
            try:
                def ipc(*args):
                    result = subprocess.run([QS, 'ipc', '--pid', str(process.pid), 'call', 'test', *args], capture_output=True, text=True, timeout=3)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    return result.stdout
                def state(): return json.loads(ipc('status'))
                deadline = time.monotonic() + 8
                while time.monotonic() < deadline:
                    response = subprocess.run([QS, 'ipc', '--pid', str(process.pid), 'call', 'test', 'status'], capture_output=True, text=True)
                    if process.poll() is not None or (response.returncode == 0 and json.loads(response.stdout)['matches'] == 2): break
                    time.sleep(.05)
                self.assertIsNone(process.poll())
                self.assertTrue(state()['plainText'])
                self.assertEqual(state()['index'], 0)
                ipc('key', 'Down')
                self.assertEqual(state()['index'], 1)
                time.sleep(.05)
                self.assertTrue(state()['imageVisible'])
                self.assertGreaterEqual(state()['imageHeight'], 160)
                self.assertTrue(state()['imageReady'])
                self.assertIn('1 × 1', state()['details'])
                ipc('click', 'clipboard-preview-toggle')
                self.assertFalse(state()['imageVisible'])
                self.assertEqual(state()['copies'], [])
                ipc('click', 'clipboard-preview-toggle')
                ipc('key', 'Ctrl+Delete')
                self.assertEqual(state()['count'], 1)
                self.assertEqual(state()['copies'], [])
                self.assertEqual(ipc('click', 'clipboard-pause').strip(), 'true')
                self.assertTrue(state()['paused'])
                ipc('search', 'no-match'); time.sleep(.12)
                self.assertEqual(state()['matches'], 0)
                ipc('search', 'first'); time.sleep(.12)
                self.assertEqual(state()['matches'], 1)
                ipc('key', 'Return')
                self.assertEqual(state()['copies'], ['first'])
                self.assertEqual(state()['panel'], '')
                ipc('open')
                for seconds in (300, 1800, 3600, 0):
                    self.assertEqual(ipc('click', 'clipboard-expiry').strip(), 'true')
                    self.assertEqual(state()['expirySeconds'], seconds)
                ipc('key', 'Down')
                self.assertEqual(state()['selected'], 'image')
                ipc('prepend')
                self.assertEqual(state()['selected'], 'image', 'New arrivals must not replace the inspected preview')
                self.assertEqual(state()['index'], 2)
                ipc('longText')
                self.assertIn('16384 of 20000', state()['details'])
                self.assertIn('copying preserves the full item', state()['details'])
                self.assertTrue(state()['summary'].endswith('…'))
                self.assertEqual(ipc('click', 'clipboard-clear').strip(), 'true')
                self.assertEqual(state()['count'], 0)
                self.assertEqual(state()['copies'], [])
                ipc('key', 'Escape')
                self.assertEqual(state()['panel'], '')
                ipc('open')
                ipc('focusSelection')
                ipc('key', 'Down')
                selected = state()
                self.assertTrue(selected['rowFocused'] and selected['rowSelected'])
                self.assertEqual(selected['selected'], 'image')
                self.assertEqual(selected['copies'], [])
                ipc('key', 'Return')
                self.assertEqual(state()['copies'], ['image'])
                self.assertEqual(state()['panel'], '')
            finally:
                process.terminate(); process.wait(timeout=8)
                log.seek(0)
                output = log.read()
                for issue in ('ERROR', 'ReferenceError', 'TypeError', 'Unable to assign', 'Binding loop'):
                    self.assertNotIn(issue, output, output)
