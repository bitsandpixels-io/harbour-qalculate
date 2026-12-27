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

            PageHeader { title: qsTr("Displayed keypad modes") }

            Repeater {
                model: Keypads.names
                TextSwitch {
                    id: modeSwitch
                    readonly property bool modeEnabled: Engine.enabledKeypads.indexOf(index) !== -1
                    readonly property bool isLastActive: modeEnabled && Engine.enabledKeypads.length <= 1
                    text: qsTr(modelData)
                    description: isLastActive ? qsTr("At least one keypad mode must stay enabled") : ""
                    enabled: !isLastActive
                    Component.onCompleted: checked = modeEnabled
                    Connections {
                        target: Engine
                        onEnabledKeypadsChanged: modeSwitch.checked = modeSwitch.modeEnabled
                    }
                    onClicked: Engine.setKeypadEnabled(index, !modeSwitch.modeEnabled)
                }
            }
        }
        VerticalScrollDecorator { }
    }
}
