#!/usr/bin/env bash
set -euo pipefail

# Official Sailfish OS Platform SDK runner for CI (uses free/open-source
# tooling from https://releases.sailfishos.org/sdk/ without third-party
# proprietary services or unlicensed actions).

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

SFOS_VERSION="${SFOS_VERSION:-5.1.0.11}"
LIBQALCULATE_VERSION="${LIBQALCULATE_VERSION:-5.13.2}"
GMP_VERSION="${GMP_VERSION:-6.3.0}"
MPFR_VERSION="${MPFR_VERSION:-4.2.1}"

LIBQALCULATE_SHA256="81af6c54018d5cbc9ce4df5a82c3ffb7b195193d72dcabb904f522b69936f3e6"
GMP_SHA256="a3c2b80201b89e68616f4ad30bc66aee4927c3ce50e33929ca819d5c43538898"
MPFR_SHA256="277807353a6726978996945af13e52829e3abd7a9a5b7fb2793894e18f1fcbb2"

SDK_BASE_URL="${SDK_BASE_URL:-https://releases.sailfishos.org/sdk}"
SDK_ROOT="${SDK_ROOT:-/srv/sailfishos}"
SDK_CACHE_DIR="${SDK_CACHE_DIR:-${HOME}/.cache/sailfish-sdk}"
SFOSSDK_DIR="${SDK_ROOT}/sdks/sfossdk"

usage() {
    cat <<'EOF'
Usage: scripts/ci-sfos.sh <command> [args]

Commands:
  setup <arch>         Download, checksum-verify, and initialize Platform SDK target
  test                 Build libqalculate + QtTest unit suite and run tests on i486
  build <arch>         Build all 3 targets (libqalculate, harbour-qalculate, harbour-qalculate-static)
  build-static <arch>  Build and Harbour-validate only harbour-qalculate-static for <arch>
EOF
}

fetch_with_checksum() {
    local url="$1"
    local checksum_url="$2"
    local dest_dir="$3"
    local filename="${url##*/}"
    local checksum_file="${checksum_url##*/}"

    mkdir -p "${dest_dir}"
    curl -fsSL --retry 3 --retry-delay 5 "${checksum_url}" -o "${dest_dir}/${checksum_file}"

    if [[ -f "${dest_dir}/${filename}" ]] && (cd "${dest_dir}" && md5sum --status -c "${checksum_file}"); then
        echo "Cache hit (checksum verified): ${filename}"
        return 0
    fi

    echo "Downloading ${url}..."
    curl -fsSL --retry 3 --retry-delay 5 "${url}" -o "${dest_dir}/${filename}"
    (cd "${dest_dir}" && md5sum -c "${checksum_file}")
}

fetch_with_sha256() {
    local url="$1"
    local expected_sha256="$2"
    local cache_dir="$3"
    local dest="$4"
    local filename="${url##*/}"
    local cached="${cache_dir}/${filename}"

    if [[ -f "${dest}" ]] && printf '%s  %s\n' "${expected_sha256}" "${dest}" | sha256sum --status -c -; then
        return 0
    fi

    mkdir -p "${cache_dir}" "$(dirname "${dest}")"
    if [[ -f "${cached}" ]] && printf '%s  %s\n' "${expected_sha256}" "${cached}" | sha256sum --status -c -; then
        echo "Cache hit (sha256 verified): ${filename}"
    else
        echo "Downloading ${url}..."
        curl -fsSL --retry 3 --retry-delay 5 "${url}" -o "${cached}"
        printf '%s  %s\n' "${expected_sha256}" "${cached}" | sha256sum -c -
    fi
    cp -f "${cached}" "${dest}"
}

run_in_chroot() {
    local script="$1"
    "${SFOSSDK_DIR}/sdk-chroot" bash -euo pipefail -c "${script}"
}

