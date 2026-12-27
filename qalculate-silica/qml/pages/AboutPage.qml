import QtQuick 2.0
import Sailfish.Silica 1.0

Page {
    allowedOrientations: Orientation.All
    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge
        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingMedium
            PageHeader { title: qsTr("About") }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2 * x
                text: "Qalculate for Sailfish OS " + Engine.appVersion
                font.pixelSize: Theme.fontSizeLarge; color: Theme.highlightColor
            }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2 * x
                wrapMode: Text.Wrap
                color: Theme.secondaryHighlightColor
                font.pixelSize: Theme.fontSizeSmall
                text: qsTr("Silica front end for libqalculate %1.\nLicensed under GPLv2+.\nhttps://qalculate.github.io").arg(Engine.version)
            }
        }
    }
}
