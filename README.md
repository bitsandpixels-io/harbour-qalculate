<p align="center">
  <img src="qalculate-silica/icons/128x128/qalculate-silica.png" alt="Qalculate Silica Logo" />
</p>
<h1 align="center">qalculate-silica</h1>
<p align="center">Native Sailfish OS Silica front end and Sailfish OS packaging for <a href="https://github.com/Qalculate/libqalculate">libqalculate</a></p>

---

**qalculate-silica** brings the [Qalculate!](https://qalculate.github.io/) calculation engine (`libqalculate` 5.13.2) to Sailfish OS (`aarch64` / `i486`) with a native Silica QML + C++ interface.

<p align="center">
  <img src="docs/assets/qalculate-silica-demo.webp" alt="qalculate-silica demo" width="280" />
  <img src="docs/assets/date-conversions.png" alt="Datetime operations" width="280" />
</p>

## Features

- **Selectable Keypads** (horizontally scrollable mode tabs):
  - **General**: arithmetic, percentage, `mod`, squares/powers, roots, `1/x`, `π`, `ans`.
  - **Scientific**: trigonometric & hyperbolic functions (`sin`, `cos`, `tan`, inverse/hyperbolic), `DEG`/`RAD`/`GRA` angle-unit toggle, `ln`, `log`, `eˣ`, `10ˣ`, `EXP`, `n!`, roots, `|x|`, plus configurable precision (4–100 digits), notation (Automatic / Scientific / Engineering / Plain), fraction modes, and approximation modes.
  - **Programming**: quick `DEC` / `HEX` / `OCT` / `BIN` input & output base switching, `A–F` digits, bitwise operators (`AND`, `OR`, `XOR`, `NOT`, `<<`, `>>`), `mod`, and `0x`/`0b`/`0o` prefixes.
  - **Algebra**: variables (`x, y, z, a, b, c`), `solve`, `diff`, `integrate`, `dsolve`, `factor`, `sum`, `gcd`.
  - **Date & time**: `now`, `today`, `tomorrow`, `yesterday`, `to utc`, `date`, `days`, `addDays`/`addMonths`/`addYears`, `week`/`weekday`/`yearday`, `timestamp`/`stamptodate`, time units (`d`, `h`, `min`, `s`, `weeks`), and quote/date separators (`"`, `:`, `-`, `,`).
- **Unit Converter**: searchable category and unit pickers, unit swapping, tap-to-copy results, and on-demand currency exchange rate updates (`Update exchange rates`).
- **Number Base Converter**: live conversion of values and bitwise/arithmetic expressions across Binary, Octal, Decimal, Hexadecimal, and a custom base (2–36) with digit grouping.
- **Sailfish OS Integration**: PullDownMenu navigation, persistent calculation history with remorse clear, Active Cover showing the last expression and result, optional system keyboard input mode, and Sailjail sandboxing (`Internet` permission for exchange rates).

## Requirements

- Sailfish OS 5.1+ (`aarch64` target; verified on the Sailfish OS 5.1.0.11 SDK emulator on `i486`)
- Sailfish OS SDK (`sfdk`) for building from source

## Building from Source

### 1. Build and install `libqalculate` into the SDK target

Download the `libqalculate-5.13.2.tar.gz` release tarball into `libqalculate/`, then build and install the RPMs into the target sysroot:

```bash
cd libqalculate
curl -LO https://github.com/Qalculate/libqalculate/releases/download/v5.13.2/libqalculate-5.13.2.tar.gz
sfdk -c target=SailfishOS-5.1.0.11-aarch64 build
sfdk -c target=SailfishOS-5.1.0.11-aarch64 build-shell --maintain sh -c \
  'zypper --non-interactive --no-gpg-checks in -f --allow-unsigned-rpm RPMS/libqalculate-*.aarch64.rpm'
```

### 2. Build `qalculate-silica`

```bash
cd qalculate-silica
sfdk -c target=SailfishOS-5.1.0.11-aarch64 build
```

When switching between architectures (`aarch64` / `i486`), run `make distclean` inside `qalculate-silica/` before building so object files are not reused across targets.

### 3. Build `harbour-qalculate-static` (standalone static RPM)

```bash
mkdir -p harbour-qalculate-static/deps
curl -fsSL https://ftp.gnu.org/gnu/gmp/gmp-6.3.0.tar.xz -o harbour-qalculate-static/deps/gmp-6.3.0.tar.xz
curl -fsSL https://ftp.gnu.org/gnu/mpfr/mpfr-4.2.1.tar.xz -o harbour-qalculate-static/deps/mpfr-4.2.1.tar.xz
cp libqalculate/libqalculate-5.13.2.tar.gz harbour-qalculate-static/deps/
cd harbour-qalculate-static
sfdk -c target=SailfishOS-5.1.0.11-aarch64 build
```

## Installation on Device (`aarch64`)

### Option A: Single standalone static RPM (recommended)

Install `harbour-qalculate-static` (a single standalone RPM bundling a private `libqalculate` shared library with `gmp` and `mpfr` linked statically, requiring no extra packages beyond Sailfish OS):

```bash
devel-su pkcon install-local harbour-qalculate-static-0.5.0-1.aarch64.rpm
```

### Option B: Split dynamic RPMs

Copy both `harbour-libqalculate-5.13.2-1.aarch64.rpm` and `harbour-qalculate-0.5.0-1.aarch64.rpm` to the device and install with `pkcon`:

```bash
devel-su pkcon install-local harbour-libqalculate-5.13.2-1.aarch64.rpm harbour-qalculate-0.5.0-1.aarch64.rpm
```

## Automated Unit & Emulator UI Tests

Run the C++ QtTest unit test suite inside the `i486` SDK target:

```bash
./scripts/sfdk-test-unit.sh
```

The `scripts/` and `tests/ui/` directories also provide an automated virtual touch/keyboard E2E UI test suite for the SFDK emulator (reusing the `sfdk_ui` harness from `harbour-spinfish`). Build `libqalculate` and `qalculate-silica` for `SailfishOS-5.1.0.11-i486`, then run:

```bash
# First run: install the sfdk-ui-inputd virtual input daemon on the emulator
./scripts/sfdk-test-ui.sh --setup

# Reinstall i486 RPMs and run the full E2E UI test suite
QALC_INSTALL=1 ./scripts/sfdk-test-ui.sh

# Record the UI test suite into 75%-scaled (384x852) GIF, WebP, and MP4 animations
./scripts/record-ui-demo.py
```

For headless nodes without an X11/Wayland desktop session, use the separate headless runner and configuration ([`tests/ui/headless.env`](tests/ui/headless.env)):

```bash
# Run headless UI tests using VirtualBox --type headless (auto-installs sfdk-ui-inputd if missing)
./scripts/sfdk-test-ui-headless.sh --install --stop-vm

# Or use Xvfb instead of VBoxHeadless, or run a single test case
./scripts/sfdk-test-ui-headless.sh --backend xvfb -- -k test_10_basic_operations

# Run the full UI suite across multiple SFDK device resolutions
# (Jolla Phone 2, Xperia XA2 1080x1920, Xperia 10 V 1080x2520, Jolla Tablet 1536x2048 4:3)
./scripts/sfdk-test-ui-matrix.sh --install
```

Headless artifacts are written to `build/ui-test-headless/` and matrix artifacts to `build/ui-test-matrix/` by default so they stay separate from standard runs in `build/ui-test/`.

## Versioning & Releases

The single source of truth for the application version is [`VERSION`](VERSION). `qmake` reads `VERSION` directly into `APP_VERSION`, and helper scripts keep the RPM spec in sync:

```bash
# Verify VERSION and qalculate-silica/rpm/qalculate-silica.spec are synchronized
./scripts/sync-version.sh --check

# Bump version (major | minor | patch | X.Y.Z), update spec %changelog, commit and tag
./scripts/bump-version.sh patch -m "Bug fixes"
```

GitHub Actions workflows in [`.github/workflows/`](.github/workflows/) automate CI and releases using the official Sailfish OS Platform SDK ([`scripts/ci-sfos.sh`](scripts/ci-sfos.sh)):

- **CI ([`ci.yml`](.github/workflows/ci.yml))**: verifies `VERSION` ↔ `.spec` sync, runs `i486` QtTest unit tests, and builds + validates RPMs for `aarch64`, `armv7hl`, and `i486`. Commits that trigger a release (`release: v*` or commits already tagged `v*`) skip the duplicate CI run.
- **Release ([`release.yml`](.github/workflows/release.yml))**: on `v*` tags (or manual dispatch), validates tag ↔ `VERSION`, runs `i486` QtTest unit tests, builds RPMs for all three architectures, optionally signs RPMs (`RPM_GPG_PRIVATE_KEY`), generates `SHA256SUMS.txt`, and publishes the GitHub Release.

## License

Original source code, QML UI, packaging scripts, and test scripts in this repository are licensed under the **MIT License** (see [LICENSE](LICENSE)).

`libqalculate` is licensed under **GPLv2+** (and `qalculate-silica` binary packages link against `libqalculate`; the standalone `harbour-qalculate-static` package bundles a private `libqalculate` with static `gmp` and `mpfr` under **GPLv3+**). See [third-party-licenses.txt](third-party-licenses.txt) for full details and licenses of all build and runtime dependencies.
