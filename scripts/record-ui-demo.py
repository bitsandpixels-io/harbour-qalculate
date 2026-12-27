#!/usr/bin/env python3
"""Record the automated UI test suite on the SFDK emulator and render web/forum animations.

Outputs (scaled to 75% of native screenshot resolution, i.e. 384x852):
  - docs/assets/qalculate-silica-demo.gif   (forum-ready animated GIF)
  - docs/assets/qalculate-silica-demo.webp  (web-ready animated WebP)
  - build/ui-demo/qalculate-silica-demo.mp4 (H.264 MP4 video)

Usage:
  ./scripts/record-ui-demo.py               # run UI tests + encode animations
  ./scripts/record-ui-demo.py --encode-only # re-encode existing raw frames
"""

import argparse
import hashlib
import shutil
import subprocess
import sys
import threading
import time
import unittest
from pathlib import Path
from typing import List, Tuple

from PIL import Image, ImageChops

ROOT_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT_DIR / "scripts"))
sys.path.insert(0, str(ROOT_DIR / "tests" / "ui"))

RAW_DIR = ROOT_DIR / "build" / "ui-demo" / "raw"
OUT_MP4 = ROOT_DIR / "build" / "ui-demo" / "qalculate-silica-demo.mp4"
OUT_GIF = ROOT_DIR / "docs" / "assets" / "qalculate-silica-demo.gif"
OUT_WEBP = ROOT_DIR / "docs" / "assets" / "qalculate-silica-demo.webp"


def frames_similar(img_a: Image.Image, img_b: Image.Image, min_changed_px: int = 100) -> bool:
    """Return True when two frames are identical or differ only by a cursor blink."""
    # Max channel diff converted to grayscale via max/luminance; histogram runs in C.
    diff = ImageChops.difference(img_a, img_b).convert("L")
    hist = diff.histogram()
    changed = sum(hist[16:])
    return changed < min_changed_px


def collect_timeline(raw_files: List[Path], min_dur: float = 0.12, max_hold: float = 0.50) -> List[Tuple[Path, float]]:
    """Deduplicate identical consecutive frames and compute realistic display durations."""
    if not raw_files:
        return []
    parsed: List[Tuple[float, Path]] = []
    for p in sorted(raw_files):
        # Filename format: frame-<idx>-<ms>.png
        parts = p.stem.split("-")
        t_s = int(parts[-1]) / 1000.0
        parsed.append((t_s, p))

    kept: List[Tuple[float, Path, Image.Image]] = []
    for t_s, p in parsed:
        img = Image.open(p).convert("RGB")
        if not kept or not frames_similar(kept[-1][2], img):
            kept.append((t_s, p, img))

    timeline: List[Tuple[Path, float]] = []
    for idx, (t_s, p, _) in enumerate(kept):
        if idx + 1 < len(kept):
            dt = kept[idx + 1][0] - t_s
        else:
            dt = max_hold
        dur = max(min_dur, min(max_hold, dt * 0.45))
        timeline.append((p, dur))
    # Give the final frame a comfortable pause before looping
    if timeline:
        last_p, _ = timeline[-1]
        timeline[-1] = (last_p, 1.20)
    return timeline


