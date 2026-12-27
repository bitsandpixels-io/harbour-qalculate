#include "calculatorengine.h"

#include <libqalculate/qalculate.h>

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QtConcurrent>
#include <QFutureWatcher>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QCoreApplication>
#include <QTimer>
#include <algorithm>
#include <set>

static const int MaxHistory = 200;

static double clampKeypadSplit(double v)
{
    return std::max(0.30, std::min(v, 0.65));
}

CalculatorEngine::CalculatorEngine(const QString &configFile, QObject *parent)
    : QObject(parent)
    , m_calc(nullptr)
    , m_settings(configFile.isEmpty() ? QSettings() : QSettings(configFile, QSettings::IniFormat))
    , m_netManager(this)
    , m_ratesWatcher(nullptr)
    , m_splitSaveTimer(this)
    , m_busy(false)
{
    m_keypad = m_settings.value("keypad", 0).toInt();
    m_angleUnit = m_settings.value("angleUnit", 0).toInt();
    m_precision = m_settings.value("precision", 16).toInt();
    m_notation = m_settings.value("notation", 0).toInt();
    m_fractions = m_settings.value("fractions", 0).toInt();
    m_approximation = m_settings.value("approximation", 1).toInt();
    m_outputBase = m_settings.value("outputBase", 10).toInt();
    m_progBase = m_settings.value("progBase", 10).toInt();
    m_keyboardInput = m_settings.value("keyboardInput", false).toBool();
    bool splitOk = false;
    double savedSplit = m_settings.value("keypadSplit", 0.45).toDouble(&splitOk);
    m_keypadSplit = clampKeypadSplit(splitOk ? savedSplit : 0.45);

    m_splitSaveTimer.setSingleShot(true);
    connect(&m_splitSaveTimer, &QTimer::timeout, this, [this]() {
        m_settings.sync();
    });

    connect(&m_netManager, &QNetworkConfigurationManager::onlineStateChanged,
            this, [this](bool) { emit onlineChanged(); });

    m_calc = new Calculator();
    m_calc->useDecimalPoint(false);
    m_calc->setPrecision(m_precision);
    // Sailjail hides /usr/share/qalculate, so the app ships its own copy of the
    // definitions next to its QML files. Fall back to the system location.
    const QDir bundled(QCoreApplication::applicationDirPath() + QStringLiteral("/../share/harbour-qalculate/qalculate"));
    if (bundled.exists(QStringLiteral("units.xml"))) {
        // Seed baseline exchange rates into local data dir if none are cached yet
        // so offline currency conversion still works inside Sailjail.
        const QString localRates = QString::fromStdString(m_calc->getExchangeRatesFileName(1));
        if (!localRates.isEmpty() && !QFile::exists(localRates) && bundled.exists(QStringLiteral("eurofxref-daily.xml"))) {
            QDir().mkpath(QFileInfo(localRates).absolutePath());
            QFile::copy(bundled.absoluteFilePath(QStringLiteral("eurofxref-daily.xml")), localRates);
        }
        const char *files[] = { "prefixes.xml", "currencies.xml", "units.xml", "functions.xml",
                                "datasets.xml", "variables.xml" };
        m_calc->loadExchangeRates();
        for (const char *f : files)
            m_calc->loadDefinitions(bundled.absoluteFilePath(QString::fromLatin1(f)).toUtf8().constData(), false);
    } else {
        m_calc->loadExchangeRates();
        m_calc->loadGlobalDefinitions();
    }
    m_calc->loadLocalDefinitions();

    loadHistory();
}

CalculatorEngine::~CalculatorEngine()
{
    if (m_splitSaveTimer.isActive()) {
        m_splitSaveTimer.stop();
        m_settings.sync();
    }
    if (m_ratesWatcher) {
        if (m_ratesWatcher->isRunning())
            m_ratesWatcher->waitForFinished();
        delete m_ratesWatcher;
    }
    delete m_calc;
}

QString CalculatorEngine::appVersion() const
{
    return QStringLiteral(APP_VERSION);
}

QString CalculatorEngine::version() const
{
    return QStringLiteral(QALC_VERSION);
}

