#!/usr/bin/env python3
"""Automated E2E UI tests for qalculate-silica on the SFDK emulator.

Re-uses the EmulatorUI helper (virtual touch/keyboard daemon, screenshots) that
was adopted from the harbour-spinfish project.

Stages covered (mirrors the implementation phases):
  0. Install: library + app RPMs install cleanly (i486) and the app starts
  1. Basic operations on the General keypad (results verified via history)
  2. Keypad selector and Scientific / Programming / Algebra keypads
  3. Unit converter page
  4. Number base converter page
  5. No crashes / QML errors in the journal

Usage:
  ./scripts/sfdk-test-ui.sh --setup        # first run (installs input daemon)
  QALC_INSTALL=1 ./scripts/sfdk-test-ui.sh # (re)install RPMs before testing
"""

import glob
import json
import os
import re
import sys
import time
import unittest
from pathlib import Path
from typing import Dict, List, Optional

ROOT_DIR = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT_DIR / "scripts"))

from sfdk_ui import APP_BIN, APP_NAME, EmulatorUI  # noqa: E402

CONF_PATH = f"/home/defaultuser/.config/org.qalculate/{APP_NAME}/{APP_NAME}.conf"
OUT_DIR = ROOT_DIR / "build" / "ui-test"

# All coordinates are screenshot pixels (512x1136), used with shot=True.
KEYPAD_TABS = {"general": (64, 555), "scientific": (193, 555),
               "programming": (322, 555), "algebra": (451, 555)}
# Numeric block (always at the bottom of the screen)
NUM = {
    "7": (64, 917), "8": (193, 917), "9": (322, 917), "÷": (451, 917),
    "4": (64, 977), "5": (193, 977), "6": (322, 977), "×": (451, 977),
    "1": (64, 1037), "2": (193, 1037), "3": (322, 1037), "−": (451, 1037),
    "0": (64, 1097), ".": (193, 1097), "=": (322, 1097), "+": (451, 1097),
    "(": (64, 857), ")": (193, 857), "back": (322, 857), "C": (451, 857),
}
# Function-block keys per keypad (row y, columns by count)
PULLEY = {"about": (258, 123), "settings": (258, 176), "history": (258, 229),
          "bases": (258, 282), "units": (258, 335)}
BACK_SWIPE = (75, 550, 375, 550)


def fn_key(keypad: str, row: int, col: int, cols: int) -> tuple:
    """Position of a key in the function block (rows start at y=749, 40px apart... see Keypad.qml)."""
    ys = [606, 654, 702, 750, 798]  # function block rows (fixed 5-row block)
    w = 512 / cols
    return (int(w * col + w / 2), ys[row])


