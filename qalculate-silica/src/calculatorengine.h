#ifndef CALCULATORENGINE_H
#define CALCULATORENGINE_H

#include <QNetworkConfigurationManager>
#include <QObject>
#include <QSettings>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <QVariantList>
#include <QVariantMap>

class Calculator;
template <typename T> class QFutureWatcher;

/*
 * Thin QML-friendly wrapper around libqalculate.
 *
 * Phase 1: evaluate(), preview(), history, settings
 * Phase 2: scientific functions are plain Qalculate expressions; angle unit,
 *          precision, notation, fraction and approximation settings
 * Phase 3: unit categories / unit lists / convert() / exchange rates
 * Phase 4: baseConvert() for bin/oct/dec/hex and custom bases
 */
class CalculatorEngine : public QObject
{
    Q_OBJECT
    Q_PROPERTY(int keypad READ keypad WRITE setKeypad NOTIFY keypadChanged)
    Q_PROPERTY(int angleUnit READ angleUnit WRITE setAngleUnit NOTIFY angleUnitChanged)
    Q_PROPERTY(int precision READ precision WRITE setPrecision NOTIFY precisionChanged)
    Q_PROPERTY(int notation READ notation WRITE setNotation NOTIFY notationChanged)
    Q_PROPERTY(int fractions READ fractions WRITE setFractions NOTIFY fractionsChanged)
    Q_PROPERTY(int approximation READ approximation WRITE setApproximation NOTIFY approximationChanged)
    Q_PROPERTY(int outputBase READ outputBase WRITE setOutputBase NOTIFY outputBaseChanged)
    Q_PROPERTY(int progBase READ progBase WRITE setProgBase NOTIFY progBaseChanged)
    Q_PROPERTY(bool keyboardInput READ keyboardInput WRITE setKeyboardInput NOTIFY keyboardInputChanged)
    Q_PROPERTY(double keypadSplit READ keypadSplit WRITE setKeypadSplit NOTIFY keypadSplitChanged)
    Q_PROPERTY(QVariantList enabledKeypads READ enabledKeypads WRITE setEnabledKeypads NOTIFY enabledKeypadsChanged)
    Q_PROPERTY(QVariantList rpnStack READ rpnStack NOTIFY rpnStackChanged)
    Q_PROPERTY(bool canRpnUndo READ canRpnUndo NOTIFY rpnStackChanged)
    Q_PROPERTY(QVariantList history READ history NOTIFY historyChanged)
    Q_PROPERTY(QString lastExpression READ lastExpression NOTIFY lastChanged)
    Q_PROPERTY(QString lastResult READ lastResult NOTIFY lastChanged)
    Q_PROPERTY(QString appVersion READ appVersion CONSTANT)
    Q_PROPERTY(QString version READ version CONSTANT)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(bool online READ online NOTIFY onlineChanged)

public:
    explicit CalculatorEngine(const QString &configFile = QString(), QObject *parent = nullptr);
    ~CalculatorEngine();

    int keypad() const { return m_keypad; }
    int angleUnit() const { return m_angleUnit; }
    int precision() const { return m_precision; }
    int notation() const { return m_notation; }
    int fractions() const { return m_fractions; }
    int approximation() const { return m_approximation; }
    int outputBase() const { return m_outputBase; }
    int progBase() const { return m_progBase; }
    bool keyboardInput() const { return m_keyboardInput; }
    double keypadSplit() const { return m_keypadSplit; }
    QVariantList enabledKeypads() const;
    QVariantList rpnStack() const { return m_rpnStack; }
    bool canRpnUndo() const { return !m_rpnUndo.isEmpty(); }
    QVariantList history() const { return m_history; }
    QString lastExpression() const { return m_lastExpression; }
    QString lastResult() const { return m_lastResult; }
    QString appVersion() const;
    QString version() const;
    bool busy() const { return m_busy; }
    bool online() const;

