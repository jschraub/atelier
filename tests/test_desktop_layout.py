"""Render responsive desktop surfaces using only disposable services."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(os.environ.get("ATELIER_GUI_TESTS") == "1", "offscreen desktop layout")
class DesktopLayoutTest(unittest.TestCase):
    def test_bar_panels_and_osd_at_all_scales(self):
        self.render("atelier-desktop-layout.qml")

    def test_ai_modes_at_all_scales(self):
        self.render("atelier-ai.qml")

    def test_service_panels_at_all_scales(self):
        self.render("service-layout.qml")

    def render(self, fixture):
        for scale in ("1", "1.5", "2"):
            with self.subTest(scale=scale), tempfile.TemporaryDirectory() as directory:
                target = Path(directory) / "atelier"
                shutil.copytree(ROOT / "shell/.config/quickshell/atelier", target)
                shutil.copyfile(ROOT / "tests" / fixture, target / "test.qml")
                shutil.copy(ROOT / "tests/LayoutChecks.js", target)
                run = subprocess.run(
                    [os.environ.get("ATELIER_QS_BINARY", "qs"), "-p", str(target / "test.qml"), "--no-color"],
                    env=dict(os.environ, QT_SCALE_FACTOR=scale, QT_QPA_PLATFORM="offscreen",
                             QT_QUICK_BACKEND="software", XDG_CONFIG_HOME=directory, ATELIER_LAYOUT_TEST="1"),
                    capture_output=True, text=True, timeout=15)
                log = run.stdout + run.stderr
                self.assertEqual(run.returncode, 0, log)
                self.assertIn("DESKTOP_LAYOUT_OK", log, log)
                for issue in ("ERROR", "TypeError", "ReferenceError", "Unable to assign", "Binding loop",
                              "recursive rearrange", "fixture-only", "OVERFLOW"):
                    self.assertNotIn(issue, log, log)
