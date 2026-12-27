import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page
    allowedOrientations: Orientation.All
    property var category: ({ value: "Length", label: "Length" })
    property var fromUnit: null
    property var toUnit: null
    property string resultText
    property string errorText

    function selectCategory(cat) {
        category = cat
        var list = Engine.unitsInCategory(cat.value)
        var prefs = { "Length": ["m", "ft"], "Mass": ["kg", "lb"], "Time": ["s", "min"],
                      "Temperature": ["°C", "°F"], "Volume": ["L", "gal"], "Area": ["m²", "ft²"],
                      "Currency": ["EUR", "USD"], "Speed": ["m/s", "km/h"] }
        var want = prefs[cat.value]
        var f = null, t = null
        for (var i = 0; i < list.length; i++) {
            if (want && list[i].abbr === want[0]) f = list[i]
            if (want && list[i].abbr === want[1]) t = list[i]
        }
        fromUnit = f ? f : (list.length > 0 ? list[0] : null)
        toUnit = t ? t : (list.length > 1 ? list[1] : fromUnit)
        recalc()
    }
    function recalc() {
        if (!fromUnit || !toUnit) return
        var r = Engine.convert(valueField.text === "" ? "1" : valueField.text, fromUnit.value, toUnit.value)
        resultText = r.ok ? r.result : ""
        errorText = r.ok ? "" : r.error
    }
    function pick(title, units, cb) {
        pageStack.push(Qt.resolvedUrl("PickerPage.qml"), { title: title, items: units, callback: cb })
    }

    Component.onCompleted: {
        var cats = Engine.unitCategories()
        for (var i = 0; i < cats.length; i++)
            if (cats[i].value === "Length") { selectCategory(cats[i]); return }
        if (cats.length) selectCategory(cats[0])
    }

    Connections {
        target: Engine
        onExchangeRatesUpdated: { banner.text = ok ? qsTr("Exchange rates updated") : qsTr("Could not update exchange rates"); banner.show(); page.recalc() }
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        PullDownMenu {
            busy: Engine.busy
            MenuItem {
                text: Engine.online ? qsTr("Update exchange rates") : qsTr("Update exchange rates (offline)")
                enabled: Engine.online && !Engine.busy
                onClicked: Engine.updateExchangeRates()
            }
        }

        Column {
            id: column
            width: parent.width
            PageHeader { title: qsTr("Unit converter") }

            ValueButton {
                label: qsTr("Category")
                value: page.category.label
                onClicked: page.pick(qsTr("Category"), Engine.unitCategories(), function (c) { page.selectCategory(c) })
            }

            TextField {
                id: valueField
                width: parent.width
                label: qsTr("Value")
                placeholderText: qsTr("Value")
                text: "1"
                inputMethodHints: Qt.ImhFormattedNumbersOnly | Qt.ImhNoPredictiveText
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
                onTextChanged: page.recalc()
            }

            ValueButton {
                label: qsTr("From")
                value: page.fromUnit ? page.fromUnit.label + " (" + page.fromUnit.abbr + ")" : ""
                onClicked: page.pick(qsTr("From unit"), Engine.unitsInCategory(page.category.value),
                                     function (u) { page.fromUnit = u; page.recalc() })
            }

            IconButton {
                anchors.horizontalCenter: parent.horizontalCenter
                icon.source: "image://theme/icon-m-transfer"
                rotation: 90
                onClicked: { var t = page.fromUnit; page.fromUnit = page.toUnit; page.toUnit = t; page.recalc() }
            }

            ValueButton {
                label: qsTr("To")
                value: page.toUnit ? page.toUnit.label + " (" + page.toUnit.abbr + ")" : ""
                onClicked: page.pick(qsTr("To unit"), Engine.unitsInCategory(page.category.value),
                                     function (u) { page.toUnit = u; page.recalc() })
            }

            Item { width: 1; height: Theme.paddingLarge }

            BackgroundItem {
                width: parent.width
                height: resultLabel.height + 2 * Theme.paddingLarge
                enabled: page.resultText !== ""
                onClicked: { Clipboard.text = page.resultText; banner.text = qsTr("Copied"); banner.show() }
                Label {
                    id: resultLabel
                    anchors { left: parent.left; right: parent.right; margins: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                    text: page.errorText !== "" ? page.errorText : page.resultText
                    color: page.errorText !== "" ? Theme.secondaryColor : Theme.highlightColor
                    font.pixelSize: Theme.fontSizeExtraLarge
                    wrapMode: Text.Wrap
                }
            }

            Label {
                id: banner
                function show() { opacity = 1; hideTimer.restart() }
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                opacity: 0
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
                Behavior on opacity { FadeAnimation { } }
                Timer { id: hideTimer; interval: 2500; onTriggered: banner.opacity = 0 }
            }
        }
        VerticalScrollDecorator { }
    }
}
