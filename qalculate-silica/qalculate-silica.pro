TARGET = harbour-qalculate

CONFIG += link_pkgconfig sailfishapp c++17
PKGCONFIG += libqalculate
QT += concurrent network

SOURCES += src/main.cpp \
    src/calculatorengine.cpp

HEADERS += src/calculatorengine.h

DISTFILES += qml/harbour-qalculate.qml \
    qml/cover/*.qml \
    qml/pages/*.qml \
    qml/components/*.qml \
    qml/keypads.js \
    rpm/qalculate-silica.spec \
    harbour-qalculate.desktop

SAILFISHAPP_ICONS = 86x86 108x108 128x128 172x172

APP_VERSION = $$cat(../VERSION, lines)
isEmpty(APP_VERSION): error("Missing ../VERSION")
VERSION = $$APP_VERSION

DEFINES += APP_VERSION=\\\"$$APP_VERSION\\\" QALC_VERSION=\\\"5.13.2\\\" APP_TARGET=\\\"$$TARGET\\\"
