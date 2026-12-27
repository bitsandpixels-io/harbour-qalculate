#include <QtTest>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QDir>

#include "calculatorengine.h"

class TestCalculatorEngine : public QObject
{
    Q_OBJECT

private:
    QString makeConfigPath(QTemporaryDir &dir)
    {
        return dir.path() + QStringLiteral("/qalculate-silica.conf");
    }

private slots:
    void basicEvaluationAndPreview()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        CalculatorEngine engine(makeConfigPath(dir));

        QVariantMap res = engine.evaluate(QStringLiteral("2 + 3 * 4"));
        QVERIFY(res["ok"].toBool());
        QCOMPARE(res["result"].toString(), QStringLiteral("14"));
        QCOMPARE(engine.appVersion(), QStringLiteral(APP_VERSION));
        QCOMPARE(engine.version(), QStringLiteral(QALC_VERSION));
        QCOMPARE(engine.lastExpression(), QStringLiteral("2 + 3 * 4"));
        QCOMPARE(engine.lastResult(), QStringLiteral("14"));

        QCOMPARE(engine.preview(QStringLiteral("6 * 7")), QStringLiteral("42"));
        QCOMPARE(engine.preview(QStringLiteral("   ")), QString());

        QVariantMap empty = engine.evaluate(QStringLiteral("   "));
        QVERIFY(!empty["ok"].toBool());
    }

    void historyAndPersistence()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const QString conf = makeConfigPath(dir);

        {
            CalculatorEngine engine(conf);
            QSignalSpy histSpy(&engine, &CalculatorEngine::historyChanged);
            QSignalSpy reqSpy(&engine, &CalculatorEngine::expressionRequested);

            QVERIFY(engine.evaluate(QStringLiteral("1+1"))["ok"].toBool());
            QVERIFY(engine.evaluate(QStringLiteral("2*3"))["ok"].toBool());
            QCOMPARE(histSpy.count(), 2);
            QCOMPARE(engine.history().size(), 2);
            QCOMPARE(engine.history().first().toMap()["result"].toString(), QStringLiteral("6"));

            engine.requestExpression(QStringLiteral("9+9"));
            QCOMPARE(reqSpy.count(), 1);
            QCOMPARE(reqSpy.takeFirst().at(0).toString(), QStringLiteral("9+9"));
        }

        // Reload from persisted settings
        {
            CalculatorEngine reloaded(conf);
            QCOMPARE(reloaded.history().size(), 2);
            QCOMPARE(reloaded.lastExpression(), QStringLiteral("2*3"));
            QCOMPARE(reloaded.lastResult(), QStringLiteral("6"));

            reloaded.clearHistory();
            QCOMPARE(reloaded.history().size(), 0);
        }

        CalculatorEngine afterClear(conf);
        QCOMPARE(afterClear.history().size(), 0);
    }

    void settingsAngleUnits()
    {
        QTemporaryDir dir;
        CalculatorEngine engine(makeConfigPath(dir));

        // 0 = Degrees
        engine.setAngleUnit(0);
        QCOMPARE(engine.evaluate(QStringLiteral("sin(30)"))["result"].toString(), QStringLiteral("0.5"));

        // 1 = Radians
        engine.setAngleUnit(1);
        QCOMPARE(engine.evaluate(QStringLiteral("sin(pi / 6)"))["result"].toString(), QStringLiteral("0.5"));

        // 2 = Gradians
        engine.setAngleUnit(2);
        QCOMPARE(engine.evaluate(QStringLiteral("sin(100)"))["result"].toString(), QStringLiteral("1"));
    }

    void settingsPrecisionAndNotation()
    {
        QTemporaryDir dir;
        CalculatorEngine engine(makeConfigPath(dir));

        // Precision clamping [2, 100]
        engine.setPrecision(1);
        QCOMPARE(engine.precision(), 2);
        engine.setPrecision(250);
        QCOMPARE(engine.precision(), 100);

        engine.setPrecision(5);
        QString pi5 = engine.evaluate(QStringLiteral("pi"))["result"].toString();
        engine.setPrecision(25);
        QString pi25 = engine.evaluate(QStringLiteral("pi"))["result"].toString();
        QVERIFY(pi25.length() > pi5.length());
        QVERIFY2(pi25.startsWith(QStringLiteral("3.14159265358979323846")), qPrintable(pi25));

        // Notation: 0=Auto, 1=Scientific, 2=Engineering, 3=Plain
        engine.setPrecision(16);
        engine.setNotation(1);
        QString sci = engine.evaluate(QStringLiteral("1234"))["result"].toString();
        QVERIFY2(sci.contains(QLatin1Char('E')) || sci.contains(QStringLiteral("10^")) || sci.contains(QStringLiteral("×")),
                 qPrintable(sci));

        engine.setNotation(2);
        QString eng = engine.evaluate(QStringLiteral("12345"))["result"].toString();
        QVERIFY2(eng.contains(QStringLiteral("12.345")), qPrintable(eng));

        engine.setNotation(3);
        QCOMPARE(engine.evaluate(QStringLiteral("1000000"))["result"].toString(), QStringLiteral("1000000"));
    }

    void settingsFractionsAndApproximation()
    {
        QTemporaryDir dir;
        CalculatorEngine engine(makeConfigPath(dir));

        // Fractions: 0=Decimal, 2=Fraction, 3=Mixed
        engine.setFractions(0);
        QVERIFY(engine.evaluate(QStringLiteral("1/4"))["result"].toString().contains(QStringLiteral("0.25")));

        engine.setFractions(2);
        QCOMPARE(engine.evaluate(QStringLiteral("1/2 + 1/3"))["result"].toString(),
                 QString(QStringLiteral("5 ") + QChar(0x2215) + QStringLiteral(" 6")));

        engine.setFractions(3);
        QString mixed = engine.evaluate(QStringLiteral("7/3"))["result"].toString();
        QVERIFY2(mixed.contains(QStringLiteral("2")) && mixed.contains(QStringLiteral("1")) && mixed.contains(QStringLiteral("3")),
                 qPrintable(mixed));

        // Approximation: 0=Exact, 2=Approximate
        engine.setFractions(0);
        engine.setApproximation(0);
        QString exact = engine.evaluate(QStringLiteral("sqrt(2)"))["result"].toString();
        QVERIFY2(exact.contains(QStringLiteral("√")) || exact.contains(QStringLiteral("sqrt")),
                 qPrintable(exact));

        engine.setApproximation(2);
        QString approx = engine.evaluate(QStringLiteral("sqrt(2)"))["result"].toString();
        QVERIFY2(approx.startsWith(QStringLiteral("1.4142")), qPrintable(approx));
    }

    void settingsOutputBaseAndProgrammingMode()
    {
        QTemporaryDir dir;
        CalculatorEngine engine(makeConfigPath(dir));

        // Output base in General keypad (keypad 0): input stays base 10
        engine.setKeypad(0);
        engine.setOutputBase(16);
        QCOMPARE(engine.evaluate(QStringLiteral("255"))["result"].toString(), QStringLiteral("0xFF"));
        engine.setOutputBase(2);
        QCOMPARE(engine.evaluate(QStringLiteral("10"))["result"].toString(), QStringLiteral("0000 1010"));
        engine.setOutputBase(8);
        QCOMPARE(engine.evaluate(QStringLiteral("64"))["result"].toString(), QStringLiteral("0100"));
        engine.setOutputBase(10);

        // Programming keypad (keypad 2): progBase drives both input and output base
        engine.setKeypad(2);
        engine.setProgBase(16);
        QCOMPARE(engine.evaluate(QStringLiteral("FF + 1"))["result"].toString(), QStringLiteral("0x100"));
        engine.setProgBase(2);
        QCOMPARE(engine.evaluate(QStringLiteral("1010 + 11"))["result"].toString(), QStringLiteral("0000 1101"));
        engine.setProgBase(8);
        QCOMPARE(engine.evaluate(QStringLiteral("77 + 1"))["result"].toString(), QStringLiteral("0100"));

        // Switching back to General keeps outputBase=10
        engine.setKeypad(0);
        QCOMPARE(engine.evaluate(QStringLiteral("10 + 10"))["result"].toString(), QStringLiteral("20"));
    }

    void settingsKeyboardInputAndPersistence()
    {
        QTemporaryDir dir;
        const QString conf = makeConfigPath(dir);

        {
            CalculatorEngine engine(conf);
            QSignalSpy kbSpy(&engine, &CalculatorEngine::keyboardInputChanged);
            QCOMPARE(engine.keyboardInput(), false);

            engine.setKeyboardInput(true);
            QCOMPARE(engine.keyboardInput(), true);
            QCOMPARE(kbSpy.count(), 1);

            // Setting same value does not emit
            engine.setKeyboardInput(true);
            QCOMPARE(kbSpy.count(), 1);

            engine.setAngleUnit(1);
            engine.setPrecision(20);
            engine.setNotation(2);
            engine.setFractions(2);
            engine.setApproximation(0);
            engine.setOutputBase(16);
            engine.setKeypad(1);
        }

        CalculatorEngine reloaded(conf);
        QCOMPARE(reloaded.keyboardInput(), true);
        QCOMPARE(reloaded.angleUnit(), 1);
        QCOMPARE(reloaded.precision(), 20);
        QCOMPARE(reloaded.notation(), 2);
        QCOMPARE(reloaded.fractions(), 2);
        QCOMPARE(reloaded.approximation(), 0);
        QCOMPARE(reloaded.outputBase(), 16);
        QCOMPARE(reloaded.keypad(), 1);
    }

    void unitConversions()
    {
        QTemporaryDir dir;
        CalculatorEngine engine(makeConfigPath(dir));

        QVariantList cats = engine.unitCategories();
        QVERIFY(!cats.isEmpty());

        QVariantList lengthUnits = engine.unitsInCategory(QStringLiteral("Length"));
        QVERIFY(!lengthUnits.isEmpty());

        QVariantMap cmToM = engine.convert(QStringLiteral("250"), QStringLiteral("cm"), QStringLiteral("m"));
        QVERIFY(cmToM["ok"].toBool());
        QCOMPARE(cmToM["result"].toString(), QStringLiteral("2.5 m"));

        QVariantMap mToFt = engine.convert(QStringLiteral("1"), QStringLiteral("m"), QStringLiteral("ft"));
        QVERIFY(mToFt["ok"].toBool());
        QVERIFY(mToFt["result"].toString().endsWith(QStringLiteral(" ft")));
        QVERIFY(!mToFt["result"].toString().contains(QStringLiteral("in")));

        QVariantMap empty = engine.convert(QString(), QStringLiteral("m"), QStringLiteral("ft"));
        QVERIFY(!empty["ok"].toBool());
    }

    void numberBaseConversions()
    {
        QTemporaryDir dir;
        CalculatorEngine engine(makeConfigPath(dir));

        QCOMPARE(engine.group(QStringLiteral("11111111"), 4), QStringLiteral("1111 1111"));
        QCOMPARE(engine.group(QStringLiteral("-101010.5"), 4), QStringLiteral("-10 1010.5"));

        QVariantList rows = engine.baseConvert(QStringLiteral("255"), 10, 3);
        QCOMPARE(rows.size(), 5);
        QCOMPARE(rows[0].toMap()["grouped"].toString(), QStringLiteral("1111 1111"));
        QCOMPARE(rows[1].toMap()["value"].toString(), QStringLiteral("377"));
        QCOMPARE(rows[2].toMap()["value"].toString(), QStringLiteral("255"));
        QCOMPARE(rows[3].toMap()["value"].toString(), QStringLiteral("FF"));
        QCOMPARE(rows[4].toMap()["label"].toString(), QStringLiteral("Base 3"));
        QCOMPARE(rows[4].toMap()["value"].toString(), QStringLiteral("100110"));

        QVariantList hexExpr = engine.baseConvert(QStringLiteral("FF + 1"), 16, 10);
        QCOMPARE(hexExpr.size(), 4);
        QCOMPARE(hexExpr[2].toMap()["value"].toString(), QStringLiteral("256"));
    }

    void dateTimeCalculations()
    {
        QTemporaryDir dir;
        CalculatorEngine engine(makeConfigPath(dir));
        engine.setKeypad(4); // Date & time

        QCOMPARE(engine.evaluate(QStringLiteral("date(2026, 12, 27)"))["result"].toString(),
                 QStringLiteral("\"2026-12-27\""));
        QCOMPARE(engine.evaluate(QStringLiteral("addDays(\"2026-12-27\", 10)"))["result"].toString(),
                 QStringLiteral("\"2027-01-06\""));
        QCOMPARE(engine.evaluate(QStringLiteral("days(\"2026-01-01\", \"2026-12-31\")"))["result"].toString(),
                 QStringLiteral("364"));
        QCOMPARE(engine.evaluate(QStringLiteral("week(\"2026-12-27\")"))["result"].toString(),
                 QStringLiteral("52"));
        QCOMPARE(engine.evaluate(QStringLiteral("weekday(\"2026-12-27\")"))["result"].toString(),
                 QStringLiteral("7"));
        QCOMPARE(engine.evaluate(QStringLiteral("stamptodate(1700000000) to utc"))["result"].toString(),
                 QStringLiteral("\"2023-11-14T22:13:20Z\""));
        QVERIFY(engine.evaluate(QStringLiteral("timestamp(today)"))["ok"].toBool());
        QVERIFY(engine.evaluate(QStringLiteral("now to utc"))["result"].toString().endsWith(QStringLiteral("Z\"")));
    }

    void offlineGracefulDegradation()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());

        // Case 1: Explicit offline environment (QALC_OFFLINE=1)
        qputenv("QALC_OFFLINE", "1");
        {
            CalculatorEngine offline(makeConfigPath(dir));
            QCOMPARE(offline.online(), false);
            QCOMPARE(offline.canUpdateRates(), false);

            QSignalSpy rateSpy(&offline, &CalculatorEngine::exchangeRatesUpdated);
            offline.updateExchangeRates();
            QTRY_COMPARE_WITH_TIMEOUT(rateSpy.count(), 1, 2000);
            QCOMPARE(rateSpy.takeFirst().at(0).toBool(), false);
            QCOMPARE(offline.busy(), false);

            // Every other feature continues working offline
            QCOMPARE(offline.evaluate(QStringLiteral("7 * 8"))["result"].toString(), QStringLiteral("56"));
            QCOMPARE(offline.evaluate(QStringLiteral("sin(30)"))["result"].toString(), QStringLiteral("0.5"));
            QCOMPARE(offline.evaluate(QStringLiteral("date(2026, 12, 27)"))["result"].toString(),
                     QStringLiteral("\"2026-12-27\""));
            QCOMPARE(offline.convert(QStringLiteral("100"), QStringLiteral("cm"), QStringLiteral("m"))["result"].toString(),
                     QStringLiteral("1 m"));
            QCOMPARE(offline.baseConvert(QStringLiteral("255"), 10, 16)[3].toMap()["value"].toString(),
                     QStringLiteral("FF"));
        }
        qunsetenv("QALC_OFFLINE");

        // Case 2: Network unreachable when curl tries to fetch (blocked proxy)
        qputenv("all_proxy", "http://127.0.0.1:1");
        qputenv("https_proxy", "http://127.0.0.1:1");
        {
            CalculatorEngine unreachable(makeConfigPath(dir));
            if (unreachable.canUpdateRates()) {
                QSignalSpy rateSpy(&unreachable, &CalculatorEngine::exchangeRatesUpdated);
                unreachable.updateExchangeRates();
                QTRY_COMPARE_WITH_TIMEOUT(rateSpy.count(), 1, 15000);
                QCOMPARE(rateSpy.takeFirst().at(0).toBool(), false);
                QCOMPARE(unreachable.busy(), false);
            }
            QCOMPARE(unreachable.evaluate(QStringLiteral("2 + 3"))["result"].toString(), QStringLiteral("5"));
            QCOMPARE(unreachable.convert(QStringLiteral("1"), QStringLiteral("m"), QStringLiteral("ft"))["ok"].toBool(),
                     true);
        }
        qunsetenv("all_proxy");
        qunsetenv("https_proxy");
    }

    void keypadSplitPersistence()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const QString cfg = makeConfigPath(dir);

        {
            CalculatorEngine engine(cfg);
            QCOMPARE(engine.keypadSplit(), 0.45);

            engine.setKeypadSplit(0.10);
            QCOMPARE(engine.keypadSplit(), 0.30);

            engine.setKeypadSplit(0.95);
            QCOMPARE(engine.keypadSplit(), 0.65);

            engine.setKeypadSplit(0.52);
            QCOMPARE(engine.keypadSplit(), 0.52);
        }

        CalculatorEngine reloaded(cfg);
        QCOMPARE(reloaded.keypadSplit(), 0.52);
    }

    void displayedKeypadModesSelectionAndPersistence()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const QString cfg = makeConfigPath(dir);

        {
            CalculatorEngine engine(cfg);
            QCOMPARE(engine.enabledKeypads().size(), 7);
            for (int i = 0; i < 7; ++i)
                QCOMPARE(engine.isKeypadEnabled(i), true);

            engine.setKeypad(6);
            QCOMPARE(engine.keypad(), 6);

            // Disabling the currently active mode falls back to the first enabled mode.
            engine.setKeypadEnabled(6, false);
            QCOMPARE(engine.isKeypadEnabled(6), false);
            QCOMPARE(engine.keypad(), 0);

            // Selecting a disabled mode is ignored.
            engine.setKeypad(6);
            QCOMPARE(engine.keypad(), 0);

            // Disable modes until only 5 (Basic) and 6 (RPN) remain; re-enable RPN first.
            engine.setKeypadEnabled(6, true);
            for (int i = 0; i <= 4; ++i)
                engine.setKeypadEnabled(i, false);
            QCOMPARE(engine.enabledKeypads(), QVariantList({5, 6}));
            QCOMPARE(engine.keypad(), 5);

            engine.setKeypadEnabled(5, false);
            QCOMPARE(engine.enabledKeypads(), QVariantList({6}));
            QCOMPARE(engine.keypad(), 6);

            // Cannot disable the last remaining enabled keypad mode.
            engine.setKeypadEnabled(6, false);
            QCOMPARE(engine.enabledKeypads(), QVariantList({6}));
            QCOMPARE(engine.keypad(), 6);
        }

        CalculatorEngine reloaded(cfg);
        QCOMPARE(reloaded.enabledKeypads(), QVariantList({6}));
        QCOMPARE(reloaded.keypad(), 6);
    }

    void rpnStackOperationsAndPersistence()
    {
        QTemporaryDir dir;
        QVERIFY(dir.isValid());
        const QString cfg = makeConfigPath(dir);

        {
            CalculatorEngine engine(cfg);
            QVERIFY(engine.rpnStack().isEmpty());

            QCOMPARE(engine.rpnPush(QStringLiteral("5"))["ok"].toBool(), true);
            QCOMPARE(engine.rpnPush(QStringLiteral("2"))["ok"].toBool(), true);
            QCOMPARE(engine.rpnPush(QStringLiteral("3 * x"))["ok"].toBool(), true);
            QCOMPARE(engine.rpnPush(QStringLiteral("535 m"))["top"].toString(), QStringLiteral("535 m"));
            QCOMPARE(engine.rpnStack().size(), 4);
            QCOMPARE(engine.rpnStack()[0].toMap()["index"].toInt(), 1);
            QCOMPARE(engine.rpnStack()[0].toMap()["value"].toString(), QStringLiteral("535 m"));
            QCOMPARE(engine.rpnStack()[1].toMap()["value"].toString(), QStringLiteral("3x"));
            QCOMPARE(engine.rpnStack()[2].toMap()["value"].toString(), QStringLiteral("2"));
            QCOMPARE(engine.rpnStack()[3].toMap()["value"].toString(), QStringLiteral("5"));

            // Swap & Undo
            engine.rpnSwap(-1);
            QCOMPARE(engine.rpnStack()[0].toMap()["value"].toString(), QStringLiteral("3x"));
            QCOMPARE(engine.rpnStack()[1].toMap()["value"].toString(), QStringLiteral("535 m"));
            QCOMPARE(engine.canRpnUndo(), true);
            engine.rpnUndo();
            QCOMPARE(engine.rpnStack()[0].toMap()["value"].toString(), QStringLiteral("535 m"));

            // Move selected register up/down
            QCOMPARE(engine.rpnMoveUp(3), 2);
            QCOMPARE(engine.rpnStack()[1].toMap()["value"].toString(), QStringLiteral("2"));
            QCOMPARE(engine.rpnMoveDown(2), 3);
            QCOMPARE(engine.rpnStack()[2].toMap()["value"].toString(), QStringLiteral("2"));

            // Duplicate, delete, replace, arithmetic ops (with and without pending expression)
            engine.rpnClear();
            QCOMPARE(engine.rpnStack().size(), 0);
            QCOMPARE(engine.rpnPush(QStringLiteral("10"))["ok"].toBool(), true);
            QCOMPARE(engine.rpnPush(QStringLiteral("3"))["ok"].toBool(), true);
            QCOMPARE(engine.rpnApplyBinary(QStringLiteral("sub"))["top"].toString(), QStringLiteral("7"));
            QCOMPARE(engine.rpnApplyBinary(QStringLiteral("add"), QStringLiteral("2"))["top"].toString(),
                     QStringLiteral("9"));
            QCOMPARE(engine.rpnApplyUnary(QStringLiteral("sqrt"))["top"].toString(), QStringLiteral("3"));
            engine.rpnDuplicate(1);
            QCOMPARE(engine.rpnStack().size(), 2);
            QCOMPARE(engine.rpnApplyBinary(QStringLiteral("mul"))["top"].toString(), QStringLiteral("9"));
            QCOMPARE(engine.rpnApplyUnary(QStringLiteral("neg"))["top"].toString(), QStringLiteral("−9"));
            QCOMPARE(engine.rpnReplace(1, QStringLiteral("4"))["top"].toString(), QStringLiteral("4"));
            QCOMPARE(engine.rpnApplyUnary(QStringLiteral("inv"))["top"].toString(), QStringLiteral("0.25"));

            // Sum entire stack
            QCOMPARE(engine.rpnPush(QStringLiteral("1.75"))["ok"].toBool(), true);
            QCOMPARE(engine.rpnPush(QStringLiteral("8"))["ok"].toBool(), true);
            QCOMPARE(engine.rpnApplyUnary(QStringLiteral("sum"))["top"].toString(), QStringLiteral("10"));
            QCOMPARE(engine.rpnStack().size(), 1);
        }

        CalculatorEngine reloaded(cfg);
        QCOMPARE(reloaded.rpnStack().size(), 1);
        QCOMPARE(reloaded.rpnStack()[0].toMap()["value"].toString(), QStringLiteral("10"));
    }
};

QTEST_MAIN(TestCalculatorEngine)
#include "tst_calculatorengine.moc"