def encode_animations(raw_dir: Path, scale: float = 0.75) -> None:
    raw_files = sorted(raw_dir.glob("frame-*.png"))
    if not raw_files:
        raise RuntimeError(f"No frames found in {raw_dir}")

    timeline = collect_timeline(raw_files)
    sample = Image.open(timeline[0][0])
    out_w = int(round(sample.width * scale)) // 2 * 2
    out_h = int(round(sample.height * scale)) // 2 * 2

    concat_file = raw_dir.parent / "frames.txt"
    lines: List[str] = []
    for p, dur in timeline:
        lines.append(f"file '{p.resolve()}'")
        lines.append(f"duration {dur:.3f}")
    # concat demuxer requires the last file repeated without duration
    lines.append(f"file '{timeline[-1][0].resolve()}'")
    concat_file.write_text("\n".join(lines) + "\n")

    OUT_GIF.parent.mkdir(parents=True, exist_ok=True)
    OUT_MP4.parent.mkdir(parents=True, exist_ok=True)

    vf_scale = f"scale={out_w}:{out_h}:flags=lanczos"

    # 1. Animated GIF (2-pass palette for clean Silica gradients and crisp text)
    palette = raw_dir.parent / "palette.png"
    subprocess.run([
        "ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(concat_file),
        "-vf", f"{vf_scale},palettegen=max_colors=96:stats_mode=diff",
        str(palette),
    ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    subprocess.run([
        "ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(concat_file),
        "-i", str(palette),
        "-lavfi", f"{vf_scale} [x]; [x][1:v] paletteuse=dither=bayer:bayer_scale=3:diff_mode=rectangle",
        "-loop", "0",
        str(OUT_GIF),
    ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)

    # 2. Animated WebP (smaller and 24-bit full color for webpages)
    subprocess.run([
        "ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(concat_file),
        "-vf", vf_scale,
        "-vcodec", "libwebp_anim", "-lossless", "0", "-q:v", "78",
        "-preset", "picture", "-loop", "0", "-fps_mode", "vfr",
        str(OUT_WEBP),
    ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)

    # 3. H.264 MP4
    subprocess.run([
        "ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", str(concat_file),
        "-vf", f"{vf_scale},fps=15",
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "23", "-movflags", "+faststart",
        str(OUT_MP4),
    ], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)

    total_dur = sum(d for _, d in timeline)
    print(f"Captured {len(raw_files)} raw -> {len(timeline)} unique frames ({total_dur:.1f}s) at {out_w}x{out_h}:")
    for out in (OUT_GIF, OUT_WEBP, OUT_MP4):
        size_kb = out.stat().st_size / 1024.0
        print(f"  {out.relative_to(ROOT_DIR)}: {size_kb:.1f} KiB")


def record_and_run_tests() -> int:
    from sfdk_ui import EmulatorUI  # noqa: E402
    import test_qalculate_flow as suite_mod  # noqa: E402

    if RAW_DIR.exists():
        shutil.rmtree(RAW_DIR)
    RAW_DIR.mkdir(parents=True, exist_ok=True)

    vbox_lock = threading.Lock()
    orig_screenshot = EmulatorUI.screenshot

    def locked_screenshot(self, output_path=None):
        with vbox_lock:
            return orig_screenshot(self, output_path)

    EmulatorUI.screenshot = locked_screenshot

    stop_evt = threading.Event()
    pause_evt = threading.Event()  # set when relaunching app to avoid home-screen frames

    ui_probe = EmulatorUI()
    vm_name = ui_probe._detect_vbox_vm()

    def capture_loop():
        idx = 0
        t_start = time.monotonic()
        while not stop_evt.is_set():
            if pause_evt.is_set():
                time.sleep(0.1)
                continue
            ms = int((time.monotonic() - t_start) * 1000)
            frame_path = RAW_DIR / f"frame-{idx:05d}-{ms:08d}.png"
            with vbox_lock:
                proc = subprocess.run(
                    ["VBoxManage", "controlvm", vm_name, "screenshotpng", str(frame_path)],
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False,
                )
            if proc.returncode == 0 and frame_path.exists():
                idx += 1
            time.sleep(0.12)

    orig_launch = suite_mod.QalculateUITest.launch.__func__

    @classmethod
    def paused_launch(cls, env=None):
        pause_evt.set()
        try:
            return orig_launch(cls, env=env)
        finally:
            pause_evt.clear()

    suite_mod.QalculateUITest.launch = paused_launch

    # Run all tests; record only while the app UI is active (test_10..test_90)
    suite_mod.QalculateUITest.setUpClass()
    rec_thread = threading.Thread(target=capture_loop, daemon=True)
    rec_thread.start()
    try:
        names = [m for m in sorted(dir(suite_mod.QalculateUITest)) if m.startswith("test_") and m != "test_99_no_crashes_or_qml_errors"]
        suite = unittest.TestSuite(suite_mod.QalculateUITest(n) for n in names)
        res = unittest.TextTestRunner(verbosity=2).run(suite)
        stop_evt.set()
        rec_thread.join(timeout=5.0)
        # Run journal/coredump verification after stopping recording
        res_99 = unittest.TextTestRunner(verbosity=2).run(
            unittest.TestSuite([suite_mod.QalculateUITest("test_99_no_crashes_or_qml_errors")])
        )
    finally:
        stop_evt.set()
        suite_mod.QalculateUITest.tearDownClass()

    if not res.wasSuccessful() or not res_99.wasSuccessful():
        return 1
    encode_animations(RAW_DIR, scale=0.75)
    return 0


def main() -> int:
    p = argparse.ArgumentParser(description="Capture UI test suite into 75%-scaled GIF/WebP/MP4 animations.")
    p.add_argument("--encode-only", action="store_true", help="Re-encode existing frames in build/ui-demo/raw")
    p.add_argument("--scale", type=float, default=0.75, help="Output scale factor (default: 0.75)")
    args = p.parse_args()

    if args.encode_only:
        encode_animations(RAW_DIR, scale=args.scale)
        return 0
    return record_and_run_tests()


if __name__ == "__main__":
    sys.exit(main())
