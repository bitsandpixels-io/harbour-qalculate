.pragma library

// Key kinds: "num", "op", "fn", "act", "eq"
function k(t, i, kind) { return { t: t, i: (i === undefined ? t : i), kind: kind || "fn" } }
function a(t, action, kind) { return { t: t, a: action, kind: kind || "act" } }

// Shared numeric block (always shown below the function block)
var numeric = [
    [ k("(", "(", "op"), k(")", ")", "op"), a("⌫", "back"), a("C", "clear") ],
    [ k("7", "7", "num"), k("8", "8", "num"), k("9", "9", "num"), k("÷", "÷", "op") ],
    [ k("4", "4", "num"), k("5", "5", "num"), k("6", "6", "num"), k("×", "×", "op") ],
    [ k("1", "1", "num"), k("2", "2", "num"), k("3", "3", "num"), k("−", "−", "op") ],
    [ k("0", "0", "num"), k(".", ".", "num"), a("=", "eval", "eq"), k("+", "+", "op") ]
]

var names = ["General", "Scientific", "Programming", "Algebra", "Date & time", "Basic", "RPN"]

// Full 4x5 layout for "Basic" mode (replaces function + shared numeric blocks)
var basic = [
    [ a("C", "clear"), a("+/−", "negate", "op"), k("%", "%", "op"), k("÷", "÷", "op") ],
    [ k("7", "7", "num"), k("8", "8", "num"), k("9", "9", "num"), k("×", "×", "op") ],
    [ k("4", "4", "num"), k("5", "5", "num"), k("6", "6", "num"), k("−", "−", "op") ],
    [ k("1", "1", "num"), k("2", "2", "num"), k("3", "3", "num"), k("+", "+", "op") ],
    [ k("0", "0", "num"), k(".", ".", "num"), a("⌫", "back"), a("=", "eval", "eq") ]
]

// Full layout for "RPN" mode (quick stack controls + direct RPN binary operators + ENT)
var rpn = [
    [ a("SWAP", "rpn:swap"), a("DUP", "rpn:dup"), a("DROP", "rpn:drop"), a("+/−", "negate", "op"), k("EXP", "E", "op") ],
    [ k("(", "(", "op"), k(")", ")", "op"), a("⌫", "back"), a("C", "clear") ],
    [ k("7", "7", "num"), k("8", "8", "num"), k("9", "9", "num"), a("÷", "rpn:div", "op") ],
    [ k("4", "4", "num"), k("5", "5", "num"), k("6", "6", "num"), a("×", "rpn:mul", "op") ],
    [ k("1", "1", "num"), k("2", "2", "num"), k("3", "3", "num"), a("−", "rpn:sub", "op") ],
    [ k("0", "0", "num"), k(".", ".", "num"), a("ENT", "rpn:enter", "eq"), a("+", "rpn:add", "op") ]
]

var functions = [
    // 0: General
    [
        [ k("%", "%", "op"), k("mod", " mod ", "op"), k("x²", "^2"), k("xʸ", "^") ],
        [ k("√", "sqrt("), k("1/x", "1/("), k("π", "π"), a("ans", "ans") ]
    ],
    // 1: Scientific
    [
        [ k("sin", "sin("), k("cos", "cos("), k("tan", "tan("), a("DEG", "angle"), k("π", "π") ],
        [ k("asin", "asin("), k("acos", "acos("), k("atan", "atan("), k("e", "e"), a("ans", "ans") ],
        [ k("sinh", "sinh("), k("cosh", "cosh("), k("tanh", "tanh("), k("n!", "!", "op"), k("%", "%", "op") ],
        [ k("ln", "ln("), k("log", "log10("), k("eˣ", "e^"), k("10ˣ", "10^"), k("EXP", "E", "op") ],
        [ k("√", "sqrt("), k("∛", "cbrt("), k("x²", "^2"), k("xʸ", "^"), k("|x|", "abs(") ]
    ],
    // 2: Programming
    [
        [ a("DEC", "base:10", "base"), a("HEX", "base:16", "base"), a("OCT", "base:8", "base"), a("BIN", "base:2", "base") ],
        [ k("A", "A", "num"), k("B", "B", "num"), k("C", "C", "num"), k("D", "D", "num"), k("E", "E", "num"), k("F", "F", "num") ],
        [ k("AND", " & ", "op"), k("OR", " | ", "op"), k("XOR", " xor ", "op"), k("NOT", "~", "op") ],
        [ k("<<", " << ", "op"), k(">>", " >> ", "op"), k("mod", " mod ", "op"), a("ans", "ans") ],
        [ k("0x", "0x", "op"), k("0b", "0b", "op"), k("0o", "0o", "op"), k("%", "%", "op") ]
    ],
    // 3: Algebra
    [
        [ k("x"), k("y"), k("z"), k("a"), k("b"), k("c") ],
        [ k("solve", "solve("), k("diff", "diff("), k("∫", "integrate("), k("dsolve", "dsolve(") ],
        [ k("factor", "factor("), k("Σ", "sum("), k("gcd", "gcd("), k("=", "=", "op") ],
        [ k("xʸ", "^"), k("x²", "^2"), k("√", "sqrt("), k(",", ", ", "op"), a("ans", "ans") ]
    ],
    // 4: Date & time
    [
        [ k("now", "now"), k("today", "today"), k("tomorrow", "tomorrow"), k("yesterday", "yesterday"), k("UTC", " to utc", "op") ],
        [ k("date", "date("), k("days", "days("), k("+day", "addDays("), k("+month", "addMonths("), k("+year", "addYears(") ],
        [ k("week", "week("), k("wkday", "weekday("), k("yday", "yearday("), k("to unix", "timestamp("), k("to date", "stamptodate(") ],
        [ k("d", " d", "op"), k("h", " h", "op"), k("min", " min", "op"), k("s", " s", "op"), k("wk", " weeks", "op") ],
        [ k("\"", "\"", "op"), k(":", ":", "op"), k("-", "-", "op"), k(",", ", ", "op"), a("ans", "ans") ]
    ],
    // 5: Basic (uses Keypads.basic full-grid layout)
    [],
    // 6: RPN (uses Keypads.rpn full-grid layout)
    []
]
