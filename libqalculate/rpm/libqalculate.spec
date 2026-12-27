Name:       harbour-libqalculate
Summary:    Multi-purpose desktop calculator library
Version:    5.13.2
Release:    1
License:    GPLv2+
URL:        https://github.com/Qalculate/libqalculate
Source0:    libqalculate-%{version}.tar.gz
Provides:   libqalculate = %{version}-%{release}
Obsoletes:  libqalculate <= %{version}-%{release}
BuildRequires: gcc-c++
BuildRequires: pkgconfig(libxml-2.0)
BuildRequires: pkgconfig(gmp)
BuildRequires: gmp-devel
BuildRequires: mpfr-devel
BuildRequires: libcurl-devel
BuildRequires: pkgconfig(libcurl)
Requires: gmp
Requires: mpfr

%description
Qalculate! is a multi-purpose cross-platform desktop calculator with
arbitrary precision, unit conversion, symbolic calculation, and more.
This package contains the calculation library and the qalc CLI.

%package devel
Summary: Development files for %{name}
Requires: %{name} = %{version}-%{release}
Provides: libqalculate-devel = %{version}-%{release}
Obsoletes: libqalculate-devel <= %{version}-%{release}
Requires: gmp-devel
Requires: mpfr-devel
Requires: libxml2-devel

%description devel
Headers and pkg-config file for libqalculate.

%prep

%build
rm -rf libqalculate-%{version}
if [ -f libqalculate-%{version}.tar.gz ]; then tar xzf libqalculate-%{version}.tar.gz; else tar xzf %{SOURCE0}; fi
cd libqalculate-%{version}
%configure --disable-static --without-icu --disable-nls --disable-insecure \
    --without-gnuplot-call
make %{?_smp_mflags}

%install
cd libqalculate-%{version}
%make_install
rm -f %{buildroot}%{_libdir}/*.la

%post -p /sbin/ldconfig
%postun -p /sbin/ldconfig

%files
%defattr(-,root,root,-)
%license libqalculate-%{version}/COPYING
%{_bindir}/qalc
%{_libdir}/libqalculate.so.*
%{_datadir}/qalculate
%{_mandir}/man1/qalc.1*

%files devel
%defattr(-,root,root,-)
%{_includedir}/libqalculate
%{_libdir}/libqalculate.so
%{_libdir}/pkgconfig/libqalculate.pc

%changelog
* Sun Dec 27 2026 Lukasz Tuz <lukasz@bitsandpixels.io> - 5.13.2-1
- Bump libqalculate to 5.13.2

* Sun Dec 27 2026 Lukasz Tuz <lukasz@bitsandpixels.io> - 5.9.0-1
- Port libqalculate 5.9.0 for Sailfish OS
