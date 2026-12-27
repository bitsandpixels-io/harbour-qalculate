TEMPLATE = app
TARGET = tst_calculatorengine
CONFIG += link_pkgconfig c++17 console
CONFIG -= app_bundle
QT += core concurrent network testlib
QT -= gui

PKGCONFIG += libqalculate

APP_VERSION = $$cat(../../VERSION, lines)
isEmpty(APP_VERSION): error("Missing ../../VERSION")

DEFINES += APP_VERSION=\\\"$$APP_VERSION\\\" QALC_VERSION=\\\"5.13.2\\\"
INCLUDEPATH += ../../qalculate-silica/src

SOURCES += \
    tst_calculatorengine.cpp \
    ../../qalculate-silica/src/calculatorengine.cpp

HEADERS += \
    ../../qalculate-silica/src/calculatorengine.h
