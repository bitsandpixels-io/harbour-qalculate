TEMPLATE = app
TARGET = tst_calculatorengine
CONFIG += link_pkgconfig c++17 console
CONFIG -= app_bundle
QT += core concurrent testlib
QT -= gui

PKGCONFIG += libqalculate

DEFINES += QALC_VERSION=\\\"5.9.0\\\"
INCLUDEPATH += ../../qalculate-silica/src

SOURCES += \
    tst_calculatorengine.cpp \
    ../../qalculate-silica/src/calculatorengine.cpp

HEADERS += \
    ../../qalculate-silica/src/calculatorengine.h
