import QtQuick 2.0
import Sailfish.Silica 1.0

CoverBackground {
    Column {
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Theme.paddingLarge }
        spacing: Theme.paddingMedium
        Label {
            width: parent.width
            text: Engine.lastExpression || qsTr("Qalculate")
            color: Theme.secondaryColor
            font.pixelSize: Theme.fontSizeSmall
            horizontalAlignment: Text.AlignRight
            truncationMode: TruncationMode.Fade
        }
        Label {
            width: parent.width
            text: Engine.lastResult ? "= " + Engine.lastResult : ""
            color: Theme.highlightColor
            font.pixelSize: Theme.fontSizeLarge
            horizontalAlignment: Text.AlignRight
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 4
            truncationMode: TruncationMode.Fade
        }
    }
}
