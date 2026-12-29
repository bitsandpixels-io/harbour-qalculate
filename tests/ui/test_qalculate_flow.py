#!/usr/bin/env python3
"""Automated E2E UI tests for harbour-qalculate on the SFDK emulator.

Supports any SFDK device model / resolution (phones and 4:3 tablets) by
computing tap coordinates dynamically from live emulator geometry and
Sailfish.Silica Theme metrics.

Usage:
  ./scripts/sfdk-test-ui.sh --setup           # first run (installs input daemon)
  QALC_INSTALL=1 ./scripts/sfdk-test-ui.sh    # (re)install RPMs before testing
  ./scripts/sfdk-test-ui-matrix.sh            # run across Xperia + 4:3 models
"""

import glob
import json
import os
import re
import sys
import time
import unittest
from pathlib import Path
from typing import Dict, List, Optional, Tuple

ROOT_DIR = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT_DIR / "scripts"))

from sfdk_ui import APP_BIN, APP_NAME, EmulatorUI  # noqa: E402

CONF_PATH = f"/home/defaultuser/.config/org.qalculate/{APP_NAME}/{APP_NAME}.conf"
_OUT_DIR_ENV = os.environ.get("QALC_UI_OUT_DIR", "").strip()
OUT_DIR = Path(_OUT_DIR_ENV) if _OUT_DIR_ENV else ROOT_DIR / "build" / "ui-test"
if not OUT_DIR.is_absolute():
    OUT_DIR = ROOT_DIR / OUT_DIR


