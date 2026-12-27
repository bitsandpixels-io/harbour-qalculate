import QtQuick 2.0
import Sailfish.Silica 1.0

// Qalculate-style RPN stack workspace: left operator bar, Index/Value stack list, right stack actions.
Item {
    id: panel
    property int selectedIndex: -1
    property bool interactiveEnabled: true

    signal binaryOpRequested(string op)
    signal unaryOpRequested(string op)
    signal stackActionRequested(string action)
    signal copyRequested(string text)

    readonly property real sideColWidth: Math.min(
        Theme.itemSizeSmall * 0.92,
        Math.max(Theme.itemSizeExtraSmall * 0.62, width * 0.13)
    )
    readonly property real opBtnHeight: Math.max(Theme.fontSizeTiny * 1.2, (height - Theme.paddingSmall) / 9.2)
    readonly property real actBtnHeight: Math.max(Theme.fontSizeTiny * 1.3, height / 8.0)

    Connections {
        target: Engine
        onRpnStackChanged: {
            if (panel.selectedIndex > Engine.rpnStack.length)
                panel.selectedIndex = -1
        }
    }

    // Left bar: quick RPN stack operators matching Qalculate RPN mode
    SilicaFlickable {
        id: leftOps
        anchors { top: parent.top; bottom: parent.bottom; left: parent.left; leftMargin: Theme.paddingSmall }
        width: panel.sideColWidth
        contentHeight: leftCol.height
        interactive: panel.interactiveEnabled && contentHeight > height
        clip: true

        Column {
            id: leftCol
            width: parent.width

            Repeater {
                model: [
                    { t: "+", kind: "bin", op: "add" },
                    { t: "−", kind: "bin", op: "sub" },
                    { t: "×", kind: "bin", op: "mul" },
                    { t: "/", kind: "bin", op: "div" },
                    { t: "xʸ", kind: "bin", op: "pow" },
                    { t: "−x", kind: "un", op: "neg", gap: true },
                    { t: "1/x", kind: "un", op: "inv" },
                    { t: "√", kind: "un", op: "sqrt" },
                    { t: "Σ", kind: "un", op: "sum" }
                ]
                Item {
                    width: leftCol.width
                    height: panel.opBtnHeight + (modelData.gap ? Theme.paddingSmall * 0.6 : 0)

                    BackgroundItem {
                        anchors {
                            left: parent.left; right: parent.right; bottom: parent.bottom
                            margins: 1
                        }
                        height: panel.opBtnHeight - 2
                        enabled: panel.interactiveEnabled
                        onClicked: {
                            if (modelData.kind === "bin") panel.binaryOpRequested(modelData.op)
                            else panel.unaryOpRequested(modelData.op)
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.paddingSmall / 2
                            color: Theme.rgba(Theme.primaryColor, 0.08)
                            border.width: 1
                            border.color: Theme.rgba(Theme.primaryColor, 0.14)
                        }
                        Label {
                            anchors.centerIn: parent
                            text: modelData.t
                            font.pixelSize: Math.min(Theme.fontSizeMedium, parent.height * 0.54)
                            color: parent.highlighted ? Theme.highlightColor : Theme.primaryColor
                        }
                    }
                }
            }
        }
    }

    // Center: Index | Value stack table
    Rectangle {
        id: stackFrame
        anchors {
            top: parent.top; bottom: parent.bottom
            left: leftOps.right; right: rightActs.left
            leftMargin: Theme.paddingSmall; rightMargin: Theme.paddingSmall
        }
        radius: Theme.paddingSmall
        color: Theme.rgba(Theme.primaryColor, 0.03)
        border.width: 1
        border.color: Theme.rgba(Theme.primaryColor, 0.16)
        clip: true

        Item {
            id: stackHeader
            anchors { top: parent.top; left: parent.left; right: parent.right }
            height: Math.max(Theme.fontSizeSmall + Theme.paddingMedium, Theme.itemSizeExtraSmall * 0.45)

            Label {
                anchors { left: parent.left; leftMargin: Theme.paddingMedium; verticalCenter: parent.verticalCenter }
                text: qsTr("Index")
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryColor
            }
            Label {
                anchors { right: parent.right; rightMargin: Theme.paddingMedium; verticalCenter: parent.verticalCenter }
                text: qsTr("Value")
                font.pixelSize: Theme.fontSizeTiny
                color: Theme.secondaryColor
            }
            Rectangle {
                anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
                height: 1
                color: Theme.rgba(Theme.primaryColor, 0.16)
            }
        }

        SilicaListView {
            id: stackView
            anchors {
                top: stackHeader.bottom; bottom: parent.bottom
                left: parent.left; right: parent.right
            }
            clip: true
            interactive: panel.interactiveEnabled && contentHeight > height
            model: Engine.rpnStack
            VerticalScrollDecorator { }

            delegate: BackgroundItem {
                id: rowItem
                readonly property bool isSelected: panel.selectedIndex === modelData.index
                width: stackView.width
                height: Math.max(Theme.itemSizeExtraSmall * 0.56, Theme.fontSizeSmall + Theme.paddingMedium * 1.2)
                enabled: panel.interactiveEnabled
                onClicked: panel.selectedIndex = isSelected ? -1 : modelData.index
                onPressAndHold: panel.copyRequested(modelData.value)

                Rectangle {
                    anchors.fill: parent
                    color: rowItem.isSelected
                        ? Theme.rgba(Theme.highlightBackgroundColor, 0.45)
                        : (modelData.index % 2 === 0 ? Theme.rgba(Theme.primaryColor, 0.03) : "transparent")
                }

                Label {
                    id: idxLbl
                    anchors { left: parent.left; leftMargin: Theme.paddingMedium; verticalCenter: parent.verticalCenter }
                    text: modelData.index
                    font.pixelSize: Theme.fontSizeSmall
                    color: rowItem.isSelected ? Theme.highlightColor : Theme.secondaryColor
                }

                Label {
                    anchors {
                        left: idxLbl.right; leftMargin: Theme.paddingMedium
                        right: parent.right; rightMargin: Theme.paddingMedium
                        verticalCenter: parent.verticalCenter
                    }
                    horizontalAlignment: Text.AlignRight
                    text: modelData.value
                    font.pixelSize: Theme.fontSizeSmall
                    fontSizeMode: Text.Fit
                    minimumPixelSize: Theme.fontSizeTiny
                    truncationMode: TruncationMode.Fade
                    color: rowItem.isSelected || rowItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
            }

            Label {
                anchors { centerIn: parent; margins: Theme.paddingMedium }
                width: parent.width - 2 * Theme.paddingMedium
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                visible: Engine.rpnStack.length === 0
                text: qsTr("RPN stack empty\nEnter values below")
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
            }
        }
    }

    // Right bar: stack reorder, swap, duplicate, undo, delete, edit, clear
    SilicaFlickable {
        id: rightActs
        anchors { top: parent.top; bottom: parent.bottom; right: parent.right; rightMargin: Theme.paddingSmall }
        width: panel.sideColWidth
        contentHeight: rightCol.height
        interactive: panel.interactiveEnabled && contentHeight > height
        clip: true

        Column {
            id: rightCol
            width: parent.width

            Repeater {
                model: [
                    { action: "up", icon: "image://theme/icon-m-up", t: "" },
                    { action: "down", icon: "image://theme/icon-m-down", t: "" },
                    { action: "swap", icon: "", t: "⇅" },
                    { action: "dup", icon: "image://theme/icon-m-clipboard", t: "" },
                    { action: "undo", icon: "", t: "↩" },
                    { action: "delete", icon: "image://theme/icon-m-clear", t: "" },
                    { action: "edit", icon: "image://theme/icon-m-edit", t: "" },
                    { action: "clear", icon: "image://theme/icon-m-delete", t: "" }
                ]
                BackgroundItem {
                    readonly property bool actionEnabled: panel.interactiveEnabled && (
                        modelData.action === "undo" ? Engine.canRpnUndo : Engine.rpnStack.length > 0
                    )
                    width: rightCol.width
                    height: panel.actBtnHeight
                    enabled: actionEnabled
                    opacity: actionEnabled ? 1.0 : Theme.opacityLow
                    onClicked: panel.stackActionRequested(modelData.action)

                    Rectangle {
                        anchors { fill: parent; margins: 1 }
                        radius: Theme.paddingSmall / 2
                        color: Theme.rgba(Theme.primaryColor, 0.08)
                        border.width: 1
                        border.color: Theme.rgba(Theme.primaryColor, 0.14)
                    }
                    Image {
                        anchors.centerIn: parent
                        visible: modelData.icon !== ""
                        width: Math.min(Theme.iconSizeSmall, parent.height * 0.65)
                        height: width
                        source: modelData.icon !== "" ? (modelData.icon + "?" + (parent.highlighted ? Theme.highlightColor : Theme.primaryColor)) : ""
                    }
                    Label {
                        anchors.centerIn: parent
                        visible: modelData.t !== ""
                        text: modelData.t
                        font.pixelSize: Math.min(Theme.fontSizeMedium, parent.height * 0.56)
                        color: parent.highlighted ? Theme.highlightColor : Theme.primaryColor
                    }
                }
            }
        }
    }
}