#define SETTER(Type, name, Name, key)                  \
    void CalculatorEngine::set##Name(Type v)           \
    {                                                  \
        if (m_##name == v) return;                     \
        m_##name = v;                                  \
        m_settings.setValue(key, v); m_settings.sync();  \
        emit name##Changed();                          \
    }

SETTER(int, keypad, Keypad, "keypad")
SETTER(int, angleUnit, AngleUnit, "angleUnit")
SETTER(int, notation, Notation, "notation")
SETTER(int, fractions, Fractions, "fractions")
SETTER(int, approximation, Approximation, "approximation")
SETTER(int, outputBase, OutputBase, "outputBase")
SETTER(int, progBase, ProgBase, "progBase")
SETTER(bool, keyboardInput, KeyboardInput, "keyboardInput")

void CalculatorEngine::setPrecision(int v)
{
    v = std::max(2, std::min(v, 100));
    if (m_precision == v) return;
    m_precision = v;
    m_calc->setPrecision(v);
    m_settings.setValue("precision", v);
    m_settings.sync();
    emit precisionChanged();
}

void CalculatorEngine::setKeypadSplit(double v)
{
    v = std::round(clampKeypadSplit(v) * 100.0) / 100.0;
    if (std::abs(m_keypadSplit - v) < 1e-4)
        return;
    m_keypadSplit = v;
    emit keypadSplitChanged();
    m_settings.setValue("keypadSplit", m_keypadSplit);
    m_splitSaveTimer.start(150);
}

CalculatorEngine::RunResult CalculatorEngine::run(const QString &expression, int timeoutMs,
                                                  int inputBase, int outputBase,
                                                  bool unicode, bool formatForBase, bool mixedUnits)
{
    RunResult r;
    EvaluationOptions eo = default_user_evaluation_options;
    eo.parse_options.base = inputBase;
    if (!mixedUnits)
        eo.mixed_units_conversion = MIXED_UNITS_CONVERSION_NONE;
    switch (m_angleUnit) {
    case 1: eo.parse_options.angle_unit = ANGLE_UNIT_RADIANS; break;
    case 2: eo.parse_options.angle_unit = ANGLE_UNIT_GRADIANS; break;
    default: eo.parse_options.angle_unit = ANGLE_UNIT_DEGREES; break;
    }
    switch (m_approximation) {
    case 0: eo.approximation = APPROXIMATION_EXACT; break;
    case 2: eo.approximation = APPROXIMATION_APPROXIMATE; break;
    default: eo.approximation = APPROXIMATION_TRY_EXACT; break;
    }

    PrintOptions po = default_print_options;
    po.interval_display = INTERVAL_DISPLAY_SIGNIFICANT_DIGITS;
    po.base = outputBase;
    po.base_display = (outputBase != 10 && !formatForBase) ? BASE_DISPLAY_NORMAL : BASE_DISPLAY_NONE;
    po.use_unicode_signs = unicode;
    po.lower_case_numbers = false;
    switch (m_notation) {
    case 1: po.min_exp = EXP_SCIENTIFIC; break;
    case 2: po.min_exp = EXP_BASE_3; break;
    case 3: po.min_exp = EXP_NONE; break;
    default: po.min_exp = EXP_PRECISION; break;
    }
    switch (m_fractions) {
    case 1: po.number_fraction_format = FRACTION_DECIMAL_EXACT; break;
    case 2: po.number_fraction_format = FRACTION_FRACTIONAL; break;
    case 3: po.number_fraction_format = FRACTION_COMBINED; break;
    default: po.number_fraction_format = FRACTION_DECIMAL; break;
    }

    m_calc->clearMessages();
    std::string str = m_calc->unlocalizeExpression(expression.toStdString(), eo.parse_options);
    std::string parsed;
    std::string res = m_calc->calculateAndPrint(str, timeoutMs, eo, po, &parsed);

    bool hasError = false;
    for (CalculatorMessage *m = m_calc->message(); m; m = m_calc->nextMessage()) {
        QString text = QString::fromStdString(m->message());
        if (m->type() == MESSAGE_ERROR) {
            hasError = true;
            if (!r.error.isEmpty()) r.error += QLatin1Char('\n');
            r.error += text;
        } else {
            r.warnings << text;
        }
    }
    r.result = QString::fromStdString(res);
    r.parsed = QString::fromStdString(parsed);
    r.ok = !res.empty() && !hasError;
    if (!r.ok && r.error.isEmpty()) r.error = tr("Could not calculate");
    return r;
}

QVariantMap CalculatorEngine::evaluate(const QString &expression)
{
    QVariantMap out;
    const QString expr = expression.trimmed();
    if (expr.isEmpty()) {
        out["ok"] = false;
        out["error"] = QString();
        return out;
    }
    const int inBase = (m_keypad == 2) ? m_progBase : 10;
    const int outBase = (m_keypad == 2) ? m_progBase : m_outputBase;
    RunResult r = run(expr, 4000, inBase, outBase, true, false);
    out["ok"] = r.ok;
    out["result"] = r.result;
    out["parsed"] = r.parsed;
    out["error"] = r.error;
    out["warnings"] = r.warnings;
    if (r.ok) {
        m_lastExpression = expr;
        m_lastResult = r.result;
        emit lastChanged();
        QVariantMap h;
        h["expression"] = expr;
        h["result"] = r.result;
        h["time"] = (qint64)QDateTime::currentDateTime().toTime_t();
        m_history.prepend(h);
        while (m_history.size() > MaxHistory) m_history.removeLast();
        saveHistory();
        emit historyChanged();
    }
    return out;
}

QString CalculatorEngine::preview(const QString &expression)
{
    const QString expr = expression.trimmed();
    if (expr.isEmpty()) return QString();
    const int inBase = (m_keypad == 2) ? m_progBase : 10;
    const int outBase = (m_keypad == 2) ? m_progBase : m_outputBase;
    RunResult r = run(expr, 150, inBase, outBase, true, false);
    return r.ok ? r.result : QString();
}

void CalculatorEngine::clearHistory()
{
    m_history.clear();
    saveHistory();
    emit historyChanged();
}

void CalculatorEngine::requestExpression(const QString &expression)
{
    emit expressionRequested(expression);
}

void CalculatorEngine::saveHistory()
{
    QJsonArray a;
    for (const QVariant &v : m_history)
        a.append(QJsonObject::fromVariantMap(v.toMap()));
    m_settings.setValue("history", QJsonDocument(a).toJson(QJsonDocument::Compact));
    m_settings.sync();
}

void CalculatorEngine::loadHistory()
{
    QJsonDocument d = QJsonDocument::fromJson(m_settings.value("history").toByteArray());
    for (const QJsonValue &v : d.array())
        m_history << v.toObject().toVariantMap();
    if (!m_history.isEmpty()) {
        QVariantMap h = m_history.first().toMap();
        m_lastExpression = h["expression"].toString();
        m_lastResult = h["result"].toString();
    }
}

// ---------------------------------------------------------------- units

static bool usableUnit(Unit *u)
{
    return u && u->isActive() && !u->isHidden();
}

QVariantList CalculatorEngine::unitCategories()
{
    std::set<std::string> cats;
    for (size_t i = 0; i < m_calc->units.size(); i++) {
        Unit *u = m_calc->units[i];
        if (!usableUnit(u)) continue;
        cats.insert(u->category());
    }
    QVariantList out;
    for (const std::string &c : cats) {
        QString name = QString::fromStdString(c);
        QVariantMap m;
        m["value"] = name;
        m["label"] = name.isEmpty() ? tr("Other") : name.replace(QLatin1Char('/'), QStringLiteral(" / "));
        out << m;
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap()["label"].toString().localeAwareCompare(b.toMap()["label"].toString()) < 0;
    });
    return out;
}

