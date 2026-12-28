#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION_FILE="${ROOT_DIR}/VERSION"
SPEC_FILES=(
    "${ROOT_DIR}/qalculate-silica/rpm/qalculate-silica.spec"
    "${ROOT_DIR}/harbour-qalculate-static/rpm/harbour-qalculate-static.spec"
)
PRO_FILES=(
    "${ROOT_DIR}/qalculate-silica/qalculate-silica.pro"
    "${ROOT_DIR}/harbour-qalculate-static/harbour-qalculate-static.pro"
)

MODE="sync"
TARGET_RELEASE=""
CHANGELOG_MSG=""
UPDATE_CHANGELOG=1

usage() {
    cat <<'EOF'
Usage: scripts/sync-version.sh [options]

Reads the single source of truth in VERSION and propagates it across the
project (RPM specs for qalculate-silica and harbour-qalculate-static; qmake
and C++ read VERSION directly at configure time).

Options:
  --check              Verify all files are in sync with VERSION (no edits)
  --release <N>        Override RPM Release number (default: 1 on version change)
  --changelog <text>   Changelog bullet text when adding a %changelog entry
  --no-changelog       Do not prepend a %changelog entry when updating the spec
  -h, --help           Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --check)
            MODE="check"
            shift
            ;;
        --release)
            [[ $# -ge 2 ]] || { echo "Error: --release requires an argument" >&2; exit 1; }
            TARGET_RELEASE="$2"
            shift 2
            ;;
        --changelog)
            [[ $# -ge 2 ]] || { echo "Error: --changelog requires an argument" >&2; exit 1; }
            CHANGELOG_MSG="$2"
            shift 2
            ;;
        --no-changelog)
            UPDATE_CHANGELOG=0
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Error: Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

if [[ ! -f "${VERSION_FILE}" ]]; then
    echo "Error: Missing ${VERSION_FILE}" >&2
    exit 1
fi

APP_VERSION="$(tr -d '[:space:]' < "${VERSION_FILE}")"
if [[ ! "${APP_VERSION}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Error: Invalid version '${APP_VERSION}' in VERSION (expected MAJOR.MINOR.PATCH)" >&2
    exit 1
fi

if [[ -n "${TARGET_RELEASE}" && ! "${TARGET_RELEASE}" =~ ^[0-9]+$ ]]; then
    echo "Error: Invalid --release '${TARGET_RELEASE}' (expected positive integer)" >&2
    exit 1
fi

for pro_file in "${PRO_FILES[@]}"; do
    if [[ ! -f "${pro_file}" ]]; then
        echo "Error: Missing ${pro_file}" >&2
        exit 1
    fi
    if ! grep -q 'cat(\.\./VERSION' "${pro_file}"; then
        echo "Error: ${pro_file} does not read ../VERSION" >&2
        exit 1
    fi
done

for spec_file in "${SPEC_FILES[@]}"; do
    if [[ ! -f "${spec_file}" ]]; then
        echo "Error: Missing ${spec_file}" >&2
        exit 1
    fi
done

# Derive default release from the primary spec file when --release is omitted.
PRIMARY_SPEC="${SPEC_FILES[0]}"
PRIMARY_SPEC_VERSION="$(sed -n 's/^Version:[[:space:]]*\([^[:space:]]*\).*$/\1/p' "${PRIMARY_SPEC}" | head -n 1)"
PRIMARY_SPEC_RELEASE="$(sed -n 's/^Release:[[:space:]]*\([^[:space:]]*\).*$/\1/p' "${PRIMARY_SPEC}" | head -n 1)"

if [[ -z "${TARGET_RELEASE}" ]]; then
    if [[ "${PRIMARY_SPEC_VERSION}" != "${APP_VERSION}" ]]; then
        TARGET_RELEASE="1"
    else
        TARGET_RELEASE="${PRIMARY_SPEC_RELEASE}"
    fi
fi

EXPECTED_VR="${APP_VERSION}-${TARGET_RELEASE}"

if [[ "${MODE}" == "check" ]]; then
    errors=0
    for spec_file in "${SPEC_FILES[@]}"; do
        SPEC_VERSION="$(sed -n 's/^Version:[[:space:]]*\([^[:space:]]*\).*$/\1/p' "${spec_file}" | head -n 1)"
        SPEC_RELEASE="$(sed -n 's/^Release:[[:space:]]*\([^[:space:]]*\).*$/\1/p' "${spec_file}" | head -n 1)"

        if [[ -z "${SPEC_VERSION}" || -z "${SPEC_RELEASE}" ]]; then
            echo "Error: Could not parse Version/Release from ${spec_file}" >&2
            errors=1
            continue
        fi

        TOP_CHANGELOG_HEADER="$(awk '
            /^%changelog[[:space:]]*$/ { in_cl = 1; next }
            in_cl && /^\* / { print; exit }
        ' "${spec_file}")"
        TOP_CHANGELOG_VR=""
        if [[ -n "${TOP_CHANGELOG_HEADER}" ]]; then
            TOP_CHANGELOG_VR="$(printf '%s\n' "${TOP_CHANGELOG_HEADER}" | sed -n 's/.* - \([^[:space:]]*\)[[:space:]]*$/\1/p')"
        fi

        if [[ "${SPEC_VERSION}" != "${APP_VERSION}" ]]; then
            echo "Out of sync: ${spec_file} Version is '${SPEC_VERSION}', expected '${APP_VERSION}'" >&2
            errors=1
        fi
        if [[ "${SPEC_RELEASE}" != "${TARGET_RELEASE}" ]]; then
            echo "Out of sync: ${spec_file} Release is '${SPEC_RELEASE}', expected '${TARGET_RELEASE}'" >&2
            errors=1
        fi
        if [[ "${UPDATE_CHANGELOG}" == "1" && "${TOP_CHANGELOG_VR}" != "${EXPECTED_VR}" ]]; then
            echo "Out of sync: ${spec_file} top %changelog entry is '${TOP_CHANGELOG_VR:-missing}', expected '${EXPECTED_VR}'" >&2
            errors=1
        fi
    done

    if [[ ${errors} -ne 0 ]]; then
        echo "Run ./scripts/sync-version.sh to synchronize version files." >&2
        exit 1
    fi
    echo "Version check passed: ${APP_VERSION}-${TARGET_RELEASE}"
    exit 0
fi

if [[ -z "${CHANGELOG_MSG}" ]]; then
    CHANGELOG_MSG="Release ${APP_VERSION}"
fi

RPM_DATE="$(LC_TIME=C date -u "+%a %b %d %Y")"

for spec_file in "${SPEC_FILES[@]}"; do
    SPEC_VERSION="$(sed -n 's/^Version:[[:space:]]*\([^[:space:]]*\).*$/\1/p' "${spec_file}" | head -n 1)"
    SPEC_RELEASE="$(sed -n 's/^Release:[[:space:]]*\([^[:space:]]*\).*$/\1/p' "${spec_file}" | head -n 1)"

    TOP_CHANGELOG_HEADER="$(awk '
        /^%changelog[[:space:]]*$/ { in_cl = 1; next }
        in_cl && /^\* / { print; exit }
    ' "${spec_file}")"

    TOP_CHANGELOG_VR=""
    EXISTING_PACKAGER=""
    if [[ -n "${TOP_CHANGELOG_HEADER}" ]]; then
        TOP_CHANGELOG_VR="$(printf '%s\n' "${TOP_CHANGELOG_HEADER}" | sed -n 's/.* - \([^[:space:]]*\)[[:space:]]*$/\1/p')"
        EXISTING_PACKAGER="$(printf '%s\n' "${TOP_CHANGELOG_HEADER}" | sed -n 's/^\* [A-Za-z]\{3\} [A-Za-z]\{3\} [0-9 ]\{1,2\} [0-9]\{4\} \(.*\) - [^[:space:]]*[[:space:]]*$/\1/p')"
    fi

    # Determine packager for RPM %changelog (must stay ASCII/English date per rpmlint).
    PACKAGER="${RPM_PACKAGER:-${EXISTING_PACKAGER}}"
    if [[ -z "${PACKAGER}" ]]; then
        GIT_NAME="$(git -C "${ROOT_DIR}" config user.name 2>/dev/null || true)"
        GIT_EMAIL="$(git -C "${ROOT_DIR}" config user.email 2>/dev/null || true)"
        if [[ -n "${GIT_NAME}" && -n "${GIT_EMAIL}" ]]; then
            PACKAGER="${GIT_NAME} <${GIT_EMAIL}>"
        else
            PACKAGER="Release Maintainer <maintainer@localhost>"
        fi
    fi

    NEED_CHANGELOG_INSERT=0
    if [[ "${UPDATE_CHANGELOG}" == "1" && "${TOP_CHANGELOG_VR}" != "${EXPECTED_VR}" ]]; then
        NEED_CHANGELOG_INSERT=1
    fi

    if [[ "${SPEC_VERSION}" == "${APP_VERSION}" && "${SPEC_RELEASE}" == "${TARGET_RELEASE}" && "${NEED_CHANGELOG_INSERT}" == "0" ]]; then
        echo "Already in sync at ${APP_VERSION}-${TARGET_RELEASE}: ${spec_file}"
        continue
    fi

    TMP_SPEC="$(mktemp)"
    trap 'rm -f "${TMP_SPEC}"' EXIT

    awk -v ver="${APP_VERSION}" \
        -v rel="${TARGET_RELEASE}" \
        -v insert_cl="${NEED_CHANGELOG_INSERT}" \
        -v rpm_date="${RPM_DATE}" \
        -v packager="${PACKAGER}" \
        -v cl_msg="${CHANGELOG_MSG}" '
    BEGIN {
        inserted = 0
    }
    /^Version:[[:space:]]*/ {
        printf "Version:    %s\n", ver
        next
    }
    /^Release:[[:space:]]*/ {
        printf "Release:    %s\n", rel
        next
    }
    /^%changelog[[:space:]]*$/ {
        print
        if (insert_cl == 1 && inserted == 0) {
            printf "* %s %s - %s-%s\n", rpm_date, packager, ver, rel
            printf "- %s\n\n", cl_msg
            inserted = 1
        }
        next
    }
    { print }
    ' "${spec_file}" > "${TMP_SPEC}"

    mv "${TMP_SPEC}" "${spec_file}"
    echo "Synchronized version ${APP_VERSION}-${TARGET_RELEASE} -> ${spec_file}"
done
