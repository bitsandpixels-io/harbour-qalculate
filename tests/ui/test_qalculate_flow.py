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
  5. History, About, and all Settings options (angle unit, precision, format,
     fractions, approximation, output base, and on-screen keyboard mode)
  6. No crashes / QML errors in the journal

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
_OUT_DIR_ENV = os.environ.get("QALC_UI_OUT_DIR", "").strip()
OUT_DIR = Path(_OUT_DIR_ENV) if _OUT_DIR_ENV else ROOT_DIR / "build" / "ui-test"
if not OUT_DIR.is_absolute():
    OUT_DIR = ROOT_DIR / OUT_DIR

# All coordinates are screenshot pixels (512x1136), used with shot=True.
KEYPAD_TABS = {"general": (58, 555), "scientific": (176, 555),
               "programming": (294, 555), "algebra": (415, 555),
               "datetime": (395, 555), "basic": (470, 555)}
BASIC = {
    "C": (64, 643), "+/-": (193, 643), "%": (322, 643), "÷": (451, 643),
    "7": (64, 751), "8": (193, 751), "9": (322, 751), "×": (451, 751),
    "4": (64, 859), "5": (193, 859), "6": (322, 859), "−": (451, 859),
    "1": (64, 967), "2": (193, 967), "3": (322, 967), "+": (451, 967),
    "0": (64, 1075), ".": (193, 1075), "back": (322, 1075), "=": (451, 1075),
}
# Numeric block (always at the bottom of the screen)
NUM = {
    "7": (64, 917), "8": (193, 917), "9": (322, 917), "÷": (451, 917),
    "4": (64, 977), "5": (193, 977), "6": (322, 977), "×": (451, 977),
    "1": (64, 1037), "2": (193, 1037), "3": (322, 1037), "−": (451, 1037),
    "0": (64, 1097), ".": (193, 1097), "=": (322, 1097), "+": (451, 1097),
    "(": (64, 857), ")": (193, 857), "back": (322, 857), "C": (451, 857),
}
PULLEY = {"about": (258, 123), "settings": (258, 176), "history": (258, 229),
          "bases": (258, 282), "units": (258, 335)}
BACK_SWIPE = (75, 550, 375, 550)

# SettingsPage controls (512x1136)
SET_ANGLE_Y = 114
SET_PRECISION_Y = 204
SET_FORMAT_Y = 284
SET_FRACTIONS_Y = 344
SET_APPROX_Y = 404
SET_BASE_Y = 462
SET_KEYBOARD_SWITCH = (200, 535)

# MainPage controls when Engine.keyboardInput is true (toggle, <, >, Clear, =)
MAIN_INPUT_AREA = (350, 380)
MAIN_MODE_TOGGLE = (28, 495)
MAIN_KB_CLEAR = (429, 495)
MAIN_KB_EVAL = (484, 495)