QVariantList CalculatorEngine::unitsInCategory(const QString &category)
{
    QVariantList out;
    const std::string cat = category.toStdString();
    for (size_t i = 0; i < m_calc->units.size(); i++) {
        Unit *u = m_calc->units[i];
        if (!usableUnit(u) || u->category() != cat) continue;
        QString name = QString::fromStdString(u->preferredInputName(true, false).name);
        QString title = QString::fromStdString(u->title(true, false));
        QVariantMap m;
        m["value"] = QString::fromStdString(u->preferredInputName(false, false).name);
        m["abbr"] = name;
        m["label"] = title;
        m["subtitle"] = name;
        out << m;
    }
    std::sort(out.begin(), out.end(), [](const QVariant &a, const QVariant &b) {
        return a.toMap()["label"].toString().localeAwareCompare(b.toMap()["label"].toString()) < 0;
    });
    return out;
}

QVariantMap CalculatorEngine::convert(const QString &value, const QString &from, const QString &to)
{
    QVariantMap out;
    QString v = value.trimmed();
    if (v.isEmpty() || from.isEmpty() || to.isEmpty()) {
        out["ok"] = false;
        out["error"] = QString();
        return out;
    }
    const QString expr = QStringLiteral("(%1) %2 to %3").arg(v, from, to);
    RunResult r = run(expr, 3000, 10, 10, true, false, false);
    out["ok"] = r.ok;
    out["result"] = r.result;
    out["error"] = r.error;
    return out;
}

