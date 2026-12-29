Name:       harbour-qalculate-static
Summary:    Qalculate for Sailfish OS (self-contained standalone build)
Version:    0.5.1
Release:    1
License:    GPLv3+
URL:        https://github.com/Qalculate/libqalculate
Source0:    %{name}-%{version}.tar.bz2
Requires:   sailfishsilica-qt5 >= 0.10.9
BuildRequires:  gcc-c++
BuildRequires:  m4
BuildRequires:  xz
BuildRequires:  pkgconfig(sailfishapp) >= 1.0.2
BuildRequires:  pkgconfig(Qt5Core)
BuildRequires:  pkgconfig(Qt5Qml)
BuildRequires:  pkgconfig(Qt5Quick)
BuildRequires:  pkgconfig(Qt5Concurrent)
BuildRequires:  pkgconfig(Qt5Network)
BuildRequires:  pkgconfig(libxml-2.0)
BuildRequires:  pkgconfig(libcurl)
BuildRequires:  desktop-file-utils

# Harbour FAQ #2.6.0: do not expose bundled private libqalculate in RPM Provides/Requires.
%define __provides_exclude_from ^%{_datadir}/%{name}/lib/.*\.so.*$
%define __requires_exclude ^libqalculate\.so.*$

%define gmp_version 6.3.0
%define mpfr_version 4.2.1
%define libqalculate_version 5.13.2

%description
Native Silica front end for the Qalculate! calculation library packaged as a
single standalone RPM with a private libqalculate shared library statically
linked against GMP and MPFR (compatible with the Sailfish silica-qt5 booster).

%prep

%build
rm -rf Makefile *.o moc_* qrc_* harbour-qalculate-static _static_deps _static_prefix

locate_tarball() {
    local name="$1"
    for dir in . ./deps "%{_sourcedir}" "%{_sourcedir}/deps" "%{_sourcedir}/../deps" "%{_sourcedir}/../libqalculate"; do
        if [ -f "${dir}/${name}" ]; then
            printf '%s\n' "${dir}/${name}"
            return 0
        fi
    done
    echo "Error: Missing source tarball '${name}'" >&2
    return 1
}

GMP_TAR="$(locate_tarball gmp-%{gmp_version}.tar.xz)"
MPFR_TAR="$(locate_tarball mpfr-%{mpfr_version}.tar.xz)"
LQ_TAR="$(locate_tarball libqalculate-%{libqalculate_version}.tar.gz)"

STAGE_PREFIX="$(pwd)/_static_prefix"
mkdir -p _static_deps "${STAGE_PREFIX}"

tar -xJf "${GMP_TAR}" -C _static_deps
tar -xJf "${MPFR_TAR}" -C _static_deps
tar -xzf "${LQ_TAR}" -C _static_deps

pushd _static_deps/gmp-%{gmp_version}
CFLAGS="%{optflags} -fPIC" ./configure \
    --build=%{_build} --host=%{_host} \
    --prefix="${STAGE_PREFIX}" \
    --enable-static --disable-shared --with-pic
make %{?_smp_mflags}
make install
popd

pushd _static_deps/mpfr-%{mpfr_version}
CFLAGS="%{optflags} -fPIC" ./configure \
    --build=%{_build} --host=%{_host} \
    --prefix="${STAGE_PREFIX}" \
    --enable-static --disable-shared --with-pic \
    --with-gmp="${STAGE_PREFIX}"
make %{?_smp_mflags}
make install
popd

# Build libqalculate as a private shared library statically embedding libmpfr.a
# and libgmp.a. Keeping MPFR inside a shared library preserves dynamic TLS
# (TLSDESC) so mapplauncherd's booster-silica-qt5 can dlopen the app safely.
pushd _static_deps/libqalculate-%{libqalculate_version}
CPPFLAGS="-I${STAGE_PREFIX}/include" \
CFLAGS="%{optflags} -fPIC" \
CXXFLAGS="%{optflags} -fPIC" \
LDFLAGS="-L${STAGE_PREFIX}/lib -Wl,--exclude-libs,libmpfr.a:libgmp.a" \
./configure \
    --build=%{_build} --host=%{_host} \
    --prefix="${STAGE_PREFIX}" \
    --enable-shared --disable-static --with-pic \
    --disable-textport --disable-unittests \
    --without-icu --disable-nls --disable-insecure \
    --without-gnuplot-call
make %{?_smp_mflags}
make install
popd

# Guard against accidentally picking up system libgmp.so / libmpfr.so.
if readelf -d "${STAGE_PREFIX}/lib/libqalculate.so."* | grep -qE 'lib(gmp|mpfr)\.so'; then
    echo "Error: private libqalculate.so unexpectedly depends on system libgmp/libmpfr!" >&2
    readelf -d "${STAGE_PREFIX}/lib/libqalculate.so."* | grep NEEDED >&2
    exit 1
fi

%qmake5 STATIC_PREFIX="${STAGE_PREFIX}"
%make_build

# Guard against PT_TLS in the main PIE executable (breaks booster-silica-qt5 dlopen).
if readelf -l harbour-qalculate-static | grep -qE '^[[:space:]]+TLS[[:space:]]'; then
    echo "Error: harbour-qalculate-static unexpectedly contains a PT_TLS segment!" >&2
    readelf -l harbour-qalculate-static >&2
    exit 1
fi

%install
%qmake5_install
mv %{buildroot}%{_datadir}/%{name}/qml/harbour-qalculate.qml \
   %{buildroot}%{_datadir}/%{name}/qml/%{name}.qml
for size in 86x86 108x108 128x128 172x172; do
    mv %{buildroot}%{_datadir}/icons/hicolor/${size}/apps/harbour-qalculate.png \
       %{buildroot}%{_datadir}/icons/hicolor/${size}/apps/%{name}.png
done
mkdir -p %{buildroot}%{_datadir}/%{name}/lib
cp -a _static_prefix/lib/libqalculate.so.* %{buildroot}%{_datadir}/%{name}/lib/
strip --strip-unneeded %{buildroot}%{_datadir}/%{name}/lib/libqalculate.so.*.*
mkdir -p %{buildroot}%{_datadir}/%{name}/qalculate
cp -a _static_prefix/share/qalculate/*.xml %{buildroot}%{_datadir}/%{name}/qalculate/
desktop-file-install --delete-original \
  --dir %{buildroot}%{_datadir}/applications \
  %{buildroot}%{_datadir}/applications/*.desktop

%files
%defattr(-,root,root,-)
%{_bindir}/%{name}
%{_datadir}/%{name}
%{_datadir}/applications/%{name}.desktop
%{_datadir}/icons/hicolor/*/apps/%{name}.png

%changelog
* Tue Dec 29 2026 Lukasz Tuz <lukasz@bitsandpixels.io> - 0.5.1-1
- Standalone harbour-qalculate-static package with silica-qt5 booster support

* Mon Dec 28 2026 Lukasz Tuz <lukasz@bitsandpixels.io> - 0.5.0-1
- Add self-contained static build target harbour-qalculate-static
