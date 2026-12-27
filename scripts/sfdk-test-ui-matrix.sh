#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PYTHONDONTWRITEBYTECODE=1

SFDK_BIN_PATH="${SFDK_BIN:-$(command -v sfdk || echo "$HOME/Applications/SailfishOS/bin/sfdk")}"
DEFAULT_DEVICES="Jolla Phone 2,Xperia XA2,Xperia 10 V,Jolla Tablet (LEGACY),Jolla Tablet (LEGACY):landscape"
DEVICES_CSV="${UI_DEVICE_MODELS:-${DEFAULT_DEVICES}}"
HEADLESS=0
DO_INSTALL=0
DO_SETUP=0
STOP_AFTER=""
UNITTEST_ARGS=()

usage() {
    cat <<'EOF'
Usage: scripts/sfdk-test-ui-matrix.sh [options] [--] [unittest args...]

Run tests/ui/test_qalculate_flow.py across multiple SFDK emulator device models
(by default: Jolla Phone 2, Xperia XA2 [1080x1920], Xperia 10 V [1080x2520],
and Jolla Tablet (LEGACY) [1536x2048, 4:3]). Restores the original emulator
device-model on exit.

Options:
  --devices <csv>   Comma-separated device model names
  --headless        Use headless mode (scripts/sfdk-test-ui-headless.sh)
  --install         Reinstall i486 RPMs before the first device run (QALC_INSTALL=1)
  --setup           Pass --setup on first run
  --stop-vm         Stop the emulator VM after matrix completes
  --keep-vm         Keep the emulator VM running after matrix completes
  -h, --help        Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --devices)
            DEVICES_CSV="${2:?--devices requires a comma-separated list}"
            shift 2
            ;;
        --headless)
            HEADLESS=1
            shift
            ;;
        --install)
            DO_INSTALL=1
            shift
            ;;
        --setup)
            DO_SETUP=1
            shift
            ;;
        --stop-vm)
            STOP_AFTER="1"
            shift
            ;;
        --keep-vm)
            STOP_AFTER="0"
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            UNITTEST_ARGS+=("$@")
            break
            ;;
        *)
            UNITTEST_ARGS+=("$1")
            shift
            ;;
    esac
done

EMU_SHOW="$("${SFDK_BIN_PATH}" emulator show 2>/dev/null | grep -v 'SOFT ASSERT' || true)"
ORIG_MODEL="$(printf '%s\n' "${EMU_SHOW}" | sed -n 's/^device-model:[[:space:]]*//p' | head -n 1)"
ORIG_DOWNSCALE="$(printf '%s\n' "${EMU_SHOW}" | sed -n 's/^downscale:[[:space:]]*//p' | head -n 1)"
ORIG_ORIENT="$(printf '%s\n' "${EMU_SHOW}" | sed -n 's/^orientation:[[:space:]]*//p' | head -n 1)"
ORIG_MODEL="${ORIG_MODEL:-Jolla Phone 2}"
ORIG_DOWNSCALE="${ORIG_DOWNSCALE:-yes}"
ORIG_ORIENT="${ORIG_ORIENT:-portrait}"

WAS_RUNNING=0
if "${SFDK_BIN_PATH}" emulator status 2>/dev/null | grep -q "running: yes"; then
    WAS_RUNNING=1
fi

stop_emulator() {
    local ui_flags=()
    [[ "${HEADLESS}" == "1" ]] && ui_flags+=(--headless)
    "${ROOT_DIR}/scripts/sfdk-ui.sh" ${ui_flags[@]+"${ui_flags[@]}"} stop-vm || true
}