bool CalculatorEngine::online() const
{
    if (qgetenv("QALC_OFFLINE") == "1")
        return false;
    if (!m_netManager.allConfigurations().isEmpty())
        return m_netManager.isOnline();
    return m_calc->canFetch();
}

bool CalculatorEngine::canUpdateRates()
{
    return m_calc->canFetch() && online();
}

void CalculatorEngine::updateExchangeRates()
{
    if (m_busy) return;
    if (!canUpdateRates()) {
        QTimer::singleShot(0, this, [this]() { emit exchangeRatesUpdated(false); });
        return;
    }
    m_busy = true;
    emit busyChanged();
    if (m_ratesWatcher) {
        m_ratesWatcher->deleteLater();
        m_ratesWatcher = nullptr;
    }
    m_ratesWatcher = new QFutureWatcher<bool>(this);
    connect(m_ratesWatcher, &QFutureWatcher<bool>::finished, this, [this]() {
        bool ok = m_ratesWatcher->result();
        m_ratesWatcher->deleteLater();
        m_ratesWatcher = nullptr;
        if (ok)
            m_calc->loadExchangeRates();
        m_busy = false;
        emit busyChanged();
        emit exchangeRatesUpdated(ok);
    });
    m_ratesWatcher->setFuture(QtConcurrent::run([this]() {
        return m_calc->fetchExchangeRates(5);
    }));
}

// ---------------------------------------------------------------- bases

QString CalculatorEngine::group(const QString &digits, int size) const
{
    if (size <= 0) return digits;
    QString s = digits;
    QString sign;
    if (s.startsWith(QLatin1Char('-'))) { sign = QStringLiteral("-"); s.remove(0, 1); }
    int dot = s.indexOf(QLatin1Char('.'));
    QString frac = dot >= 0 ? s.mid(dot) : QString();
    QString ip = dot >= 0 ? s.left(dot) : s;
    QString g;
    for (int i = 0; i < ip.size(); i++) {
        if (i > 0 && (ip.size() - i) % size == 0) g += QLatin1Char(' ');
        g += ip[i];
    }
    return sign + g + frac;
}

QVariantList CalculatorEngine::baseConvert(const QString &expression, int fromBase, int customBase)
{
    struct B { int base; const char *label; int grp; };
    QList<B> bases = { {2, "Binary", 4}, {8, "Octal", 3}, {10, "Decimal", 3}, {16, "Hexadecimal", 4} };
    if (customBase != 2 && customBase != 8 && customBase != 10 && customBase != 16)
        bases.append({customBase, nullptr, 0});

    QVariantList out;
    const QString expr = expression.trimmed();
    if (expr.isEmpty()) return out;
    for (const B &b : bases) {
        RunResult r = run(expr, 1500, fromBase, b.base, false, true);
        QVariantMap m;
        m["base"] = b.base;
        m["label"] = b.label ? tr(b.label) : tr("Base %1").arg(b.base);
        m["ok"] = r.ok;
        m["value"] = r.ok ? r.result : r.error;
        m["grouped"] = r.ok ? (b.base == 10 ? r.result : group(r.result, b.grp)) : r.error;
        out << m;
        if (!r.ok) break;
    }
    return out;
}
