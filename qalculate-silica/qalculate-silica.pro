TARGET = qalculate-silica

CONFIG += link_pkgconfig sailfishapp c++17
PKGCONFIG += libqalculate
QT += concurrent

SOURCES += src/main.cpp \
    src/calculatorengine.cpp

HEADERS += src/calculatorengine.h

DISTFILES += qml/qalculate-silica.qml \
    qml/cover/*.qml \
    qml/pages/*.qml \
    qml/components/*.qml \
    qml/keypads.js \
    rpm/qalculate-silica.spec \
    qalculate-silica.desktop

SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172

DEFINES += QALC_VERSION=\\\"5.9.0\\\"