def fn_key(keypad: str, row: int, col: int, cols: int) -> tuple:
    """Position of a key in the fixed 5-row function block."""
    ys = [606, 654, 702, 750, 798]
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
        if os.environ.get("SFDK_UI_AUTO_SETUP", "").lower() in ("1", "true", "yes", "on"):
            cls.ui.ensure_setup()
        cls.ui.wake()
        if os.environ.get("QALC_INSTALL") == "1":
            lib_ver = os.environ.get("LIBQALCULATE_VERSION", "5.13.2").strip() or "5.13.2"
            rpms = sorted(glob.glob(str(ROOT_DIR / "dist" / "i486" / f"harbour-libqalculate-{lib_ver}-*.i486.rpm")))
            rpms = [r for r in rpms if "-devel-" not in r]
            rpms += sorted(glob.glob(str(ROOT_DIR / "qalculate-silica" / "RPMS" / "harbour-qalculate-*.i486.rpm")))
            out = cls.ui.install_rpms(rpms)
            print(out)
        cls.ui.run_remote(f"rm -f {CONF_PATH}")
        cls.t0 = cls.ui.run_remote("date '+%Y-%m-%d %H:%M:%S'", "root").strip()
        cls.launch()

    @classmethod
    def launch(cls, env: Optional[Dict[str, str]] = None):
        pids = cls.ui.launch(wait_s=4.0, env=env)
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

    def read_conf(self) -> Dict[str, str]:
        raw = self.ui.run_remote(f"cat {CONF_PATH} 2>/dev/null || true")
        out: Dict[str, str] = {}
        for line in raw.splitlines():
            if "=" in line and not line.startswith("["):
                k, v = line.split("=", 1)
                out[k.strip()] = v.strip()
        return out

    def history(self) -> List[Dict]:
        val = self.read_conf().get("history", "")
        if not val:
            return []
        if val.startswith('"@ByteArray(') or val.startswith("@ByteArray("):
            val = val[val.index("(") + 1: val.rindex(")")]
        val = val.strip('"').replace('\\"', '"').replace("\\\\", "\\")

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
        time.sleep(1.2)

    def pick_combo(self, combo_y: int, item_index: int):
        self.tap((256, combo_y), wait=0.6)
        self.tap((256, combo_y + 60 + item_index * 58), wait=0.5)

    def select_keypad(self, name: str):
        if name in ("datetime", "basic"):
            self.ui.swipe(440, 555, 40, 555, duration_ms=350, shot=True)
            time.sleep(0.4)
        elif name == "general":
            self.ui.swipe(80, 555, 460, 555, duration_ms=350, shot=True)
            time.sleep(0.25)
            self.ui.swipe(80, 555, 460, 555, duration_ms=350, shot=True)
            time.sleep(0.4)
        self.tap(KEYPAD_TABS[name], wait=0.6)

    def clear(self):
        self.tap(NUM["C"])

    def assert_alive(self, pid_before: str):
        self.assertTrue(self.pid(), "application is not running")
        self.assertEqual(pid_before, self.pid(), "application restarted (crash?)")

    # ---------------------------------------------------------------- tests
    def test_00_installed(self):
        out = self.ui.run_remote("rpm -q harbour-libqalculate harbour-qalculate", "root")
        self.assertIn("harbour-libqalculate-5.13.2", out)
        self.assertIn("harbour-qalculate-", out)
        out = self.ui.run_remote("ls /usr/share/harbour-qalculate/qalculate/units.xml "
                                 "/usr/share/applications/harbour-qalculate.desktop "
                                 f"{APP_BIN}")
        self.assertIn("units.xml", out)
        self.shot("00-start")

    def test_10_basic_operations(self):
        pid = self.pid()
        cases = [("2+3", "5"), ("12×12", "144"), ("100÷8", "12.5"), ("9−15", "−6"),
                 ("(1+2)×(3+4)", "21")]
        for expr, expected in cases:
            self.clear()
            self.keys(expr.replace("-", "−"))
            self.tap(NUM["="], wait=0.8)
            self.assertEqual(self.last_result(), expected, f"{expr}")
        # Verify ans key and backspace key
        self.clear()
        self.tap(fn_key("general", 1, 3, 4))  # ans (21)
        self.keys("+99=")
        time.sleep(0.6)
        self.assertEqual(self.last_result(), "120")
        self.clear()
        self.keys("123")
        self.tap(NUM["back"])
        self.tap(NUM["="], wait=0.6)
        self.assertEqual(self.last_result(), "12")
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
        self.assertEqual(self.last_result(), "0.5")
        self.clear()
        self.tap(fn_key("scientific", 4, 0, 5))   # sqrt(
        self.keys("81)=")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), "9")
        self.clear()
        self.keys("5")
        self.tap(fn_key("scientific", 2, 3, 5))   # n!
        self.tap(NUM["="], wait=0.8)
        self.assertEqual(self.last_result(), "120")
        self.assert_alive(pid)

    def test_30_programming_keypad(self):
        pid = self.pid()
        self.select_keypad("programming")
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
        self.select_keypad("general")

    def test_40_algebra_keypad(self):
        pid = self.pid()
        self.select_keypad("algebra")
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
        self.select_keypad("general")

    def test_45_datetime_keypad(self):
        pid = self.pid()
        self.select_keypad("datetime")
        self.shot("45-datetime")
        # date(2026, 12, 27)
        self.clear()
        self.tap(fn_key("datetime", 1, 0, 5))     # date(
        self.keys("2026")
        self.tap(fn_key("datetime", 4, 3, 5))     # ,
        self.keys("12")
        self.tap(fn_key("datetime", 4, 3, 5))     # ,
        self.keys("27)=")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), '"2026-12-27"')
        # days("2026-01-01", "2026-12-31")
        self.clear()
        self.tap(fn_key("datetime", 1, 1, 5))     # days(
        self.tap(fn_key("datetime", 4, 0, 5))     # "
        self.keys("2026")
        self.tap(fn_key("datetime", 4, 2, 5))     # -
        self.keys("01")
        self.tap(fn_key("datetime", 4, 2, 5))     # -
        self.keys("01")
        self.tap(fn_key("datetime", 4, 0, 5))     # "
        self.tap(fn_key("datetime", 4, 3, 5))     # ,
        self.tap(fn_key("datetime", 4, 0, 5))     # "
        self.keys("2026")
        self.tap(fn_key("datetime", 4, 2, 5))     # -
        self.keys("12")
        self.tap(fn_key("datetime", 4, 2, 5))     # -
        self.keys("31")
        self.tap(fn_key("datetime", 4, 0, 5))     # "
        self.keys(")=")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), "364")
        self.assert_alive(pid)
        self.select_keypad("general")

    def test_48_basic_keypad(self):
        pid = self.pid()
        self.select_keypad("basic")
        self.shot("48-basic")

        def basic_tap(seq):
            for key in seq:
                self.tap(BASIC[key], wait=0.35)

        # +/- sign change + addition: -15 + 20 = 5
        self.tap(BASIC["C"], wait=0.3)
        basic_tap(["1", "5", "+/-", "+", "2", "0"])
        self.tap(BASIC["="], wait=0.8)
        self.assertEqual(self.last_result(), "5")

        # Toggling +/- twice cancels out: 15 -> -15 -> 15 + 5 = 20
        self.tap(BASIC["C"], wait=0.3)
        basic_tap(["1", "5", "+/-", "+/-", "+", "5"])
        self.tap(BASIC["="], wait=0.8)
        self.assertEqual(self.last_result(), "20")

        # Percentage: 200 * 15% = 30
        self.tap(BASIC["C"], wait=0.3)
        basic_tap(["2", "0", "0", "×", "1", "5", "%"])
        self.tap(BASIC["="], wait=0.8)
        self.assertEqual(self.last_result(), "30")

        # Division, subtraction, decimal, and backspace
        self.tap(BASIC["C"], wait=0.3)
        basic_tap(["9", "0", "÷", "3", "−", "5", ".", "5", "back"])
        self.tap(BASIC["="], wait=0.8)
        self.assertEqual(self.last_result(), "25")

        self.tap(BASIC["C"], wait=0.3)
        self.assert_alive(pid)
        self.select_keypad("general")

    def test_50_unit_converter(self):
        pid = self.pid()
        self.open_menu("units")
        shot_before = self.shot("50-units")
        self.assertGreater(shot_before.stat().st_size, 20000)
        # Swap From/To units and verify UI updates
        self.tap((256, 336), wait=0.6)
        shot_after = self.shot("51-units-swapped")
        self.assertNotEqual(shot_before.read_bytes(), shot_after.read_bytes())
        self.assert_alive(pid)
        self.go_back()

    def test_60_number_bases(self):
        pid = self.pid()
        self.open_menu("bases")
        shot_before = self.shot("60-bases-empty")
        # Focus value field and enter 255 to verify live base conversions
        self.tap((256, 165), wait=0.5)
        self.ui.text("255")
        time.sleep(0.8)
        shot_after = self.shot("60-bases")
        self.assertNotEqual(shot_before.read_bytes(), shot_after.read_bytes())
        self.assert_alive(pid)
        self.go_back()

    def test_70_history_and_about(self):
        pid = self.pid()
        self.open_menu("history")
        self.shot("70-history")
        # Tap top history entry to recall it onto MainPage
        self.tap((256, 130), wait=1.0)
        self.open_menu("about")
        self.shot("72-about")
        self.go_back()
        self.assert_alive(pid)

    def test_75_settings_options(self):
        pid = self.pid()
        self.open_menu("settings")
        self.shot("71-settings")

        # 1. Angle unit -> Radians (1)
        self.pick_combo(SET_ANGLE_Y, 1)
        self.assertEqual(self.read_conf().get("angleUnit"), "1")

        # 2. Precision slider -> swipe right to increase from 16
        self.ui.swipe(135, SET_PRECISION_Y, 310, SET_PRECISION_Y, duration_ms=300, shot=True)
        time.sleep(0.6)
        prec = int(self.read_conf().get("precision", "16"))
        self.assertGreater(prec, 20)

        # 3. Number format -> Scientific (1)
        self.pick_combo(SET_FORMAT_Y, 1)
        self.assertEqual(self.read_conf().get("notation"), "1")

        # 4. Fractions -> Fraction (2)
        self.pick_combo(SET_FRACTIONS_Y, 2)
        self.assertEqual(self.read_conf().get("fractions"), "2")

        # 5. Approximation -> Exact (0)
        self.pick_combo(SET_APPROX_Y, 0)
        self.assertEqual(self.read_conf().get("approximation"), "0")

        # 6. Output base -> Hexadecimal (16, index 3)
        self.pick_combo(SET_BASE_Y, 3)
        self.assertEqual(self.read_conf().get("outputBase"), "16")

        self.shot("75-settings-modified")
        self.go_back()

        # Verify modified settings affect MainPage evaluation:
        # 255 in Hexadecimal outputBase=16 -> 0xFF
        self.clear()
        self.keys("255=")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), "0xFF")

        # Restore defaults via SettingsPage so subsequent tests run with standard settings
        self.open_menu("settings")
        self.pick_combo(SET_ANGLE_Y, 0)       # Degrees
        self.ui.swipe(310, SET_PRECISION_Y, 135, SET_PRECISION_Y, duration_ms=300, shot=True)
        time.sleep(0.4)
        self.pick_combo(SET_FORMAT_Y, 0)      # Automatic
        self.pick_combo(SET_FRACTIONS_Y, 0)   # Decimal
        self.pick_combo(SET_APPROX_Y, 1)      # Try exact
        self.pick_combo(SET_BASE_Y, 2)        # Decimal (10)
        self.assertEqual(self.read_conf().get("angleUnit"), "0")
        self.assertEqual(self.read_conf().get("outputBase"), "10")
        self.go_back()
        self.assert_alive(pid)

    def test_80_onscreen_keyboard(self):
        pid = self.pid()
        self.tap(KEYPAD_TABS["general"], wait=0.4)
        shot_keypad = self.shot("80-keypad-mode")

        # Enable "Use on-screen keyboard" in Settings
        self.open_menu("settings")
        self.tap(SET_KEYBOARD_SWITCH, wait=0.6)
        self.assertEqual(self.read_conf().get("keyboardInput"), "true")
        self.go_back()

        # Keypad should now be hidden on MainPage
        shot_kb = self.shot("81-keyboard-mode")
        self.assertNotEqual(shot_keypad.read_bytes(), shot_kb.read_bytes())

        # Enter expression via keyboard and submit with Enter key
        self.tap(MAIN_INPUT_AREA, wait=0.4)
        self.ui.key("ctrl+a")
        self.ui.key("backspace")
        self.ui.text("12*12")
        time.sleep(0.4)
        self.ui.key("enter")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), "144")

        # Use the quick Clear button and quick "=" button in keyboard mode
        self.tap(MAIN_KB_CLEAR, wait=0.4)
        self.tap(MAIN_INPUT_AREA, wait=0.3)
        self.ui.text("9+16")
        time.sleep(0.4)
        self.tap(MAIN_KB_EVAL, wait=0.8)
        self.shot("82-keyboard-evaluated")
        self.assertEqual(self.last_result(), "25")

        # Disable "Use on-screen keyboard" via the Settings switch and verify keypad returns
        self.open_menu("settings")
        self.tap(SET_KEYBOARD_SWITCH, wait=0.6)
        self.assertEqual(self.read_conf().get("keyboardInput"), "false")
        self.go_back()

        # Quick-toggle button on MainPage: Keypad -> Keyboard -> Keypad
        self.tap(MAIN_MODE_TOGGLE, wait=0.6)
        self.assertEqual(self.read_conf().get("keyboardInput"), "true")
        self.shot("83-quick-toggle-keyboard")
        self.tap(MAIN_MODE_TOGGLE, wait=0.6)
        self.assertEqual(self.read_conf().get("keyboardInput"), "false")
        self.shot("84-quick-toggle-keypad")

        self.clear()
        self.keys("4+5=")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), "9")
        self.assert_alive(pid)

    def test_90_offline_no_internet(self):
        # Relaunch the app with no internet access (offline network + unreachable proxy)
        self.launch(env={
            "QALC_OFFLINE": "1",
            "all_proxy": "http://127.0.0.1:1",
            "https_proxy": "http://127.0.0.1:1",
        })
        pid = self.pid()

        # 1. Online currency rate update must be disabled in Unit converter
        self.open_menu("units")
        shot_units_before = self.shot("90-offline-units")
        self.ui.swipe(256, 60, 256, 420, duration_ms=500, shot=True)
        time.sleep(0.8)
        self.shot("91-offline-units-menu")
        # Tap the disabled "Update exchange rates (offline)" pulley item; menu remains open/no crash
        self.tap((256, 290), wait=0.8)
        # Close pulley menu if still open and verify offline unit conversion & swap still work
        self.ui.swipe(256, 420, 256, 120, duration_ms=300, shot=True)
        time.sleep(0.5)
        self.tap((256, 336), wait=0.6)  # swap m <-> ft
        shot_units_after = self.shot("92-offline-units-swapped")
        self.assertNotEqual(shot_units_before.read_bytes(), shot_units_after.read_bytes())
        self.assert_alive(pid)
        self.go_back()

        # 2. General, Scientific, Date & time, and Number bases all still work offline
        self.select_keypad("general")
        self.clear()
        self.keys("6×7=")
        time.sleep(0.6)
        self.assertEqual(self.last_result(), "42")

        self.select_keypad("scientific")
        self.clear()
        self.tap(fn_key("scientific", 0, 0, 5))   # sin(
        self.keys("30)=")
        time.sleep(0.6)
        self.assertEqual(self.last_result(), "0.5")

        self.select_keypad("datetime")
        self.clear()
        self.tap(fn_key("datetime", 1, 0, 5))     # date(
        self.keys("2026")
        self.tap(fn_key("datetime", 4, 3, 5))     # ,
        self.keys("12")
        self.tap(fn_key("datetime", 4, 3, 5))     # ,
        self.keys("27)=")
        time.sleep(0.6)
        self.assertEqual(self.last_result(), '"2026-12-27"')
        self.select_keypad("general")

        self.open_menu("bases")
        self.tap((256, 165), wait=0.4)
        self.ui.text("255")
        time.sleep(0.6)
        self.shot("93-offline-bases")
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
