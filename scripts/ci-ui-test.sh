#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RPM_SRC_DIR="${CI_RPM_DIR:-${ROOT_DIR}/build/ci-rpms/i486}"
if [[ $# -gt 0 && -d "$1" ]]; then
    RPM_SRC_DIR="$1"
    shift
fi

# Stage i486 RPMs where tests/ui/test_qalculate_flow.py expects them and clear prior test outputs.
mkdir -p "${ROOT_DIR}/dist/i486" "${ROOT_DIR}/qalculate-silica/RPMS"
rm -rf "${ROOT_DIR}/build/ui-test-headless"
rm -f "${ROOT_DIR}/dist/i486"/harbour-libqalculate-[0-9]*.i486.rpm \
      "${ROOT_DIR}/qalculate-silica/RPMS"/harbour-qalculate-*.i486.rpm

shopt -s nullglob
LIB_RPMS=("${RPM_SRC_DIR}"/harbour-libqalculate-*.i486.rpm)
APP_RPMS=("${RPM_SRC_DIR}"/harbour-qalculate-*.i486.rpm)
shopt -u nullglob

LIB_RPMS_FILTERED=()
for rpm in "${LIB_RPMS[@]}"; do
    [[ "${rpm}" == *-devel-* ]] && continue
    LIB_RPMS_FILTERED+=("${rpm}")
done

if [[ ${#LIB_RPMS_FILTERED[@]} -eq 0 ]]; then
    echo "Error: No runtime harbour-libqalculate-*.i486.rpm found in ${RPM_SRC_DIR}" >&2
    exit 1
fi
if [[ ${#APP_RPMS[@]} -eq 0 ]]; then
    echo "Error: No harbour-qalculate-*.i486.rpm found in ${RPM_SRC_DIR}" >&2
    exit 1
fi

cp -f "${LIB_RPMS_FILTERED[@]}" "${ROOT_DIR}/dist/i486/"
cp -f "${APP_RPMS[@]}" "${ROOT_DIR}/qalculate-silica/RPMS/"

# Serialize access to the shared VirtualBox Sailfish emulator if multiple runners share a host.
if command -v flock >/dev/null 2>&1; then
    exec 9>"/tmp/sfos-headless-ui-test.lock"
    flock 9
fi

exec "${ROOT_DIR}/scripts/sfdk-test-ui-headless.sh" --install --stop-vm "$@"
