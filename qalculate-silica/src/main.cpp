#include <sailfishapp.h>

#include <QGuiApplication>
#include <QQuickView>
#include <QQmlContext>
#include <QStandardPaths>
#include <QDir>
#include <QtGlobal>

#include "calculatorengine.h"

#ifndef APP_TARGET
#define APP_TARGET "harbour-qalculate"
#endif

int main(int argc, char *argv[])
{
    QGuiApplication *app = SailfishApp::application(argc, argv);
    app->setOrganizationName(QStringLiteral("org.qalculate"));
    app->setApplicationName(QStringLiteral(APP_TARGET));
    app->setApplicationVersion(QStringLiteral(APP_VERSION));

    // Resolve the Sailjail-persisted config path before redirecting XDG dirs
    // for libqalculate's own user definitions and exchange rates.
    const QString configDir = QStandardPaths::writableLocation(QStandardPaths::AppConfigLocation);
    QDir().mkpath(configDir);
    const QString configFile = configDir + QStringLiteral("/" APP_TARGET ".conf");

    const QString base = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation);
    QDir().mkpath(base + QStringLiteral("/data"));
    QDir().mkpath(base + QStringLiteral("/config"));
    QDir().mkpath(base + QStringLiteral("/cache"));
    qputenv("XDG_DATA_HOME", (base + QStringLiteral("/data")).toUtf8());
    qputenv("XDG_CONFIG_HOME", (base + QStringLiteral("/config")).toUtf8());
    qputenv("XDG_CACHE_HOME", (base + QStringLiteral("/cache")).toUtf8());

    CalculatorEngine engine(configFile);

    QQuickView *view = SailfishApp::createView();
    view->rootContext()->setContextProperty(QStringLiteral("Engine"), &engine);
    view->setSource(SailfishApp::pathToMainQml());
    view->show();

    int rc = app->exec();
    delete view;
    delete app;
    return rc;
}