restore_emulator() {
    local rc=$?
    echo ""
    echo "==> Restoring emulator device-model: ${ORIG_MODEL}"
    stop_emulator
    "${SFDK_BIN_PATH}" emulator set -- \
        "device-model=${ORIG_MODEL}" \
        "downscale=${ORIG_DOWNSCALE}" \
        "orientation=${ORIG_ORIENT}" >/dev/null 2>&1 || true

    local should_stop=0
    case "${STOP_AFTER}" in
        1) should_stop=1 ;;
        0) should_stop=0 ;;
        "") [[ "${WAS_RUNNING}" == "0" ]] && should_stop=1 ;;
    esac
    if [[ "${should_stop}" == "0" ]]; then
        local ui_flags=()
        [[ "${HEADLESS}" == "1" ]] && ui_flags+=(--headless)
        "${ROOT_DIR}/scripts/sfdk-ui.sh" ${ui_flags[@]+"${ui_flags[@]}"} start-vm >/dev/null 2>&1 || true
    fi
    exit "${rc}"
}
trap restore_emulator EXIT

IFS=',' read -r -a DEVICES <<< "${DEVICES_CSV}"

PASS_COUNT=0
FAIL_COUNT=0
SUMMARY_LINES=()

for idx in "${!DEVICES[@]}"; do
    spec="$(printf '%s' "${DEVICES[$idx]}" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    [[ -z "${spec}" ]] && continue
    model="${spec%%:*}"
    orient="portrait"
    if [[ "${spec}" == *:* ]]; then
        orient="${spec#*:}"
    fi
    slug="$(printf '%s-%s' "${model}" "${orient}" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9]\+/-/g;s/^-//;s/-$//')"
    out_dir="build/ui-test-matrix/${slug}"

    echo ""
    echo "================================================================"
    echo " UI Test Matrix [$((idx + 1))/${#DEVICES[@]}]: ${model} (${orient})"
    echo " Output: ${out_dir}"
    echo "================================================================"

    stop_emulator
    "${SFDK_BIN_PATH}" emulator set -- \
        "device-model=${model}" \
        "downscale=yes" \
        "orientation=${orient}" >/dev/null

    export QALC_UI_OUT_DIR="${out_dir}"
    if [[ "${idx}" == "0" && "${DO_INSTALL}" == "1" ]]; then
        export QALC_INSTALL=1
    else
        unset QALC_INSTALL || true
    fi

    start_ts="$(date +%s)"
    set +e
    if [[ "${HEADLESS}" == "1" ]]; then
        runner_args=(--keep-vm)
        [[ "${idx}" == "0" && "${DO_SETUP}" == "1" ]] && runner_args+=(--setup)
        "${ROOT_DIR}/scripts/sfdk-test-ui-headless.sh" "${runner_args[@]}" -- \
            ${UNITTEST_ARGS[@]+"${UNITTEST_ARGS[@]}"}
        rc=$?
    else
        runner_args=()
        [[ "${idx}" == "0" && "${DO_SETUP}" == "1" ]] && runner_args+=(--setup)
        "${ROOT_DIR}/scripts/sfdk-test-ui.sh" "${runner_args[@]}" \
            ${UNITTEST_ARGS[@]+"${UNITTEST_ARGS[@]}"}
        rc=$?
    fi
    set -e
    elapsed=$(( $(date +%s) - start_ts ))

    res="N/A"
    if [[ -f "${ROOT_DIR}/${out_dir}/device_info.json" ]]; then
        res="$(python3 -c "import json,sys; d=json.load(open(sys.argv[1]))['geometry']; print(f\"{d['width']}x{d['height']}\")" "${ROOT_DIR}/${out_dir}/device_info.json" 2>/dev/null || echo "N/A")"
    fi

    if [[ "${rc}" == "0" ]]; then
        PASS_COUNT=$((PASS_COUNT + 1))
        SUMMARY_LINES+=("PASS | ${model} (${orient}) | ${res} | ${elapsed}s | ${out_dir}")
    else
        FAIL_COUNT=$((FAIL_COUNT + 1))
        SUMMARY_LINES+=("FAIL | ${model} (${orient}) | ${res} | ${elapsed}s | ${out_dir}")
    fi
done

echo ""
echo "================== UI Test Matrix Summary =================="
for line in "${SUMMARY_LINES[@]}"; do
    echo "  ${line}"
done
echo "Passed: ${PASS_COUNT}, Failed: ${FAIL_COUNT}"

[[ "${FAIL_COUNT}" == "0" ]]