class UILayout:
    """Device-pixel (0..W, 0..H) coordinates derived from live Screen + Theme."""

    def __init__(self, geom: Dict[str, int], theme: Dict[str, float]):
        self.w = float(geom["width"])
        self.h = float(geom["height"])
        self.t = theme

        xs = theme["itemSizeExtraSmall"]
        sm = theme["itemSizeSmall"]
        md = theme["itemSizeMedium"]
        lg = theme["itemSizeLarge"]
        pad_s = theme["paddingSmall"]
        pad_m = theme["paddingMedium"]
        size_cat = int(theme.get("sizeCategory", 1))

        # Responsive split layout:
        # - Portrait (H >= W): bottom fraction = Engine.keypadSplit (45%), operations pane top (55%)
        # - Landscape (W > H): right fraction = Engine.keypadSplit (45%), operations pane left (55%)
        split = float(os.environ.get("QALC_KEYPAD_SPLIT", "0.45"))
        is_landscape = self.w > self.h
        if is_landscape:
            keypad_w = float(round(self.w * split))
            ops_w = self.w - keypad_w
            ops_h = self.h
            keypad_x = ops_w
            keypad_y = pad_s
            keypad_actual_w = keypad_w
            keypad_actual_h = max(160.0, self.h - pad_s - pad_m)
        else:
            keypad_area_h = float(round(self.h * split))
            ops_w = self.w
            ops_h = self.h - keypad_area_h
            keypad_x = 0.0
            keypad_y = ops_h
            keypad_actual_w = self.w
            keypad_actual_h = max(160.0, keypad_area_h - pad_m)

        tab_h = min(xs, max(sm * 0.55, keypad_actual_h * 0.115))
        body_h = max(100.0, keypad_actual_h - tab_h - pad_s)
        unit_h = max(12.0, (body_h - pad_s) / 9.0)
        fn_row_h = unit_h * 0.8
        num_row_h = unit_h
        basic_row_h = body_h / 5.0
        rpn_row_h = body_h / 6.0

        def col_x(col: int, cols: int) -> float:
            return keypad_x + keypad_actual_w * (col + 0.5) / cols

        def fn_y(row: int) -> float:
            return keypad_y + tab_h + pad_s + (row + 0.5) * fn_row_h

        def num_y(row: int) -> float:
            return keypad_y + tab_h + pad_s + 5.0 * fn_row_h + pad_s + (row + 0.5) * num_row_h

        def basic_y(row: int) -> float:
            return keypad_y + tab_h + pad_s + (row + 0.5) * basic_row_h

        def rpn_y(row: int) -> float:
            return keypad_y + tab_h + pad_s + (row + 0.5) * rpn_row_h

        self._fn_y = fn_y
        self.tab_y = keypad_y + 0.5 * tab_h
        tab_w = keypad_actual_w / 4.35
        self.tabs = {
            "general": (keypad_x + 0.5 * tab_w, self.tab_y),
            "scientific": (keypad_x + 1.5 * tab_w, self.tab_y),
            "programming": (keypad_x + 2.5 * tab_w, self.tab_y),
            "algebra": (keypad_x + 3.5 * tab_w, self.tab_y),
            "datetime": (keypad_x + keypad_actual_w - 2.5 * tab_w, self.tab_y),
            "basic": (keypad_x + keypad_actual_w - 1.5 * tab_w, self.tab_y),
            "rpn": (keypad_x + keypad_actual_w - 0.5 * tab_w, self.tab_y),
        }
        self.tab_swipe_left = (keypad_x + keypad_actual_w * 0.86, self.tab_y,
                               keypad_x + keypad_actual_w * 0.08, self.tab_y)
        self.tab_swipe_right = (keypad_x + keypad_actual_w * 0.16, self.tab_y,
                                keypad_x + keypad_actual_w * 0.90, self.tab_y)

        self.num = {
            "(": (col_x(0, 4), num_y(0)), ")": (col_x(1, 4), num_y(0)),
            "back": (col_x(2, 4), num_y(0)), "C": (col_x(3, 4), num_y(0)),
            "7": (col_x(0, 4), num_y(1)), "8": (col_x(1, 4), num_y(1)),
            "9": (col_x(2, 4), num_y(1)), "÷": (col_x(3, 4), num_y(1)),
            "4": (col_x(0, 4), num_y(2)), "5": (col_x(1, 4), num_y(2)),
            "6": (col_x(2, 4), num_y(2)), "×": (col_x(3, 4), num_y(2)),
            "1": (col_x(0, 4), num_y(3)), "2": (col_x(1, 4), num_y(3)),
            "3": (col_x(2, 4), num_y(3)), "−": (col_x(3, 4), num_y(3)),
            "0": (col_x(0, 4), num_y(4)), ".": (col_x(1, 4), num_y(4)),
            "=": (col_x(2, 4), num_y(4)), "+": (col_x(3, 4), num_y(4)),
        }
        self.basic = {
            "C": (col_x(0, 4), basic_y(0)), "+/-": (col_x(1, 4), basic_y(0)),
            "%": (col_x(2, 4), basic_y(0)), "÷": (col_x(3, 4), basic_y(0)),
            "7": (col_x(0, 4), basic_y(1)), "8": (col_x(1, 4), basic_y(1)),
            "9": (col_x(2, 4), basic_y(1)), "×": (col_x(3, 4), basic_y(1)),
            "4": (col_x(0, 4), basic_y(2)), "5": (col_x(1, 4), basic_y(2)),
            "6": (col_x(2, 4), basic_y(2)), "−": (col_x(3, 4), basic_y(2)),
            "1": (col_x(0, 4), basic_y(3)), "2": (col_x(1, 4), basic_y(3)),
            "3": (col_x(2, 4), basic_y(3)), "+": (col_x(3, 4), basic_y(3)),
            "0": (col_x(0, 4), basic_y(4)), ".": (col_x(1, 4), basic_y(4)),
            "back": (col_x(2, 4), basic_y(4)), "=": (col_x(3, 4), basic_y(4)),
        }
        self.rpn = {
            "SWAP": (col_x(0, 5), rpn_y(0)), "DUP": (col_x(1, 5), rpn_y(0)),
            "DROP": (col_x(2, 5), rpn_y(0)), "+/-": (col_x(3, 5), rpn_y(0)),
            "EXP": (col_x(4, 5), rpn_y(0)),
            "(": (col_x(0, 4), rpn_y(1)), ")": (col_x(1, 4), rpn_y(1)),
            "back": (col_x(2, 4), rpn_y(1)), "C": (col_x(3, 4), rpn_y(1)),
            "7": (col_x(0, 4), rpn_y(2)), "8": (col_x(1, 4), rpn_y(2)),
            "9": (col_x(2, 4), rpn_y(2)), "÷": (col_x(3, 4), rpn_y(2)),
            "4": (col_x(0, 4), rpn_y(3)), "5": (col_x(1, 4), rpn_y(3)),
            "6": (col_x(2, 4), rpn_y(3)), "×": (col_x(3, 4), rpn_y(3)),
            "1": (col_x(0, 4), rpn_y(4)), "2": (col_x(1, 4), rpn_y(4)),
            "3": (col_x(2, 4), rpn_y(4)), "−": (col_x(3, 4), rpn_y(4)),
            "0": (col_x(0, 4), rpn_y(5)), ".": (col_x(1, 4), rpn_y(5)),
            "ENT": (col_x(2, 4), rpn_y(5)), "+": (col_x(3, 4), rpn_y(5)),
        }

        row_scale_h = min(lg, max(sm * 0.78, ops_h * 0.145))
        toolbar_h = min(xs, max(sm * 0.62, ops_h * 0.105))
        panel_top = sm * 0.85
        panel_bottom = ops_h - toolbar_h - 2.0 * row_scale_h - pad_s * 0.5
        panel_h = max(120.0, panel_bottom - panel_top)
        side_col_w = min(sm * 0.92, max(xs * 0.62, ops_w * 0.13))
        op_btn_h = max(xs * 0.30, (panel_h - pad_s) / 9.2)
        act_btn_h = max(xs * 0.35, panel_h / 8.0)
        left_x = pad_s + 0.5 * side_col_w
        right_x = ops_w - pad_s - 0.5 * side_col_w
        self.rpn_side_ops = {
            op: (left_x, panel_top + (idx + 0.5) * op_btn_h + (0.6 * pad_s if idx >= 5 else 0.0))
            for idx, op in enumerate(("add", "sub", "mul", "div", "pow", "neg", "inv", "sqrt", "sum"))
        }
        self.rpn_side_acts = {
            act: (right_x, panel_top + (idx + 0.5) * act_btn_h)
            for idx, act in enumerate(("up", "down", "swap", "dup", "undo", "delete", "edit", "clear"))
        }
        toolbar_y = ops_h - 0.5 * toolbar_h
        input_y = ops_h - toolbar_h - 1.5 * row_scale_h
        self.main_input_area = (ops_w * 0.68, input_y)
        self.main_mode_toggle = (0.5 * sm, toolbar_y)
        self.main_kb_clear = (self.w - 1.5 * sm, toolbar_y)
        self.main_kb_eval = (self.w - 0.5 * sm, toolbar_y)

        # PullDownMenu (6 items on MainPage); top offset = cutoutTop + topMargin(sm)
        menu_item_h = sm if size_cat >= 2 else xs
        cutout_top = 0.0 if is_landscape else theme.get("cutoutTop", 0.0)
        menu_start_y = cutout_top + sm + 0.5 * menu_item_h
        self.pulley = {
            name: (self.w * 0.5, menu_start_y + i * menu_item_h)
            for i, name in enumerate(("about", "settings", "resize", "history", "bases", "units"))
        }
        self.pulley_swipe = (ops_w * 0.5, sm * 0.68, ops_w * 0.5, min(self.h * 0.85, sm * 0.68 + self.h * 0.50))
        # Swipe wide across empty lower body (0.08*W -> 0.90*W at 0.80*H) to reliably pop PageStack
        self.back_swipe = (self.w * 0.08, self.h * 0.80, self.w * 0.90, self.h * 0.80)

        # Store keypad bounds for fn_key() in both portrait and landscape
        self.keypad_x = keypad_x
        self.keypad_actual_w = keypad_actual_w

        # SettingsPage controls
        self.set_angle_y = lg + 0.5 * sm
        self.set_precision_y = lg + sm + 0.45 * md
        self.set_format_y = self.set_angle_y + sm + md + 3.5 * pad_m
        self.set_fractions_y = self.set_format_y + sm
        self.set_approx_y = self.set_fractions_y + sm
        self.set_base_y = self.set_approx_y + sm
        self.set_keyboard_switch = (self.w * 0.40, self.set_base_y + 0.5 * sm + 0.5 * md)
        self.set_modes_button = (self.w * 0.40, self.set_base_y + 0.5 * sm + md + 0.5 * sm)
        self.set_rpn_mode_switch = (self.w * 0.40, lg + 6.5 * sm)
        self.combo_step = sm

        # Sub-page controls
        self.units_swap = (self.w * 0.5, lg + sm + md + 2 * pad_m + 1.5 * sm)
        self.units_menu_swipe = (self.w * 0.5, self.h * 0.055, self.w * 0.5, self.h * 0.37)
        self.units_menu_item = (self.w * 0.5, self.h * 0.255)
        self.units_menu_close = (self.w * 0.5, self.h * 0.37, self.w * 0.5, self.h * 0.11)
        self.bases_field = (self.w * 0.5, lg + 1.5 * sm)
        self.history_first = (self.w * 0.5, lg + 0.5 * md)
        self.sailjail_allow = (self.w * 0.75, self.h * 0.31)

    def fn_key(self, row: int, col: int, cols: int) -> Tuple[float, float]:
        return (self.keypad_x + self.keypad_actual_w * (col + 0.5) / cols, self._fn_y(row))


