import QtQuick 2.0
import Sailfish.Silica 1.0
import "../keypads.js" as Keypads

Page {
    allowedOrientations: Orientation.All
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge
        Column {
            id: column
            width: parent.width
            PageHeader { title: qsTr("Settings") }

            ComboBox {
                label: qsTr("Angle unit")
                currentIndex: Engine.angleUnit
                menu: ContextMenu {
                    MenuItem { text: qsTr("Degrees") }
                    MenuItem { text: qsTr("Radians") }
                    MenuItem { text: qsTr("Gradians") }
                }
                onCurrentIndexChanged: Engine.angleUnit = currentIndex
            }
            Slider {
                width: parent.width
                label: qsTr("Precision (digits)")
                minimumValue: 4; maximumValue: 100; stepSize: 1
                value: Engine.precision
                valueText: Math.round(value)
                onReleased: Engine.precision = Math.round(value)
            }
            ComboBox {
                label: qsTr("Number format")
                currentIndex: Engine.notation
                menu: ContextMenu {
                    MenuItem { text: qsTr("Automatic") }
                    MenuItem { text: qsTr("Scientific") }
                    MenuItem { text: qsTr("Engineering") }
                    MenuItem { text: qsTr("Plain") }
                }
                onCurrentIndexChanged: Engine.notation = currentIndex
            }
            ComboBox {
                label: qsTr("Fractions")
                currentIndex: Engine.fractions
                menu: ContextMenu {
                    MenuItem { text: qsTr("Decimal") }
                    MenuItem { text: qsTr("Exact decimal") }
                    MenuItem { text: qsTr("Fraction") }
                    MenuItem { text: qsTr("Mixed number") }
                }
                onCurrentIndexChanged: Engine.fractions = currentIndex
            }
            ComboBox {
                label: qsTr("Approximation")
                currentIndex: Engine.approximation
                menu: ContextMenu {
                    MenuItem { text: qsTr("Exact") }
                    MenuItem { text: qsTr("Try exact") }
                    MenuItem { text: qsTr("Approximate") }
                }
                onCurrentIndexChanged: Engine.approximation = currentIndex
            }
            ComboBox {
                label: qsTr("Output base")
                currentIndex: [2, 8, 10, 16].indexOf(Engine.outputBase)
                menu: ContextMenu {
                    MenuItem { text: qsTr("Binary") }
                    MenuItem { text: qsTr("Octal") }
                    MenuItem { text: qsTr("Decimal") }
                    MenuItem { text: qsTr("Hexadecimal") }
                }
                onCurrentIndexChanged: Engine.outputBase = [2, 8, 10, 16][currentIndex]
            }
            TextSwitch {
                text: qsTr("Use on-screen keyboard")
                description: qsTr("Type expressions with the system keyboard instead of the keypad")
                checked: Engine.keyboardInput
                onCheckedChanged: Engine.keyboardInput = checked
            }

            ValueButton {
                width: parent.width
                label: qsTr("Displayed keypad modes")
                value: qsTr("%1 of %2").arg(Engine.enabledKeypads.length).arg(Keypads.names.length)
                onClicked: pageStack.push(Qt.resolvedUrl("KeypadModesPage.qml"))
            }
        }
        VerticalScrollDecorator { }
    }
}