class QalculateUITest(unittest.TestCase):
    ui: EmulatorUI
    t0: str

    # ---------------------------------------------------------------- setup
    @classmethod
    def setUpClass(cls):
        OUT_DIR.mkdir(parents=True, exist_ok=True)
        cls.ui = EmulatorUI()
        cls.ui.ensure_running()
        cls.ui.wake()
        if os.environ.get("QALC_INSTALL") == "1":
            rpms = sorted(glob.glob(str(ROOT_DIR / "dist" / "i486" / "libqalculate-5.9.0-*.i486.rpm")))
            rpms = [r for r in rpms if "-devel-" not in r]
            rpms += sorted(glob.glob(str(ROOT_DIR / "qalculate-silica" / "RPMS" / "*.i486.rpm")))
            out = cls.ui.install_rpms(rpms)
            print(out)
        cls.ui.run_remote(f"rm -f {CONF_PATH}")
        cls.ui.run_remote("true")
        cls.t0 = cls.ui.run_remote("date '+%Y-%m-%d %H:%M:%S'", "root").strip()
        cls.launch()

    @classmethod
    def launch(cls):
        pids = cls.ui.launch(wait_s=4.0)
        if not pids:
            # First start under Sailjail asks for the Internet permission.
            cls.ui.click(387, 352, shot=True)
            time.sleep(5)
            pids = cls.ui.run_remote(f"pgrep -f '^{APP_BIN}' || true").strip()
        assert pids, "application did not start"
        time.sleep(2)

    @classmethod
    def tearDownClass(cls):
        cls.ui.stop()

    # -------------------------------------------------------------- helpers
    def shot(self, name: str) -> Path:
        info = self.ui.screenshot(str(OUT_DIR / f"{name}.png"))
        return Path(info["path"])

    def tap(self, xy, wait=0.35):
        self.ui.click(xy[0], xy[1], shot=True)
        time.sleep(wait)

    def keys(self, text: str):
        for ch in text:
            self.tap(NUM[ch], wait=0.25)

    def pid(self) -> str:
        return self.ui.run_remote(f"pgrep -f '^{APP_BIN}' | head -1 || true").strip()

    def history(self) -> List[Dict]:
        raw = self.ui.run_remote(f"cat {CONF_PATH} 2>/dev/null || true")
        m = re.search(r"^history=(.*)$", raw, flags=re.M)
        if not m:
            return []
        val = m.group(1).strip()
        if val.startswith('"@ByteArray(') or val.startswith("@ByteArray("):
            val = val[val.index("(") + 1: val.rindex(")")]
        val = val.strip('"').replace('\\"', '"').replace("\\\\", "\\")
        # QSettings escapes non-ASCII UTF-8 bytes in @ByteArray(...) as \xHH
        def _decode_hex_runs(match: re.Match) -> str:
            raw_bytes = bytes(int(h, 16) for h in re.findall(r"\\x([0-9a-fA-F]{2})", match.group(0)))
            return raw_bytes.decode("utf-8", errors="replace")
        val = re.sub(r"(?:\\x[0-9a-fA-F]{2})+", _decode_hex_runs, val)
        try:
            return json.loads(val)
        except ValueError:
            return []

    def last_result(self) -> Optional[str]:
        h = self.history()
        return h[0]["result"] if h else None

    def open_menu(self, entry: str):
        self.ui.swipe(256, 60, 256, 500, duration_ms=600, shot=True)
        time.sleep(1.0)
        self.tap(PULLEY[entry], wait=1.5)

    def go_back(self):
        x1, y1, x2, y2 = BACK_SWIPE
        self.ui.swipe(x1, y1, x2, y2, duration_ms=300, shot=True)
        time.sleep(1.0)

    def clear(self):
        self.tap(NUM["C"])

    def assert_alive(self, pid_before: str):
        self.assertTrue(self.pid(), "application is not running")
        self.assertEqual(pid_before, self.pid(), "application restarted (crash?)")

    # ---------------------------------------------------------------- tests
    def test_00_installed(self):
        out = self.ui.run_remote("rpm -q libqalculate qalculate-silica", "root")
        self.assertIn("libqalculate-5.9.0", out)
        self.assertIn("qalculate-silica-", out)
        out = self.ui.run_remote("ls /usr/share/qalculate-silica/qalculate/units.xml "
                                 "/usr/share/applications/qalculate-silica.desktop "
                                 f"{APP_BIN}")
        self.assertIn("units.xml", out)
        self.shot("00-start")

    def test_10_basic_operations(self):
        pid = self.pid()
        cases = [("2+3", "5"), ("12×12", "144"), ("100÷8", "12.5"), ("9−15", "−6"),
                 ("(1+2)×(3+4)", "21")]
        for expr, expected in cases:
            self.clear()
            expr_keys = expr.replace("-", "−")
            self.keys(expr_keys)
            self.tap(NUM["="], wait=0.8)
            self.assertEqual(self.last_result(), expected, f"{expr}")
        self.shot("10-basic")
        self.assert_alive(pid)

    def test_20_scientific_keypad(self):
        pid = self.pid()
        self.tap(KEYPAD_TABS["scientific"], wait=0.6)
        self.shot("20-scientific")
        self.clear()
        self.tap(fn_key("scientific", 0, 0, 5))   # sin(
        self.keys("30)=")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), "0.5")  # degrees by default
        self.clear()
        self.tap(fn_key("scientific", 4, 0, 5))   # sqrt(
        self.keys("81)=")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), "9")
        self.assert_alive(pid)

    def test_30_programming_keypad(self):
        pid = self.pid()
        self.tap(KEYPAD_TABS["programming"], wait=0.6)
        self.tap(fn_key("programming", 0, 1, 4))  # HEX
        self.shot("30-programming")
        self.clear()
        self.tap(fn_key("programming", 1, 5, 6))  # F
        self.tap(fn_key("programming", 1, 5, 6))  # F
        self.tap(NUM["+"])
        self.keys("1=")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), "0x100")
        self.tap(fn_key("programming", 0, 0, 4))  # DEC
        self.assert_alive(pid)
        self.tap(KEYPAD_TABS["general"], wait=0.5)

    def test_40_algebra_keypad(self):
        pid = self.pid()
        self.tap(KEYPAD_TABS["algebra"], wait=0.6)
        self.shot("40-algebra")
        self.clear()
        self.tap(fn_key("algebra", 1, 0, 4))      # solve(
        self.keys("2")
        self.tap(fn_key("algebra", 0, 0, 6))      # x
        self.keys("+3")
        self.tap(fn_key("algebra", 2, 3, 4))      # =
        self.keys("7)")
        self.tap(NUM["="], wait=1.0)
        self.assertEqual(self.last_result(), "2")
        self.assert_alive(pid)
        self.tap(KEYPAD_TABS["general"], wait=0.5)

    def test_50_unit_converter(self):
        pid = self.pid()
        self.open_menu("units")
        shot_before = self.shot("50-units")
        self.assertGreater(shot_before.stat().st_size, 20000)
        # Swap From/To units and verify UI changes and stays responsive
        self.tap((256, 336), wait=0.6)
        shot_after = self.shot("51-units-swapped")
        self.assertNotEqual(shot_before.read_bytes(), shot_after.read_bytes())
        self.assert_alive(pid)
        self.go_back()

    def test_60_number_bases(self):
        pid = self.pid()
        self.open_menu("bases")
        shot_before = self.shot("60-bases-empty")
        # Focus value field (y=165 in 512x1136) and enter 255 to verify live base conversions
        self.tap((256, 165), wait=0.5)
        self.ui.text("255")
        time.sleep(0.8)
        shot_after = self.shot("60-bases")
        self.assertNotEqual(shot_before.read_bytes(), shot_after.read_bytes())
        self.assert_alive(pid)
        self.go_back()

    def test_70_history_and_settings(self):
        pid = self.pid()
        self.open_menu("history")
        self.shot("70-history")
        self.go_back()
        self.open_menu("settings")
        self.shot("71-settings")
        self.go_back()
        self.assert_alive(pid)

    def test_99_no_crashes_or_qml_errors(self):
        log = self.ui.run_remote(
            f"journalctl --no-pager --since '{self.t0}' 2>/dev/null | grep -i '{APP_NAME}' || true", "root")
        bad = [l for l in log.splitlines()
               if re.search(r"TypeError|ReferenceError|is not a type|Cannot assign|Segmentation|"
                            r"qml.*(error|warning)|Unable to assign|is not installed", l, re.I)]
        (OUT_DIR / "journal.txt").write_text(log)
        self.assertEqual(bad, [], "\n".join(bad))
        cores = self.ui.run_remote(f"ls /var/cache/core-dumps 2>/dev/null | grep -c {APP_NAME} || true",
                                   "root").strip()
        self.assertIn(cores, ("0", ""))


if __name__ == "__main__":
    unittest.main(verbosity=2)
