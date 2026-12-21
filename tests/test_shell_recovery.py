"""Run the production dispatcher and menu with a disposable backend and no desktop."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.environ.get("ATELIER_GUI_TESTS") == "1", "offscreen shell recovery")
class ShellRecoveryTest(unittest.TestCase):
    def test_stalled_read_and_hidden_apply_timeout_without_replay(self):
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "atelier"
            shutil.copytree(ROOT / "shell/.config/quickshell/atelier", target)
            shutil.copyfile(ROOT / "tests/worker-timeout.qml", target / "test.qml")
            (target / "displays.py").write_text("""
import json, signal, sys, time
from pathlib import Path
for line in sys.stdin:
    r = json.loads(line)
    number = r['requestId']
    with Path(__file__).with_name('actions').open('a') as log:
        print(number, r['action'], file=log)
    def result(n):
        data = dict(outputs=[], power=[], supported=True, marker=n,
                    review={'id': 'fixture'} if n in (3, 4) else None)
        print(json.dumps(dict(type='result', requestId=n, ok=True, data=data)), flush=True)
    def late_reply(*args):
        time.sleep(.12)
        result(number)
        sys.exit()
    if number in (1, 4):
        signal.signal(signal.SIGTERM, late_reply)
        while True:
            if number == 1:
                result(0)
            time.sleep(.05)
    result(number)
""")
            run = subprocess.run(
                [os.environ.get("ATELIER_QS_BINARY", "qs"), "-p", str(target / "test.qml"), "--no-color"],
                env=dict(os.environ, QT_QPA_PLATFORM="offscreen", XDG_CONFIG_HOME=tmp),
                capture_output=True, text=True, timeout=8)
            log = run.stdout + run.stderr
            self.assertEqual(run.returncode, 0, log)
            self.assertIn("TIMEOUT_OK", log, log)
            for problem in ("TIMEOUT_FAILED", "TypeError", "ReferenceError", "Binding loop"):
                self.assertNotIn(problem, log, log)
            self.assertEqual((target / "actions").read_text().splitlines(),
                             ["1 status", "2 status", "3 review", "4 apply", "5 status"])

    def test_worker_filters_stale_results_and_only_polls_while_visible(self):
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "atelier"
            shutil.copytree(ROOT / "shell/.config/quickshell/atelier", target)
            shutil.copyfile(ROOT / "tests/atelier-worker.qml", target / "test.qml")
            (target / "fixture.py").write_text("""
import json, sys
from pathlib import Path
for line in sys.stdin:
    request = json.loads(line)
    number = request["requestId"]
    with Path(__file__).with_name("actions").open("a") as log:
        print(number, request["action"], file=log)
    def result(id):
        print(json.dumps(dict(type="result", requestId=id, ok=True, data=id)), flush=True)
    result(number - 1)
    if number == 4:
        print("{invalid", flush=True)
    elif number == 5:
        print(json.dumps(dict(type="unavailable", message="No provider")), flush=True)
        break
    else:
        result(number)
        result(number)
""")
            run = subprocess.run(
                [os.environ.get("ATELIER_QS_BINARY", "qs"), "-p", str(target / "test.qml"), "--no-color"],
                env=dict(os.environ, QT_QPA_PLATFORM="offscreen", XDG_CONFIG_HOME=tmp),
                capture_output=True, text=True, timeout=8)
            log = run.stdout + run.stderr
            self.assertEqual(run.returncode, 0, log)
            self.assertIn("WORKER_OK", log, log)
            self.assertEqual((target / "actions").read_text().splitlines(),
                             ["1 status", "2 status", "3 status", "4 change", "5 status", "6 status"])

    def test_reconnect_feedback_and_launcher_ownership(self):
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "atelier"
            shutil.copytree(ROOT / "shell/.config/quickshell/atelier", target)
            # Substitute only the layer surface. Keep the actual card, footer and viewport.
            menu = target / "MenuWindow.qml"
            source = menu.read_text().replace("PanelWindow {", "FloatingWindow {")
            menu.write_text(source[:source.index("    screen:")] +
                            "    implicitWidth: 1000; implicitHeight: 360\n" +
                            source[source.index("    color:"):])
            for window in ("Osd", "Bar", "Wallpaper", "Toasts"):
                (target / f"{window}.qml").write_text(
                    "import QtQuick\nItem { property var shell; property var screen; property var service; property string path }\n")
            for helper in ("battery.py", "displays.py", "health.py", "update_bridge.py"):
                (target / helper).write_text("""
import json, sys
from pathlib import Path
for line in sys.stdin:
    r = json.loads(line)
    with Path(__file__).with_name("reads").open("a") as log:
        print(Path(__file__).name, r["action"], file=log)
    print(json.dumps(dict(type="result", requestId=r["requestId"], ok=False, message="Fixture")), flush=True)
""")
            (target / "backend.py").write_text("""
import json, sys
from pathlib import Path
print(json.dumps(dict(type="state", data=dict(network=dict(wifi=True, label="Fixture")))), flush=True)
for line in sys.stdin:
    r = json.loads(line)
    with Path(__file__).with_name("actions").open("a") as log:
        print(r["action"], file=log)
    if r["action"] == "rescan":
        break
    if r["action"] == "networks":
        print(json.dumps(dict(type="networks", data=dict(items=[], vpns=[], proton=True))), flush=True)
    if r["action"] == "launch":
        print(json.dumps(dict(type="result", data=dict(action="launch", ok=True, requestId=r["requestId"]))), flush=True)
""")
            shell = target / "shell.qml"
            fixture = (ROOT / "tests/shell-recovery.inc").read_text()
            shell.write_text(shell.read_text().rstrip()[:-1] + fixture + "\n}\n")
            run = subprocess.run(
                [os.environ.get("ATELIER_QS_BINARY", "qs"), "-p", str(shell), "--no-color"],
                env=dict(os.environ, ATELIER_TEST="1", QT_QPA_PLATFORM="offscreen",
                         QT_QUICK_BACKEND="software", XDG_CONFIG_HOME=tmp, XDG_STATE_HOME=tmp),
                capture_output=True, text=True, timeout=12)
            log = run.stdout + run.stderr
            self.assertEqual(run.returncode, 0, log)
            self.assertIn("RECOVERY_OK", log, log)
            for issue in ("ERROR", "TypeError", "ReferenceError", "Unable to assign", "Binding loop", "fixture-secret"):
                self.assertNotIn(issue, log, log)
            self.assertEqual((target / "actions").read_text().splitlines(), ["rescan", "networks", "launch"])
            self.assertEqual((target / "reads").read_text().splitlines(), [
                "battery.py status", "displays.py status", "health.py status",
                "update_bridge.py status", "battery.py status"])
