#!/usr/bin/env bash
# Build and run the C++ QtTest unit suite in the SailfishOS i486 SDK target.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SFDK="${SFDK_BIN:-$HOME/Applications/SailfishOS/bin/sfdk}"
TARGET="${SFOS_UNIT_TARGET:-SailfishOS-5.1.0.11-i486}"
BUILD_DIR="${ROOT_DIR}/build/unit-i486"

mkdir -p "${BUILD_DIR}"

(cd "${ROOT_DIR}/qalculate-silica" && "${SFDK}" -c "target=${TARGET}" build-shell \
    bash -c "set -euo pipefail
        cd '${BUILD_DIR}'
        rm -f calculatorengine.o tst_calculatorengine.o
        qmake -qt=5 '${ROOT_DIR}/tests/unit/unit.pro'
        make -j\$(nproc)
        ./tst_calculatorengine -v2")