    void setKeypad(int v);
    void setAngleUnit(int v);
    void setPrecision(int v);
    void setNotation(int v);
    void setFractions(int v);
    void setApproximation(int v);
    void setOutputBase(int v);
    void setProgBase(int v);
    void setKeyboardInput(bool v);
    void setKeypadSplit(double v);
    void setEnabledKeypads(const QVariantList &modes);
    Q_INVOKABLE bool isKeypadEnabled(int index) const;
    Q_INVOKABLE void setKeypadEnabled(int index, bool enabled);

    // Evaluates and records into history. Returns {ok, result, parsed, error, warnings}
    Q_INVOKABLE QVariantMap evaluate(const QString &expression);
    // Quick, silent evaluation for live preview. Returns "" when not computable.
    Q_INVOKABLE QString preview(const QString &expression);
    Q_INVOKABLE void clearHistory();
    Q_INVOKABLE void requestExpression(const QString &expression);

    // RPN stack operations (1-based index; index <= 0 targets top / whole-stack rotate)
    Q_INVOKABLE QVariantMap rpnPush(const QString &expression);
    Q_INVOKABLE QVariantMap rpnReplace(int index, const QString &expression);
    Q_INVOKABLE QVariantMap rpnApplyBinary(const QString &opName, const QString &pendingExpr = QString());
    Q_INVOKABLE QVariantMap rpnApplyUnary(const QString &opName, const QString &pendingExpr = QString());
    Q_INVOKABLE int rpnMoveUp(int index = -1);
    Q_INVOKABLE int rpnMoveDown(int index = -1);
    Q_INVOKABLE int rpnSwap(int index = -1);
    Q_INVOKABLE void rpnDuplicate(int index = -1);
    Q_INVOKABLE void rpnDelete(int index = -1);
    Q_INVOKABLE void rpnClear();
    Q_INVOKABLE void rpnUndo();

    // Units
    Q_INVOKABLE QVariantList unitCategories();
    Q_INVOKABLE QVariantList unitsInCategory(const QString &category);
    Q_INVOKABLE QVariantMap convert(const QString &value, const QString &from, const QString &to);
    Q_INVOKABLE bool canUpdateRates();
    Q_INVOKABLE void updateExchangeRates();

    // Bases
    Q_INVOKABLE QVariantList baseConvert(const QString &expression, int fromBase, int customBase);
    Q_INVOKABLE QString group(const QString &digits, int size) const;

signals:
    void keypadChanged();
    void angleUnitChanged();
    void precisionChanged();
    void notationChanged();
    void fractionsChanged();
    void approximationChanged();
    void outputBaseChanged();
    void progBaseChanged();
    void keyboardInputChanged();
    void keypadSplitChanged();
    void enabledKeypadsChanged();
    void rpnStackChanged();
    void historyChanged();
    void lastChanged();
    void busyChanged();
    void onlineChanged();
    void expressionRequested(const QString &expression);
    void exchangeRatesUpdated(bool ok);

private:
    struct RunResult {
        bool ok = false;
        QString result;
        QString parsed;
        QString error;
        QStringList warnings;
    };
    RunResult run(const QString &expression, int timeoutMs, int inputBase, int outputBase,
                  bool unicode, bool formatForBase, bool mixedUnits = true);
    void saveHistory();
    void loadHistory();
    void loadEnabledKeypads();
    void saveEnabledKeypads();
    void rebuildRpnStackView();
    void pushRpnUndo();
    QStringList serializeRpnStack() const;
    void restoreRpnStack(const QStringList &items);
    void saveRpnStack();
    void loadRpnStack();

    Calculator *m_calc;
    QSettings m_settings;
    QNetworkConfigurationManager m_netManager;
    QFutureWatcher<bool> *m_ratesWatcher;
    int m_keypad;
    int m_angleUnit;
    int m_precision;
    int m_notation;
    int m_fractions;
    int m_approximation;
    int m_outputBase;
    int m_progBase;
    bool m_keyboardInput;
    double m_keypadSplit;
    QTimer m_splitSaveTimer;
    QList<int> m_enabledKeypads;
    QVariantList m_rpnStack;
    QList<QStringList> m_rpnUndo;
    bool m_busy;
    QVariantList m_history;
    QString m_lastExpression;
    QString m_lastResult;
};

#endif