run_mb2_check() {
    local target="$1"
    local suites="$2"
    local build_dir="$3"

    run_in_chroot "
        cd '${build_dir}'
        set +e
        CHECK_OUT=\"\$(mb2 -t '${target}' check -s '${suites}' 2>&1)\"
        CHECK_RC=\$?
        set -e
        echo \"\${CHECK_OUT}\"
        if [[ \${CHECK_RC} -ne 0 ]] || echo \"\${CHECK_OUT}\" | grep -qE '[1-9][0-9]* errors?'; then
            echo 'Error: mb2 check (${suites}) reported errors for ${target}' >&2
            exit 1
        fi
    "
}

ensure_libqalculate_tarball() {
    local tar_name="libqalculate-${LIBQALCULATE_VERSION}.tar.gz"
    local tar_url="https://github.com/Qalculate/libqalculate/releases/download/v${LIBQALCULATE_VERSION}/${tar_name}"
    fetch_with_sha256 "${tar_url}" "${LIBQALCULATE_SHA256}" \
        "${SDK_CACHE_DIR}/libqalculate" "${ROOT_DIR}/libqalculate/${tar_name}"
}

ensure_static_deps_tarballs() {
    ensure_libqalculate_tarball

    local deps_dir="${ROOT_DIR}/harbour-qalculate-static/deps"
    local gmp_tar="gmp-${GMP_VERSION}.tar.xz"
    local mpfr_tar="mpfr-${MPFR_VERSION}.tar.xz"

    fetch_with_sha256 "https://ftp.gnu.org/gnu/gmp/${gmp_tar}" "${GMP_SHA256}" \
        "${SDK_CACHE_DIR}/static-deps" "${deps_dir}/${gmp_tar}"
    fetch_with_sha256 "https://ftp.gnu.org/gnu/mpfr/${mpfr_tar}" "${MPFR_SHA256}" \
        "${SDK_CACHE_DIR}/static-deps" "${deps_dir}/${mpfr_tar}"
}

ensure_libqalculate_in_target() {
    local arch="$1"
    local target="SailfishOS-${SFOS_VERSION}-${arch}"
    local lq_build_dir="${ROOT_DIR}/build/libqalculate-${arch}"

    ensure_libqalculate_tarball

    rm -rf "${lq_build_dir}"
    mkdir -p "${lq_build_dir}"
    cp -f "${ROOT_DIR}/libqalculate/libqalculate-${LIBQALCULATE_VERSION}.tar.gz" "${lq_build_dir}/"

    run_in_chroot "
        cd '${lq_build_dir}'
        mb2 -t '${target}' build-init '${ROOT_DIR}/libqalculate'
        mb2 -X -t '${target}' build-requires --refresh pull
        mb2 -X -t '${target}' build '${ROOT_DIR}/libqalculate'
        mb2 -t '${target}' build-shell --maintain zypper --non-interactive --no-gpg-checks in -f --allow-unsigned-rpm \
            '${lq_build_dir}/RPMS/harbour-libqalculate-${LIBQALCULATE_VERSION}-'*'.${arch}.rpm' \
            '${lq_build_dir}/RPMS/harbour-libqalculate-devel-${LIBQALCULATE_VERSION}-'*'.${arch}.rpm'
    "
}

