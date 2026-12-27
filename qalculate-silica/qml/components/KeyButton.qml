import QtQuick 2.0
import Sailfish.Silica 1.0

// One keypad key. Sized by its parent Row (width) and Theme.itemSizeSmall (height).
BackgroundItem {
    id: key
    property string text
    property string kind: "fn"
    property bool active: false
    signal activated()
    signal longPressed()

    height: Theme.itemSizeSmall
    highlightedColor: Theme.rgba(Theme.highlightBackgroundColor, Theme.highlightBackgroundOpacity)

    Rectangle {
        anchors { fill: parent; margins: Theme.paddingSmall / 2 }
        radius: Theme.paddingSmall
        color: {
            if (key.kind === "eq") return Theme.rgba(Theme.highlightBackgroundColor, 0.5)
            if (key.active) return Theme.rgba(Theme.highlightBackgroundColor, 0.35)
            if (key.kind === "num") return Theme.rgba(Theme.primaryColor, 0.10)
            return Theme.rgba(Theme.primaryColor, 0.04)
        }
        border.width: key.kind === "eq" || key.active ? 0 : 1
        border.color: Theme.rgba(Theme.primaryColor, 0.08)
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - Theme.paddingMedium
        horizontalAlignment: Text.AlignHCenter
        text: key.text
        color: key.highlighted || key.active || key.kind === "eq" ? Theme.highlightColor : (key.kind === "op" ? Theme.secondaryHighlightColor : Theme.primaryColor)
        font.pixelSize: {
            var base = key.kind === "num" || key.kind === "eq"
                ? Theme.fontSizeLarge
                : (text.length > 3 ? Theme.fontSizeExtraSmall : Theme.fontSizeMedium)
            return Math.min(base, Math.max(Theme.fontSizeTiny, key.height * 0.52))
        }
        fontSizeMode: Text.Fit
        minimumPixelSize: Theme.fontSizeTiny
    }

    onClicked: activated()
    onPressAndHold: longPressed()
}
