import QtQuick 2.0
import Sailfish.Silica 1.0
import "../keypads.js" as Keypads

// Keypad chooser + function block + numeric block.
Column {
    id: pad
    signal insertRequested(string text)
    signal actionRequested(string action)

    function keyActive(key) {
        if (key.a === "angle") return true
        if (key.a && key.a.indexOf("base:") === 0)
            return Engine.progBase === parseInt(key.a.substring(5))
        return false
    }
    function keyText(key) {
        if (key.a === "angle") return [qsTr("DEG"), qsTr("RAD"), qsTr("GRA")][Engine.angleUnit]
        return key.t
    }
    function press(key) {
        if (key.a === "angle") { Engine.angleUnit = (Engine.angleUnit + 1) % 3; return }
        if (key.a && key.a.indexOf("base:") === 0) { Engine.progBase = parseInt(key.a.substring(5)); return }
        if (key.a) actionRequested(key.a)
        else insertRequested(key.i)
    }

    // Responsive vertical sizing driven by container height (falls back to standard metrics)
    readonly property real fallbackHeight: Theme.itemSizeExtraSmall + Theme.paddingSmall
        + Theme.itemSizeSmall * 0.8 * 5 + Theme.paddingSmall + Theme.itemSizeSmall * 5
    readonly property real totalHeight: height > 0 ? height : fallbackHeight
    readonly property real tabHeight: Math.min(Theme.itemSizeExtraSmall, Math.max(Theme.itemSizeSmall * 0.55, totalHeight * 0.115))
    readonly property real bodyHeight: Math.max(100, totalHeight - tabHeight - Theme.paddingSmall)
    readonly property real unitRowHeight: Math.max(12, (bodyHeight - Theme.paddingSmall) / 9.0)
    readonly property real fnRowHeight: unitRowHeight * 0.8
    readonly property real numRowHeight: unitRowHeight
    readonly property real basicRowHeight: bodyHeight / Math.max(1, customRows.length)

    // Scrollable keypad selector
    SilicaFlickable {
        id: tabBar
        width: parent.width
        height: pad.tabHeight
        contentWidth: Math.max(width, tabRow.width)
        flickableDirection: Flickable.HorizontalFlick
        clip: true

        function ensureVisible(keypadId) {
            for (var i = 0; i < tabRepeater.count; ++i) {
                var item = tabRepeater.itemAt(i)
                if (item && item.keypadId === keypadId) {
                    if (item.x < contentX) {
                        contentX = item.x
                    } else if (item.x + item.width > contentX + width) {
                        contentX = Math.min(contentWidth - width, item.x + item.width - width)
                    }
                    return
                }
            }
        }

        Connections {
            target: Engine
            onKeypadChanged: tabBar.ensureVisible(Engine.keypad)
            onEnabledKeypadsChanged: tabBar.ensureVisible(Engine.keypad)
        }
        Component.onCompleted: ensureVisible(Engine.keypad)

        Row {
            id: tabRow
            height: parent.height
            Repeater {
                id: tabRepeater
                model: Engine.enabledKeypads
                BackgroundItem {
                    property int keypadId: modelData
                    width: Math.max(pad.width / 4.35, tabLabel.implicitWidth + Theme.paddingLarge * 1.5)
                    height: tabBar.height
                    onClicked: { Engine.keypad = keypadId; tabBar.ensureVisible(keypadId) }
                    Label {
                        id: tabLabel
                        anchors.centerIn: parent
                        text: qsTr(Keypads.names[keypadId])
                        font.pixelSize: Theme.fontSizeExtraSmall
                        color: Engine.keypad === keypadId ? Theme.highlightColor : Theme.secondaryColor
                        font.bold: Engine.keypad === keypadId
                    }
                    Rectangle {
                        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                        width: parent.width - Theme.paddingLarge
                        height: Theme.paddingSmall / 2
                        radius: height / 2
                        visible: Engine.keypad === keypadId
                        color: Theme.highlightColor
                    }
                }
            }
        }
    }

    Item { width: 1; height: Theme.paddingSmall }

    readonly property bool isRpnLayout: Engine.keypad === 6
    readonly property bool isCustomLayout: Engine.keypad === 5 || isRpnLayout
    readonly property var customRows: isRpnLayout ? Keypads.rpn : Keypads.basic

    // Fixed-height keypad body so switching modes never shifts the tab bar or history
    Item {
        width: pad.width
        height: pad.bodyHeight

        Column {
            visible: !pad.isCustomLayout
            width: parent.width

            Item {
                width: pad.width
                height: pad.fnRowHeight * 5
                Column {
                    width: parent.width
                    Repeater {
                        model: pad.isCustomLayout ? [] : Keypads.functions[Engine.keypad]
                        Row {
                            width: pad.width
                            property var rowKeys: modelData
                            Repeater {
                                model: rowKeys
                                KeyButton {
                                    width: pad.width / rowKeys.length
                                    height: pad.fnRowHeight
                                    text: pad.keyText(modelData)
                                    kind: modelData.kind
                                    active: pad.keyActive(modelData)
                                    onActivated: pad.press(modelData)
                                }
                            }
                        }
                    }
                }
            }

            Item { width: 1; height: Theme.paddingSmall }

            Repeater {
                model: pad.isCustomLayout ? [] : Keypads.numeric
                Row {
                    width: pad.width
                    property var rowKeys: modelData
                    Repeater {
                        model: rowKeys
                        KeyButton {
                            width: pad.width / rowKeys.length
                            height: pad.numRowHeight
                            text: modelData.t
                            kind: modelData.kind
                            onActivated: pad.press(modelData)
                            onLongPressed: if (modelData.a === "back") pad.actionRequested("clear")
                        }
                    }
                }
            }
        }

        Column {
            visible: pad.isCustomLayout
            width: parent.width
            Repeater {
                model: pad.customRows
                Row {
                    width: pad.width
                    property var rowKeys: modelData
                    Repeater {
                        model: rowKeys
                        KeyButton {
                            width: pad.width / rowKeys.length
                            height: pad.basicRowHeight
                            text: pad.keyText(modelData)
                            kind: modelData.kind
                            active: pad.keyActive(modelData)
                            onActivated: pad.press(modelData)
                            onLongPressed: if (modelData.a === "back") pad.actionRequested("clear")
                        }
                    }
                }
            }
        }
    }
}
