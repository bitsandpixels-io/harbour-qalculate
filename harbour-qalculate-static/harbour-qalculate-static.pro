TARGET = harbour-qalculate-static

isEmpty(STATIC_PREFIX): error("STATIC_PREFIX must point to the staged static gmp/mpfr/libqalculate prefix")

CONFIG += link_pkgconfig c++17
PKGCONFIG += sailfishapp libxml-2.0 libcurl
QT += quick qml concurrent network

QMAKE_RPATHDIR += /usr/share/$${TARGET}/lib

INCLUDEPATH = $$STATIC_PREFIX/include ../qalculate-silica/src $$INCLUDEPATH
LIBS += $$STATIC_PREFIX/lib/libqalculate.a \
        $$STATIC_PREFIX/lib/libmpfr.a \
        $$STATIC_PREFIX/lib/libgmp.a \
        -lpthread

SOURCES += ../qalculate-silica/src/main.cpp \
    ../qalculate-silica/src/calculatorengine.cpp

HEADERS += ../qalculate-silica/src/calculatorengine.h

OTHER_FILES += rpm/harbour-qalculate-static.spec

APP_VERSION = $$cat(../VERSION, lines)
isEmpty(APP_VERSION): error("Missing ../VERSION")
VERSION = $$APP_VERSION

DEFINES += APP_VERSION=\\\"$$APP_VERSION\\\" QALC_VERSION=\\\"5.13.2\\\" APP_TARGET=\\\"$$TARGET\\\"

target.path = /usr/bin

qml.files = $$_PRO_FILE_PWD_/../qalculate-silica/qml
qml.path = /usr/share/$${TARGET}

desktop.files = $$_PRO_FILE_PWD_/$${TARGET}.desktop
desktop.path = /usr/share/applications

for(size, $$list(86x86 108x108 128x128 172x172)) {
    icon$${size}.files = $$_PRO_FILE_PWD_/../qalculate-silica/icons/$${size}/harbour-qalculate.png
    icon$${size}.path = /usr/share/icons/hicolor/$${size}/apps
    INSTALLS += icon$${size}
}

INSTALLS += target qml desktop
