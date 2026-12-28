#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RPM_SRC_DIR="${CI_RPM_DIR:-${ROOT_DIR}/build/ci-rpms/i486}"
DEVICE_SPEC="${UI_DEVICE_SPEC:-}"
UNITTEST_ARGS=()

while [[ $# -gt 0 ]]; do
    case "$1" in
        --device)
            DEVICE_SPEC="${2:?--device requires <model[:orientation]>}"
            shift 2
            ;;
        --rpm-dir)
            RPM_SRC_DIR="${2:?--rpm-dir requires a directory}"
            shift 2
            ;;
        --)
            shift
            UNITTEST_ARGS+=("$@")
            break
            ;;
        *)
            if [[ -z "${RPM_ARG_SET:-}" && -d "$1" ]]; then
                RPM_SRC_DIR="$1"
                RPM_ARG_SET=1
                shift
            else
                UNITTEST_ARGS+=("$1")
                shift
            fi
            ;;
    esac
done

# Stage i486 RPMs where tests/ui/test_qalculate_flow.py expects them.
mkdir -p "${ROOT_DIR}/dist/i486" "${ROOT_DIR}/qalculate-silica/RPMS"
rm -f "${ROOT_DIR}/dist/i486"/harbour-libqalculate-[0-9]*.i486.rpm \
      "${ROOT_DIR}/qalculate-silica/RPMS"/harbour-qalculate-*.i486.rpm

shopt -s nullglob
LIB_RPMS=("${RPM_SRC_DIR}"/harbour-libqalculate-*.i486.rpm)
APP_RPMS=("${RPM_SRC_DIR}"/harbour-qalculate-[0-9]*.i486.rpm)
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

if [[ -n "${DEVICE_SPEC}" ]]; then
    model="${DEVICE_SPEC%%:*}"
    orient="portrait"
    if [[ "${DEVICE_SPEC}" == *:* ]]; then
        orient="${DEVICE_SPEC#*:}"
    fi
    slug="$(printf '%s-%s' "${model}" "${orient}" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9]\+/-/g;s/^-//;s/-$//')"
    rm -rf "${ROOT_DIR}/build/ui-test-matrix/${slug}"
    exec "${ROOT_DIR}/scripts/sfdk-test-ui-matrix.sh" \
        --headless --install --setup --stop-vm \
        --devices "${DEVICE_SPEC}" \
        ${UNITTEST_ARGS[@]+-- "${UNITTEST_ARGS[@]}"}
fi

rm -rf "${ROOT_DIR}/build/ui-test-headless"
exec "${ROOT_DIR}/scripts/sfdk-test-ui-headless.sh" --install --setup --stop-vm ${UNITTEST_ARGS[@]+"${UNITTEST_ARGS[@]}"}