class QalculateUITest(unittest.TestCase):
    ui: EmulatorUI
    layout: UILayout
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
            if APP_NAME == "harbour-qalculate-static":
                rpms = sorted(glob.glob(str(
                    ROOT_DIR / "harbour-qalculate-static" / "RPMS" / "harbour-qalculate-static-[0-9]*.i486.rpm"
                )))
                assert rpms, "No harbour-qalculate-static i486 RPM found in harbour-qalculate-static/RPMS/"
            else:
                lib_ver = os.environ.get("LIBQALCULATE_VERSION", "5.13.2").strip() or "5.13.2"
                rpms = sorted(glob.glob(str(ROOT_DIR / "dist" / "i486" / f"harbour-libqalculate-{lib_ver}-*.i486.rpm")))
                rpms = [r for r in rpms if "-devel-" not in r]
                rpms += sorted(glob.glob(str(ROOT_DIR / "qalculate-silica" / "RPMS" / "harbour-qalculate-[0-9]*.i486.rpm")))
            out = cls.ui.install_rpms(rpms)
            print(out)
        geom = cls.ui.geometry()
        theme = cls.ui.theme_metrics()
        cls.layout = UILayout(geom, theme)
        (OUT_DIR / "device_info.json").write_text(
            json.dumps({"geometry": geom, "theme": theme}, indent=2)
        )
        cls.ui.run_remote(f"rm -f {CONF_PATH}")
        cls.t0 = cls.ui.run_remote("date '+%Y-%m-%d %H:%M:%S'", "root").strip()
        cls.launch()

    @classmethod
    def launch(cls, env: Optional[Dict[str, str]] = None):
        pids = cls.ui.launch(wait_s=4.0, env=env)
        if not pids:
            # First start under Sailjail asks for the Internet permission.
            cls.ui.click(*cls.layout.sailjail_allow)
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
        self.ui.click(xy[0], xy[1], duration_ms=90)
        time.sleep(wait)

    def keys(self, text: str):
        for ch in text:
            self.tap(self.layout.num[ch], wait=0.40)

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

    def rpn_stack(self) -> List[str]:
        val = self.read_conf().get("rpnStack", "")
        if not val:
            return []
        if val.startswith('"@ByteArray(') or val.startswith("@ByteArray("):
            val = val[val.index("(") + 1: val.rindex(")")]
        val = val.strip('"').replace('\\"', '"').replace("\\\\", "\\")
        try:
            return json.loads(val)
        except ValueError:
            return []

    def open_menu(self, entry: str):
        self.ui.swipe(*self.layout.pulley_swipe, duration_ms=600)
        time.sleep(1.0)
        self.tap(self.layout.pulley[entry], wait=1.5)

    def go_back(self):
        self.ui.swipe(*self.layout.back_swipe, duration_ms=220, steps=18)
        time.sleep(1.5)

    def pick_combo(self, combo_y: float, item_index: int):
        cx = self.layout.w * 0.5
        self.tap((cx, combo_y), wait=0.6)
        self.tap((cx, combo_y + (item_index + 1) * self.layout.combo_step), wait=0.7)

    def select_keypad(self, name: str):
        if name in ("datetime", "basic", "rpn"):
            self.ui.swipe(*self.layout.tab_swipe_left, duration_ms=350)
            time.sleep(0.25)
            self.ui.swipe(*self.layout.tab_swipe_left, duration_ms=350)
            time.sleep(0.4)
        elif name == "general":
            self.ui.swipe(*self.layout.tab_swipe_right, duration_ms=350)
            time.sleep(0.25)
            self.ui.swipe(*self.layout.tab_swipe_right, duration_ms=350)
            time.sleep(0.4)
        self.tap(self.layout.tabs[name], wait=0.6)

    def clear(self):
        self.tap(self.layout.num["C"])

    def assert_alive(self, pid_before: str):
        self.assertTrue(self.pid(), "application is not running")
        self.assertEqual(pid_before, self.pid(), "application restarted (crash?)")

    # ---------------------------------------------------------------- tests
    def test_00_installed(self):
        if APP_NAME == "harbour-qalculate-static":
            out = self.ui.run_remote(f"rpm -q {APP_NAME}", "root")
            self.assertIn(f"{APP_NAME}-", out)
            deps = self.ui.run_remote(f"rpm -qR {APP_NAME}", "root")
            self.assertNotIn("libqalculate", deps)
            self.assertNotIn("libgmp", deps)
            self.assertNotIn("libmpfr", deps)
        else:
            out = self.ui.run_remote("rpm -q harbour-libqalculate harbour-qalculate", "root")
            self.assertIn("harbour-libqalculate-5.13.2", out)
            self.assertIn("harbour-qalculate-", out)
        out = self.ui.run_remote(f"ls /usr/share/{APP_NAME}/qalculate/units.xml "
                                 f"/usr/share/applications/{APP_NAME}.desktop "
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
            self.tap(self.layout.num["="], wait=0.8)
            self.assertEqual(self.last_result(), expected, f"{expr}")
        # Verify ans key and backspace key
        self.clear()
        self.tap(self.layout.fn_key(1, 3, 4))  # ans (21)
        self.keys("+99=")
        time.sleep(0.6)
        self.assertEqual(self.last_result(), "120")
        self.clear()
        self.keys("123")
        self.tap(self.layout.num["back"])
        self.tap(self.layout.num["="], wait=0.6)
        self.assertEqual(self.last_result(), "12")
        self.shot("10-basic")
        self.assert_alive(pid)

    def test_20_scientific_keypad(self):
        pid = self.pid()
        self.tap(self.layout.tabs["scientific"], wait=0.6)
        self.shot("20-scientific")
        self.clear()
        self.tap(self.layout.fn_key(0, 0, 5))   # sin(
        self.keys("30)=")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), "0.5")
        self.clear()
        self.tap(self.layout.fn_key(4, 0, 5))   # sqrt(
        self.keys("81)=")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), "9")
        self.clear()
        self.keys("5")
        self.tap(self.layout.fn_key(2, 3, 5))   # n!
        self.tap(self.layout.num["="], wait=0.8)
        self.assertEqual(self.last_result(), "120")
        self.assert_alive(pid)

    def test_30_programming_keypad(self):
        pid = self.pid()
        self.select_keypad("programming")
        self.tap(self.layout.fn_key(0, 1, 4))  # HEX
        self.shot("30-programming")
        self.clear()
        self.tap(self.layout.fn_key(1, 5, 6))  # F
        self.tap(self.layout.fn_key(1, 5, 6))  # F
        self.tap(self.layout.num["+"])
        self.keys("1=")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), "0x100")
        self.tap(self.layout.fn_key(0, 0, 4))  # DEC
        self.assert_alive(pid)
        self.select_keypad("general")

    def test_40_algebra_keypad(self):
        pid = self.pid()
        self.select_keypad("algebra")
        self.shot("40-algebra")
        self.clear()
        self.tap(self.layout.fn_key(1, 0, 4))      # solve(
        self.keys("2")
        self.tap(self.layout.fn_key(0, 0, 6))      # x
        self.keys("+3")
        self.tap(self.layout.fn_key(2, 3, 4))      # =
        self.keys("7)")
        self.tap(self.layout.num["="], wait=1.0)
        self.assertEqual(self.last_result(), "2")
        self.assert_alive(pid)
        self.select_keypad("general")

    def test_45_datetime_keypad(self):
        pid = self.pid()
        self.select_keypad("datetime")
        self.shot("45-datetime")
        # date(2026, 12, 27)
        self.clear()
        self.tap(self.layout.fn_key(1, 0, 5))     # date(
        self.keys("2026")
        self.tap(self.layout.fn_key(4, 3, 5))     # ,
        self.keys("12")
        self.tap(self.layout.fn_key(4, 3, 5))     # ,
        self.keys("27)=")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), '"2026-12-27"')
        # days("2026-01-01", "2026-12-31")
        self.clear()
        self.tap(self.layout.fn_key(1, 1, 5))     # days(
        self.tap(self.layout.fn_key(4, 0, 5))     # "
        self.keys("2026")
        self.tap(self.layout.fn_key(4, 2, 5))     # -
        self.keys("01")
        self.tap(self.layout.fn_key(4, 2, 5))     # -
        self.keys("01")
        self.tap(self.layout.fn_key(4, 0, 5))     # "
        self.tap(self.layout.fn_key(4, 3, 5))     # ,
        self.tap(self.layout.fn_key(4, 0, 5))     # "
        self.keys("2026")
        self.tap(self.layout.fn_key(4, 2, 5))     # -
        self.keys("12")
        self.tap(self.layout.fn_key(4, 2, 5))     # -
        self.keys("31")
        self.tap(self.layout.fn_key(4, 0, 5))     # "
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
                self.tap(self.layout.basic[key], wait=0.35)

        # +/- sign change + addition: -15 + 20 = 5
        self.tap(self.layout.basic["C"], wait=0.3)
        basic_tap(["1", "5", "+/-", "+", "2", "0"])
        self.tap(self.layout.basic["="], wait=0.8)
        self.assertEqual(self.last_result(), "5")

        # Toggling +/- twice cancels out: 15 -> -15 -> 15 + 5 = 20
        self.tap(self.layout.basic["C"], wait=0.3)
        basic_tap(["1", "5", "+/-", "+/-", "+", "5"])
        self.tap(self.layout.basic["="], wait=0.8)
        self.assertEqual(self.last_result(), "20")

        # Percentage: 200 * 15% = 30
        self.tap(self.layout.basic["C"], wait=0.3)
        basic_tap(["2", "0", "0", "×", "1", "5", "%"])
        self.tap(self.layout.basic["="], wait=0.8)
        self.assertEqual(self.last_result(), "30")

        # Division, subtraction, decimal, and backspace
        self.tap(self.layout.basic["C"], wait=0.3)
        basic_tap(["9", "0", "÷", "3", "−", "5", ".", "5", "back"])
        self.tap(self.layout.basic["="], wait=0.8)
        self.assertEqual(self.last_result(), "25")

        self.tap(self.layout.basic["C"], wait=0.3)
        self.assert_alive(pid)
        self.select_keypad("general")

    def test_49_rpn_keypad(self):
        pid = self.pid()
        self.select_keypad("rpn")

        def rpn_tap(seq):
            for key in seq:
                self.tap(self.layout.rpn[key], wait=0.38)

        # Build stack: 5, 2, 3, then compute (2 * 3) = 6 -> 5 + 6 = 11 -> DUP -> [11, 11]
        rpn_tap(["5", "ENT", "2", "ENT", "3", "ENT"])
        self.assertEqual(self.rpn_stack(), ["5", "2", "3"])

        rpn_tap(["×", "+"])
        self.assertEqual(self.rpn_stack(), ["11"])

        # Push 9, apply sqrt -> [11, 3], then side-panel sum -> [14]
        rpn_tap(["9", "ENT"])
        self.shot("49-rpn")
        self.tap(self.layout.rpn_side_ops["sqrt"], wait=0.5)
        self.assertEqual(self.rpn_stack(), ["11", "3"])

        self.tap(self.layout.rpn_side_ops["sum"], wait=0.5)
        self.assertEqual(self.rpn_stack(), ["14"])

        # Clear stack cleanly via right control bar
        self.tap(self.layout.rpn_side_acts["clear"], wait=0.5)
        self.assertEqual(self.rpn_stack(), [])

        self.assert_alive(pid)
        self.select_keypad("general")

    def test_50_unit_converter(self):
        pid = self.pid()
        self.open_menu("units")
        shot_before = self.shot("50-units")
        self.assertGreater(shot_before.stat().st_size, 20000)
        # Swap From/To units and verify UI updates
        self.tap(self.layout.units_swap, wait=0.6)
        shot_after = self.shot("51-units-swapped")
        self.assertNotEqual(shot_before.read_bytes(), shot_after.read_bytes())
        self.assert_alive(pid)
        self.go_back()

    def test_60_number_bases(self):
        pid = self.pid()
        self.open_menu("bases")
        shot_before = self.shot("60-bases-empty")
        # Focus value field and enter 255 to verify live base conversions
        self.tap(self.layout.bases_field, wait=0.5)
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
        self.tap(self.layout.history_first, wait=1.0)
        self.open_menu("about")
        self.shot("72-about")
        self.go_back()
        self.assert_alive(pid)

    def test_75_settings_options(self):
        pid = self.pid()
        self.open_menu("settings")
        self.shot("71-settings")

        # 1. Angle unit -> Radians (1)
        self.pick_combo(self.layout.set_angle_y, 1)
        self.assertEqual(self.read_conf().get("angleUnit"), "1")

        # 2. Precision slider -> swipe right to increase from 16
        w = self.layout.w
        self.ui.swipe(w * 0.26, self.layout.set_precision_y, w * 0.65, self.layout.set_precision_y, duration_ms=300)
        time.sleep(0.6)
        prec = int(self.read_conf().get("precision", "16"))
        self.assertGreater(prec, 20)

        # 3. Number format -> Scientific (1)
        self.pick_combo(self.layout.set_format_y, 1)
        self.assertEqual(self.read_conf().get("notation"), "1")

        # 4. Fractions -> Fraction (2)
        self.pick_combo(self.layout.set_fractions_y, 2)
        self.assertEqual(self.read_conf().get("fractions"), "2")

        # 5. Approximation -> Exact (0)
        self.pick_combo(self.layout.set_approx_y, 0)
        self.assertEqual(self.read_conf().get("approximation"), "0")

        # 6. Output base -> Hexadecimal (16, index 3)
        self.pick_combo(self.layout.set_base_y, 3)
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
        self.pick_combo(self.layout.set_angle_y, 0)       # Degrees
        self.ui.swipe(w * 0.65, self.layout.set_precision_y, w * 0.26, self.layout.set_precision_y, duration_ms=300)
        time.sleep(0.4)
        self.pick_combo(self.layout.set_format_y, 0)      # Automatic
        self.pick_combo(self.layout.set_fractions_y, 0)   # Decimal
        self.pick_combo(self.layout.set_approx_y, 1)      # Try exact
        self.pick_combo(self.layout.set_base_y, 2)        # Decimal (10)
        self.assertEqual(self.read_conf().get("angleUnit"), "0")
        self.assertEqual(self.read_conf().get("outputBase"), "10")

        # 7. Displayed keypad modes sub-page: toggle RPN off then back on
        self.tap(self.layout.set_modes_button, wait=0.8)
        self.tap(self.layout.set_rpn_mode_switch, wait=0.5)
        self.assertEqual(self.read_conf().get("enabledKeypads", "").strip('"'), "0,1,2,3,4,5")
        self.shot("76-settings-keypads")
        self.tap(self.layout.set_rpn_mode_switch, wait=0.5)
        self.assertEqual(self.read_conf().get("enabledKeypads", "").strip('"'), "0,1,2,3,4,5,6")
        self.go_back()

        self.go_back()
        self.assert_alive(pid)

    def test_80_onscreen_keyboard(self):
        pid = self.pid()
        self.tap(self.layout.tabs["general"], wait=0.4)
        shot_keypad = self.shot("80-keypad-mode")

        # Enable "Use on-screen keyboard" in Settings
        self.open_menu("settings")
        self.tap(self.layout.set_keyboard_switch, wait=0.6)
        self.assertEqual(self.read_conf().get("keyboardInput"), "true")
        self.go_back()

        # Keypad should now be hidden on MainPage
        shot_kb = self.shot("81-keyboard-mode")
        self.assertNotEqual(shot_keypad.read_bytes(), shot_kb.read_bytes())

        # Enter expression via keyboard and submit with Enter key
        self.tap(self.layout.main_input_area, wait=0.4)
        self.ui.key("ctrl+a")
        self.ui.key("backspace")
        self.ui.text("12*12")
        time.sleep(0.4)
        self.ui.key("enter")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), "144")

        # Use the quick Clear button and quick "=" button in keyboard mode
        self.tap(self.layout.main_kb_clear, wait=0.4)
        self.tap(self.layout.main_input_area, wait=0.3)
        self.ui.text("9+16")
        time.sleep(0.4)
        self.tap(self.layout.main_kb_eval, wait=0.8)
        self.shot("82-keyboard-evaluated")
        self.assertEqual(self.last_result(), "25")

        # Disable "Use on-screen keyboard" via the Settings switch and verify keypad returns
        self.open_menu("settings")
        self.tap(self.layout.set_keyboard_switch, wait=0.6)
        self.assertEqual(self.read_conf().get("keyboardInput"), "false")
        self.go_back()

        # Quick-toggle button on MainPage: Keypad -> Keyboard -> Keypad
        self.tap(self.layout.main_mode_toggle, wait=0.6)
        self.assertEqual(self.read_conf().get("keyboardInput"), "true")
        self.shot("83-quick-toggle-keyboard")
        self.tap(self.layout.main_mode_toggle, wait=0.6)
        self.assertEqual(self.read_conf().get("keyboardInput"), "false")
        self.shot("84-quick-toggle-keypad")

        self.clear()
        self.keys("4+5=")
        time.sleep(0.8)
        self.assertEqual(self.last_result(), "9")
        self.assert_alive(pid)

    def test_85_resize_keypad(self):
        pid = self.pid()
        shot_before = self.shot("85-split-default")
        self.open_menu("resize")
        shot_overlay = self.shot("86-resize-overlay")
        self.assertNotEqual(shot_before.read_bytes(), shot_overlay.read_bytes())

        # Drag slider in resizeCard (top-anchored at y = itemSizeSmall)
        sm = self.layout.t["itemSizeSmall"]
        xs = self.layout.t["itemSizeExtraSmall"]
        pad_l = self.layout.t["paddingLarge"]
        margin = self.layout.t["horizontalPageMargin"]
        card_w = min(self.layout.w - 2 * margin, self.layout.w * 0.8)
        card_cx = (margin + card_w * 0.5) if (self.layout.w > self.layout.h) else (self.layout.w * 0.5)
        slider_y = sm + pad_l + sm * 2.15
        self.ui.swipe(card_cx - card_w * 0.28, slider_y,
                      card_cx + card_w * 0.28, slider_y, duration_ms=350)
        time.sleep(0.5)
        shot_resized = self.shot("87-resize-adjusted")
        split_val = float(self.read_conf().get("keypadSplit", "0.45"))
        self.assertGreater(split_val, 0.48)
        self.assertNotEqual(shot_overlay.read_bytes(), shot_resized.read_bytes())

        # Tap Reset (45%) and Done at the bottom row of resizeCard
        btn_y = sm + pad_l + sm * 2.75 + 0.5 * xs
        self.tap((card_cx - card_w * 0.25, btn_y), wait=0.4)  # Reset (45%)
        self.assertAlmostEqual(float(self.read_conf().get("keypadSplit", "0")), 0.45, places=2)
        self.tap((card_cx + card_w * 0.25, btn_y), wait=0.4)  # Done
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
        self.ui.swipe(*self.layout.units_menu_swipe, duration_ms=500)
        time.sleep(0.8)
        self.shot("91-offline-units-menu")
        # Tap the disabled "Update exchange rates (offline)" pulley item; menu remains open/no crash
        self.tap(self.layout.units_menu_item, wait=0.8)
        # Close pulley menu if still open and verify offline unit conversion & swap still work
        self.ui.swipe(*self.layout.units_menu_close, duration_ms=300)
        time.sleep(0.5)
        self.tap(self.layout.units_swap, wait=0.6)  # swap m <-> ft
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
        self.tap(self.layout.fn_key(0, 0, 5))   # sin(
        self.keys("30)=")
        time.sleep(0.6)
        self.assertEqual(self.last_result(), "0.5")

        self.select_keypad("datetime")
        self.clear()
        self.tap(self.layout.fn_key(1, 0, 5))     # date(
        self.keys("2026")
        self.tap(self.layout.fn_key(4, 3, 5))     # ,
        self.keys("12")
        self.tap(self.layout.fn_key(4, 3, 5))     # ,
        self.keys("27)=")
        time.sleep(0.6)
        self.assertEqual(self.last_result(), '"2026-12-27"')
        self.select_keypad("general")

        self.open_menu("bases")
        self.tap(self.layout.bases_field, wait=0.4)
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
