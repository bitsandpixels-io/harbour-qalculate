Name:       harbour-qalculate
Summary:    Qalculate for Sailfish OS
Version:    0.5.1
Release:    1
License:    GPLv2+
URL:        https://github.com/Qalculate/libqalculate
Source0:    %{name}-%{version}.tar.bz2
Requires:   sailfishsilica-qt5 >= 0.10.9
Requires:   harbour-libqalculate >= 5.13.2
Obsoletes:  qalculate-silica <= 0.2.0
BuildRequires:  pkgconfig(sailfishapp) >= 1.0.2
BuildRequires:  pkgconfig(Qt5Core)
BuildRequires:  pkgconfig(Qt5Qml)
BuildRequires:  pkgconfig(Qt5Quick)
BuildRequires:  pkgconfig(Qt5Concurrent)
BuildRequires:  pkgconfig(libqalculate) >= 5.13.1
BuildRequires:  desktop-file-utils

%description
Native Silica front end for the Qalculate! calculation library: general,
scientific, programming and algebra keypads, unit conversion and a
bin/oct/dec/hex number base converter.

%prep
%setup -q -n %{name}-%{version}

%build
rm -f Makefile *.o moc_* qrc_* qalculate-silica harbour-qalculate
%qmake5
%make_build

%install
%qmake5_install
# Sailjail does not expose /usr/share/qalculate to sandboxed apps: bundle the data.
mkdir -p %{buildroot}%{_datadir}/%{name}/qalculate
cp -a %{_datadir}/qalculate/*.xml %{buildroot}%{_datadir}/%{name}/qalculate/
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

* Sun Dec 27 2026 Lukasz Tuz <lukasz@bitsandpixels.io> - 0.5.0-1
- Release 0.5.0

* Sun Dec 27 2026 Lukasz Tuz <lukasz@bitsandpixels.io> - 0.4.0-1
- Release 0.4.0

* Sun Dec 27 2026 Lukasz Tuz <lukasz@bitsandpixels.io> - 0.3.0-1
- Rename packages to harbour-* and upload unzipped RPM artifacts

* Sun Dec 27 2026 Lukasz Tuz <lukasz@bitsandpixels.io> - 0.2.0-1
- Release 0.2.0

* Sun Dec 27 2026 Lukasz Tuz <lukasz@bitsandpixels.io> - 0.1.0-1
- Initial Sailfish OS release with selectable keypads, unit conversion, and number base calculator
