import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    id: page
    allowedOrientations: Orientation.All
    property var results: []
    property int customBase: 3

    function recalc() {
        if (typeof baseBox === "undefined" || !baseBox || !field) return
        var from = [2, 8, 10, 16, customBase][baseBox.currentIndex]
        results = Engine.baseConvert(field.text, from, customBase)
    }
    function append(s) { field.text += s; field.cursorPosition = field.text.length }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            PageHeader { title: qsTr("Number bases") }

            ComboBox {
                id: baseBox
                label: qsTr("Input base")
                currentIndex: 2
                menu: ContextMenu {
                    MenuItem { text: qsTr("Binary (2)") }
                    MenuItem { text: qsTr("Octal (8)") }
                    MenuItem { text: qsTr("Decimal (10)") }
                    MenuItem { text: qsTr("Hexadecimal (16)") }
                    MenuItem { text: qsTr("Custom") }
                }
                onCurrentIndexChanged: page.recalc()
            }

            TextField {
                id: field
                width: parent.width
                label: qsTr("Value or expression")
                placeholderText: label
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
                onTextChanged: page.recalc()
            }

            Flow {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                spacing: Theme.paddingSmall
                Repeater {
                    model: [["AND", " & "], ["OR", " | "], ["XOR", " xor "], ["NOT", "~"], ["<<", " << "], [">>", " >> "], ["+", " + "], ["−", " - "]]
                    Button {
                        text: modelData[0]
                        preferredWidth: Theme.buttonWidthExtraSmall
                        onClicked: page.append(modelData[1])
                    }
                }
            }

            Slider {
                width: parent.width
                label: qsTr("Custom base")
                minimumValue: 2
                maximumValue: 36
                stepSize: 1
                value: page.customBase
                valueText: Math.round(value)
                onValueChanged: { page.customBase = Math.round(value); page.recalc() }
            }

            Repeater {
                model: page.results
                BackgroundItem {
                    width: column.width
                    height: Theme.itemSizeMedium + Theme.paddingSmall
                    onClicked: Clipboard.text = modelData.value
                    Column {
                        anchors { left: parent.left; right: parent.right; margins: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                        Label { text: modelData.label; font.pixelSize: Theme.fontSizeExtraSmall; color: Theme.secondaryColor }
                        Label {
                            width: parent.width
                            text: modelData.grouped
                            wrapMode: Text.WrapAnywhere
                            font.family: "monospace"
                            color: modelData.ok ? (parent.parent.highlighted ? Theme.highlightColor : Theme.primaryColor) : Theme.secondaryColor
                        }
                    }
                }
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.results.length > 0
                text: qsTr("Tap a result to copy it.")
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeExtraSmall
            }
        }
        VerticalScrollDecorator { }
    }
}