build_static_target() {
    local arch="$1"
    local target="SailfishOS-${SFOS_VERSION}-${arch}"
    local static_build_dir="${ROOT_DIR}/build/static-${arch}"

    ensure_static_deps_tarballs

    rm -rf "${static_build_dir}"
    mkdir -p "${static_build_dir}"
    cp -f "${ROOT_DIR}/harbour-qalculate-static/deps/gmp-${GMP_VERSION}.tar.xz" "${static_build_dir}/"
    cp -f "${ROOT_DIR}/harbour-qalculate-static/deps/mpfr-${MPFR_VERSION}.tar.xz" "${static_build_dir}/"
    cp -f "${ROOT_DIR}/libqalculate/libqalculate-${LIBQALCULATE_VERSION}.tar.gz" "${static_build_dir}/"

    run_in_chroot "
        cd '${static_build_dir}'
        mb2 -t '${target}' build-init '${ROOT_DIR}/harbour-qalculate-static'
        mb2 -X -t '${target}' build-requires --refresh pull
        mb2 -X -t '${target}' build '${ROOT_DIR}/harbour-qalculate-static'
    "

    run_mb2_check "${target}" "rpmspec,harbour" "${static_build_dir}"

    # Run rpmlint while ignoring generic shlib rules that intentionally conflict
    # with Jolla Harbour's private shared library path (/usr/share/<app>/lib/).
    run_in_chroot "
        cd '${static_build_dir}'
        set +e
        LINT_OUT=\"\$(mb2 -t '${target}' check -s rpmlint 2>&1)\"
        LINT_RC=\$?
        set -e
        echo \"\${LINT_OUT}\"
        UNEXPECTED=\"\$(printf '%s\n' \"\${LINT_OUT}\" | grep -E ': E: ' | grep -vE 'arch-dependent-file-in-usr-share|library-without-ldconfig-post(in|un)|non-devel-file-in-devel-package|shlib-policy-name-error' || true)\"
        if [[ \${LINT_RC} -ne 0 ]] || [[ -n \"\${UNEXPECTED}\" ]]; then
            echo 'Error: mb2 check (rpmlint) reported unexpected errors for ${target}:' >&2
            echo \"\${UNEXPECTED}\" >&2
            exit 1
        fi
    "
}

cmd_setup() {
    local arch="${1:-}"
    if [[ -z "${arch}" ]]; then
        echo "Error: setup requires <arch> (aarch64 | armv7hl | i486)" >&2
        exit 1
    fi

    local chroot_tar="Jolla-latest-SailfishOS_Platform_SDK_Chroot-i486.tar.bz2"
    local tooling_tar="Sailfish_OS-${SFOS_VERSION}-Sailfish_SDK_Tooling-i486.tar.7z"
    local target_tar="Sailfish_OS-${SFOS_VERSION}-Sailfish_SDK_Target-${arch}.tar.7z"

    fetch_with_checksum \
        "${SDK_BASE_URL}/installers/latest/${chroot_tar}" \
        "${SDK_BASE_URL}/installers/latest/${chroot_tar}.md5" \
        "${SDK_CACHE_DIR}/chroot"

    fetch_with_checksum \
        "${SDK_BASE_URL}/targets/${tooling_tar}" \
        "${SDK_BASE_URL}/targets/${tooling_tar}.md5sum" \
        "${SDK_CACHE_DIR}/${SFOS_VERSION}"

    fetch_with_checksum \
        "${SDK_BASE_URL}/targets/${target_tar}" \
        "${SDK_BASE_URL}/targets/${target_tar}.md5sum" \
        "${SDK_CACHE_DIR}/${SFOS_VERSION}"

    # Pre-create targets/ and toolings/ before invoking sdk-chroot so it never
    # prompts interactively on first run.
    sudo mkdir -p "${SFOSSDK_DIR}" "${SDK_ROOT}/targets" "${SDK_ROOT}/toolings"
    sudo chown "$(id -u):$(id -g)" "${SDK_ROOT}/targets" "${SDK_ROOT}/toolings"

    if [[ ! -f "${SFOSSDK_DIR}/etc/MerSDK" ]]; then
        echo "Extracting Platform SDK chroot to ${SFOSSDK_DIR}..."
        sudo tar --numeric-owner -p -xjf "${SDK_CACHE_DIR}/chroot/${chroot_tar}" -C "${SFOSSDK_DIR}"
    fi

    local tooling_name="SailfishOS-${SFOS_VERSION}"
    local target_name="SailfishOS-${SFOS_VERSION}-${arch}"
    local tooling_path="${SDK_CACHE_DIR}/${SFOS_VERSION}/${tooling_tar}"
    local target_path="${SDK_CACHE_DIR}/${SFOS_VERSION}/${target_tar}"

    run_in_chroot "
        if [[ ! -d '/srv/mer/toolings/${tooling_name}' ]]; then
            sdk-assistant create -y '${tooling_name}' '${tooling_path}'
        fi
        if [[ ! -d '/srv/mer/targets/${target_name}' ]]; then
            sdk-assistant create -y '${target_name}' '${target_path}' --tooling '${tooling_name}'
        fi
        sdk-assistant list
    "
}

cmd_test() {
    local target="SailfishOS-${SFOS_VERSION}-i486"
    local test_dir="${ROOT_DIR}/build/test-i486"

    "${ROOT_DIR}/scripts/sync-version.sh" --check
    ensure_libqalculate_in_target i486

    rm -rf "${test_dir}"
    mkdir -p "${test_dir}"

    run_in_chroot "
        cd '${test_dir}'
        mb2 -t '${target}' build-init '${ROOT_DIR}/qalculate-silica'
        mb2 -X -t '${target}' build-requires --refresh pull
        mb2 -t '${target}' build-shell --maintain zypper --non-interactive in qt5-qttest-devel
        mb2 -t '${target}' build-shell bash -euo pipefail -c '
            cd \"${test_dir}\"
            qmake -qt=5 \"${ROOT_DIR}/tests/unit/unit.pro\"
            make -j\"\$(nproc)\"
            ./tst_calculatorengine -v2
        '
    "
}

cmd_build() {
    local arch="${1:-}"
    if [[ -z "${arch}" ]]; then
        echo "Error: build requires <arch> (aarch64 | armv7hl | i486)" >&2
        exit 1
    fi

    local target="SailfishOS-${SFOS_VERSION}-${arch}"
    local build_dir="${ROOT_DIR}/build/${arch}"
    local lq_build_dir="${ROOT_DIR}/build/libqalculate-${arch}"
    local static_build_dir="${ROOT_DIR}/build/static-${arch}"

    "${ROOT_DIR}/scripts/sync-version.sh" --check
    ensure_libqalculate_in_target "${arch}"

    rm -rf "${build_dir}"
    mkdir -p "${build_dir}"

    run_in_chroot "
        cd '${build_dir}'
        mb2 -X -t '${target}' build '${ROOT_DIR}/qalculate-silica'
    "
    run_mb2_check "${target}" "rpmspec,rpmlint" "${build_dir}"

    build_static_target "${arch}"

    cp -f "${lq_build_dir}/RPMS/harbour-libqalculate-${LIBQALCULATE_VERSION}-"*".${arch}.rpm" "${build_dir}/RPMS/"
    cp -f "${static_build_dir}/RPMS/harbour-qalculate-static-"*".${arch}.rpm" "${build_dir}/RPMS/"
    ls -lh "${build_dir}/RPMS/"*.rpm
}

cmd_build_static() {
    local arch="${1:-}"
    if [[ -z "${arch}" ]]; then
        echo "Error: build-static requires <arch> (aarch64 | armv7hl | i486)" >&2
        exit 1
    fi

    "${ROOT_DIR}/scripts/sync-version.sh" --check
    build_static_target "${arch}"
    ls -lh "${ROOT_DIR}/build/static-${arch}/RPMS/"*.rpm
}

main() {
    local cmd="${1:-}"
    shift || true

    case "${cmd}" in
        setup)
            cmd_setup "$@"
            ;;
        test)
            cmd_test "$@"
            ;;
        build)
            cmd_build "$@"
            ;;
        build-static)
            cmd_build_static "$@"
            ;;
        -h|--help|"")
            usage
            exit 0
            ;;
        *)
            echo "Error: Unknown command '${cmd}'" >&2
            usage >&2
            exit 1
            ;;
    esac
}

main "$@"
