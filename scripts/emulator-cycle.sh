#!/usr/bin/env bash
# Build the i486 packages, install them on the SFDK emulator and launch the app.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SFDK="${SFDK_BIN:-$HOME/Applications/SailfishOS/bin/sfdk}"
T="SailfishOS-5.1.0.11-i486"
export PYTHONDONTWRITEBYTECODE=1
(cd "$ROOT/qalculate-silica" && rm -f RPMS/*.rpm && "$SFDK" -c target=$T -c no-fix-version build 2>&1 | grep -v ASSERT | grep -E " error|Wrote|File not found" || true)
"$ROOT/scripts/sfdk-ui.sh" install "$ROOT"/dist/i486/harbour-libqalculate-5.13.2-1.i486.rpm "$ROOT"/qalculate-silica/RPMS/harbour-qalculate-*.i486.rpm | tail -3
"$ROOT/scripts/sfdk-ui.sh" launch
