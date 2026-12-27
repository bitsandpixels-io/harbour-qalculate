import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    allowedOrientations: Orientation.All
    SilicaListView {
        anchors.fill: parent
        model: Engine.history
        header: PageHeader { title: qsTr("History") }
        PullDownMenu {
            MenuItem { text: qsTr("Clear history"); onClicked: Remorse.popupAction(null, qsTr("Clearing history"), function () { Engine.clearHistory() }) }
        }
        delegate: ListItem {
            contentHeight: Theme.itemSizeMedium
            onClicked: { Engine.requestExpression(modelData.expression); pageStack.pop() }
            Column {
                anchors { left: parent.left; right: parent.right; margins: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                Label { width: parent.width; text: modelData.expression; color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeSmall; truncationMode: TruncationMode.Fade; horizontalAlignment: Text.AlignRight }
                Label { width: parent.width; text: "= " + modelData.result
                    color: highlighted ? Theme.highlightColor : Theme.primaryColor
                    truncationMode: TruncationMode.Fade; horizontalAlignment: Text.AlignRight }
            }
            menu: ContextMenu {
                MenuItem { text: qsTr("Copy result"); onClicked: Clipboard.text = modelData.result }
            }
        }
        ViewPlaceholder { enabled: Engine.history.length === 0; text: qsTr("No calculations yet") }
        VerticalScrollDecorator { }
    }
}
