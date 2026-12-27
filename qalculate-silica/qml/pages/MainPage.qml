import QtQuick 2.0
import Sailfish.Silica 1.0
import "../components"

Page {
    id: page
    allowedOrientations: Orientation.All

    property string resultText
    property string errorText
    property string previewText
    property bool resizeMode: false
    readonly property bool isRpnMode: Engine.keypad === 6
    property int editingRpnIndex: 0

    function insert(text) {
        var p = input.cursorPosition
        input.text = input.text.slice(0, p) + text + input.text.slice(p)
        input.cursorPosition = p + text.length
        resultText = ""
        errorText = ""
    }
    function backspace() {
        var p = input.cursorPosition
        if (p > 0) {
            input.text = input.text.slice(0, p - 1) + input.text.slice(p)
            input.cursorPosition = p - 1
        }
        resultText = ""
        errorText = ""
    }
    function applyRpnResult(r) {
        if (r.ok) {
            input.text = ""
            editingRpnIndex = 0
            resultText = r.top !== undefined ? r.top : ""
            errorText = ""
            previewText = ""
        } else {
            resultText = ""
            errorText = r.error || ""
        }
    }
    function calculate() {
        if (page.isRpnMode) {
            var r = editingRpnIndex > 0
                ? Engine.rpnReplace(editingRpnIndex, input.text)
                : Engine.rpnPush(input.text)
            applyRpnResult(r)
            return
        }
        var res = Engine.evaluate(input.text)
        if (res.ok) {
            resultText = res.result
            errorText = ""
            previewText = ""
        } else {
            resultText = ""
            errorText = res.error
        }
    }
    function toggleSign() {
        var t = input.text
        var p = input.cursorPosition
        var start = p
        while (start > 0 && /[0-9.]/.test(t.charAt(start - 1))) start--

        var hasSignBefore = start > 0 && (t.charAt(start - 1) === "−" || t.charAt(start - 1) === "-")
        var isUnary = hasSignBefore && (start - 1 === 0 || /[+\-−×÷*/(^,= ]/.test(t.charAt(start - 2)))

        if (isUnary) {
            input.text = t.slice(0, start - 1) + t.slice(start)
            input.cursorPosition = Math.max(0, p - 1)
        } else {
            input.text = t.slice(0, start) + "−" + t.slice(start)
            input.cursorPosition = p + 1
        }
        resultText = ""
        errorText = ""
    }
    function act(action) {
        if (action.indexOf("rpn:") === 0) {
            var op = action.substring(4)
            if (op === "enter") { calculate(); return }
            if (op === "swap") { rpnPanel.selectedIndex = Engine.rpnSwap(rpnPanel.selectedIndex); return }
            if (op === "dup") { Engine.rpnDuplicate(rpnPanel.selectedIndex); return }
            if (op === "drop") { Engine.rpnDelete(rpnPanel.selectedIndex); return }
            if (op === "clear") { editingRpnIndex = 0; rpnPanel.selectedIndex = -1; Engine.rpnClear(); return }
            if (op === "add" || op === "sub" || op === "mul" || op === "div" || op === "pow") {
                applyRpnResult(Engine.rpnApplyBinary(op, input.text))
                return
            }
            if (op === "neg" || op === "inv" || op === "sqrt" || op === "sum") {
                applyRpnResult(Engine.rpnApplyUnary(op, input.text))
                return
            }
            return
        }
        switch (action) {
        case "back": backspace(); break
        case "clear": input.text = ""; editingRpnIndex = 0; resultText = ""; errorText = ""; break
        case "eval": calculate(); break
        case "negate": toggleSign(); break
        case "ans":
            insert(Engine.lastResult !== "" ? Engine.lastResult : "0")
            break
        }
    }
    function enterResizeMode() {
        if (Engine.keyboardInput)
            Engine.keyboardInput = false
        splitSlider.value = Engine.keypadSplit
        resizeMode = true
    }

    Connections {
        target: Engine
        onExpressionRequested: { input.text = expression; input.cursorPosition = expression.length; page.resultText = ""; page.errorText = "" }
    }

    Timer {
        id: previewTimer
        interval: 200
        onTriggered: page.previewText = Engine.preview(input.text)
    }
    Connections {
        target: Engine
        onKeypadChanged: {
            if (!page.isRpnMode)
                page.editingRpnIndex = 0
            previewTimer.restart()
        }
        onRpnStackChanged: {
            if (page.isRpnMode && Engine.rpnStack.length === 0)
                page.resultText = ""
        }
        onAngleUnitChanged: previewTimer.restart()
        onOutputBaseChanged: previewTimer.restart()
        onProgBaseChanged: previewTimer.restart()
        onPrecisionChanged: previewTimer.restart()
        onNotationChanged: previewTimer.restart()
        onFractionsChanged: previewTimer.restart()
        onApproximationChanged: previewTimer.restart()
    }

    SilicaFlickable {
        id: flick
        anchors.fill: parent
        contentHeight: height
        interactive: !page.resizeMode

        readonly property bool oskActive: Engine.keyboardInput && Qt.inputMethod.visible
            && Qt.inputMethod.keyboardRectangle.height > 0
        readonly property real keypadFraction: Engine.keypadSplit
        readonly property real portraitKeypadHeight: Math.round(height * keypadFraction)
        readonly property real landscapeKeypadWidth: Engine.keyboardInput ? 0 : Math.round(width * keypadFraction)

        PullDownMenu {
            enabled: !page.resizeMode
            MenuItem { text: qsTr("About"); onClicked: pageStack.push(Qt.resolvedUrl("AboutPage.qml")) }
            MenuItem { text: qsTr("Settings"); onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml")) }
            MenuItem { text: qsTr("Resize keypad"); onClicked: page.enterResizeMode() }
            MenuItem { text: qsTr("History"); onClicked: pageStack.push(Qt.resolvedUrl("HistoryPage.qml")) }
            MenuItem { text: qsTr("Number bases"); onClicked: pageStack.push(Qt.resolvedUrl("BasesPage.qml")) }
            MenuItem { text: qsTr("Unit converter"); onClicked: pageStack.push(Qt.resolvedUrl("UnitsPage.qml")) }
        }

        // Operations & history pane (top 55% in portrait, left 55% in landscape)
        Item {
            id: operationsPane
            x: 0
            y: 0
            width: page.isLandscape ? (flick.width - flick.landscapeKeypadWidth) : flick.width
            height: page.isPortrait
                ? (flick.height - (flick.oskActive ? Qt.inputMethod.keyboardRectangle.height : flick.portraitKeypadHeight))
                : (flick.height - (flick.oskActive ? Qt.inputMethod.keyboardRectangle.height : 0))

            readonly property real rowScaleH: Math.min(Theme.itemSizeLarge, Math.max(Theme.itemSizeSmall * 0.78, height * 0.145))
            readonly property real toolbarH: Math.min(Theme.itemSizeExtraSmall, Math.max(Theme.itemSizeSmall * 0.62, height * 0.105))

            Item {
                id: pulleySpacer
                anchors { top: parent.top; left: parent.left; right: parent.right }
                height: Theme.itemSizeSmall * 0.85
            }

            // Inline scrollable history above current operation (hidden in RPN mode)
            SilicaListView {
                id: historyView
                readonly property bool hideFirst: page.resultText !== ""
                readonly property int visibleCount: Math.max(0, count - (hideFirst && count > 0 ? 1 : 0))
                visible: !page.isRpnMode
                anchors {
                    top: pulleySpacer.bottom
                    left: parent.left
                    right: parent.right
                    bottom: currentBlock.top
                    bottomMargin: Theme.paddingSmall / 2
                }
                verticalLayoutDirection: ListView.BottomToTop
                clip: true
                interactive: contentHeight > height && !page.resizeMode
                model: Engine.history
                onCountChanged: if (!dragging && !flicking) positionViewAtBeginning()
                onHideFirstChanged: if (!dragging && !flicking) positionViewAtBeginning()
                VerticalScrollDecorator { }
                delegate: BackgroundItem {
                    id: histItem
                    readonly property bool hiddenCurrent: historyView.hideFirst && index === 0
                    width: historyView.width
                    height: hiddenCurrent ? 0 : histCol.implicitHeight + Theme.paddingSmall * 1.4
                    visible: !hiddenCurrent
                    enabled: !hiddenCurrent && !page.resizeMode
                    onClicked: {
                        input.text = modelData.expression
                        input.cursorPosition = input.text.length
                        page.resultText = ""
                        page.errorText = ""
                    }
                    onPressAndHold: {
                        Clipboard.text = modelData.result
                        notice.show()
                    }
                    Rectangle {
                        anchors {
                            left: parent.left; right: parent.right; top: parent.top
                            leftMargin: Theme.horizontalPageMargin; rightMargin: Theme.horizontalPageMargin
                        }
                        height: 1
                        visible: index < historyView.count - 1
                        color: Theme.rgba(Theme.secondaryColor, 0.28)
                    }
                    Column {
                        id: histCol
                        anchors {
                            left: parent.left; right: parent.right
                            leftMargin: Theme.horizontalPageMargin; rightMargin: Theme.horizontalPageMargin
                            verticalCenter: parent.verticalCenter
                        }
                        Label {
                            width: parent.width
                            text: modelData.expression
                            color: Theme.secondaryColor
                            font.pixelSize: Theme.fontSizeExtraSmall
                            horizontalAlignment: Text.AlignLeft
                            truncationMode: TruncationMode.Fade
                        }
                        Label {
                            width: parent.width
                            text: "= " + modelData.result
                            color: histItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                            font.pixelSize: Theme.fontSizeSmall
                            horizontalAlignment: Text.AlignRight
                            truncationMode: TruncationMode.Fade
                        }
                    }
                }
            }

            // Qalculate RPN stack workspace (shown in RPN keypad mode)
            RpnStackPanel {
                id: rpnPanel
                visible: page.isRpnMode
                interactiveEnabled: !page.resizeMode
                anchors {
                    top: pulleySpacer.bottom
                    left: parent.left
                    right: parent.right
                    bottom: currentBlock.top
                    bottomMargin: Theme.paddingSmall / 2
                }
                onBinaryOpRequested: page.applyRpnResult(Engine.rpnApplyBinary(op, input.text))
                onUnaryOpRequested: page.applyRpnResult(Engine.rpnApplyUnary(op, input.text))
                onCopyRequested: { Clipboard.text = text; notice.show() }
                onStackActionRequested: {
                    switch (action) {
                    case "up": selectedIndex = Engine.rpnMoveUp(selectedIndex); break
                    case "down": selectedIndex = Engine.rpnMoveDown(selectedIndex); break
                    case "swap": selectedIndex = Engine.rpnSwap(selectedIndex); break
                    case "dup": Engine.rpnDuplicate(selectedIndex); break
                    case "undo": Engine.rpnUndo(); break
                    case "delete": Engine.rpnDelete(selectedIndex); break
                    case "edit":
                        if (Engine.rpnStack.length > 0) {
                            var idx = selectedIndex > 0 ? selectedIndex : 1
                            var row = Engine.rpnStack[idx - 1]
                            if (row) {
                                input.text = row.value
                                input.cursorPosition = input.text.length
                                page.editingRpnIndex = idx
                                page.resultText = ""
                                page.errorText = ""
                            }
                        }
                        break
                    case "clear":
                        page.editingRpnIndex = 0
                        selectedIndex = -1
                        Engine.rpnClear()
                        page.resultText = ""
                        page.errorText = ""
                        break
                    }
                }
            }

            // Current operation (expression + result/preview + cursor/mode bar)
            Column {
                id: currentBlock
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }

                Rectangle {
                    anchors {
                        left: parent.left; right: parent.right
                        leftMargin: Theme.horizontalPageMargin; rightMargin: Theme.horizontalPageMargin
                    }
                    height: 1
                    color: Theme.rgba(Theme.highlightColor, 0.28)
                    visible: !page.isRpnMode && historyView.visibleCount > 0
                }

                // Expression input
                Item {
                    width: parent.width
                    height: operationsPane.rowScaleH
                    MouseArea {
                        anchors.fill: parent
                        enabled: Engine.keyboardInput && !page.resizeMode
                        onPressed: {
                            mouse.accepted = false
                            input.forceActiveFocus()
                            Qt.inputMethod.show()
                        }
                    }
                    TextInput {
                        id: input
                        anchors { left: parent.left; right: parent.right; margins: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                        readOnly: !Engine.keyboardInput || page.resizeMode
                        horizontalAlignment: TextInput.AlignRight
                        font.pixelSize: Math.min(Theme.fontSizeExtraLarge, Math.max(Theme.fontSizeMedium, parent.height * 0.48))
                        color: Theme.primaryColor
                        selectionColor: Theme.highlightBackgroundColor
                        cursorDelegate: Rectangle { width: 2; color: Theme.highlightColor
                            SequentialAnimation on opacity { loops: Animation.Infinite
                                NumberAnimation { to: 0; duration: 500 } NumberAnimation { to: 1; duration: 500 } } }
                        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                        onAccepted: page.calculate()
                        Keys.onReturnPressed: { page.calculate(); event.accepted = true }
                        Keys.onEnterPressed: { page.calculate(); event.accepted = true }
                        Component.onCompleted: forceActiveFocus()
                        onActiveFocusChanged: {
                            if (activeFocus && Engine.keyboardInput && page.status === PageStatus.Active) {
                                Qt.inputMethod.show()
                            } else if (!activeFocus && !Engine.keyboardInput && page.status === PageStatus.Active) {
                                forceActiveFocus()
                            }
                        }
                        Connections {
                            target: page
                            onStatusChanged: {
                                if (page.status === PageStatus.Active) {
                                    input.forceActiveFocus()
                                    if (Engine.keyboardInput) Qt.inputMethod.show()
                                } else if (Engine.keyboardInput) {
                                    Qt.inputMethod.hide()
                                }
                            }
                        }
                        Connections {
                            target: Engine
                            onKeyboardInputChanged: {
                                if (Engine.keyboardInput && page.status === PageStatus.Active) {
                                    input.forceActiveFocus()
                                    Qt.inputMethod.show()
                                } else if (!Engine.keyboardInput) {
                                    Qt.inputMethod.hide()
                                    if (page.status === PageStatus.Active) input.forceActiveFocus()
                                }
                            }
                        }
                        onTextChanged: previewTimer.restart()
                        Label {
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            visible: input.text === ""
                            text: qsTr("Enter expression")
                            color: Theme.secondaryColor
                            font.pixelSize: Math.min(Theme.fontSizeLarge, Math.max(Theme.fontSizeSmall, input.font.pixelSize * 0.8))
                        }
                    }
                }

                // Result / preview
                Item {
                    width: parent.width
                    height: operationsPane.rowScaleH
                    BackgroundItem {
                        anchors.fill: parent
                        enabled: page.resultText !== "" && !page.resizeMode
                        onClicked: { Clipboard.text = page.resultText; notice.show() }
                        onPressAndHold: page.insert(page.resultText)
                    }
                    Label {
                        id: resultLabel
                        anchors { left: parent.left; right: parent.right; margins: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                        horizontalAlignment: Text.AlignRight
                        text: page.errorText !== "" ? page.errorText
                              : (page.resultText !== "" ? "= " + page.resultText : page.previewText)
                        color: page.errorText !== "" ? Theme.secondaryHighlightColor
                               : (page.resultText !== "" ? Theme.highlightColor : Theme.secondaryColor)
                        font.pixelSize: Math.min(
                            page.resultText !== "" ? Theme.fontSizeExtraLarge : Theme.fontSizeLarge,
                            Math.max(Theme.fontSizeSmall, parent.height * 0.46)
                        )
                        fontSizeMode: Text.Fit
                        minimumPixelSize: Theme.fontSizeTiny
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                    }
                }

                // Cursor navigation & input-mode row
                Row {
                    id: toolbarRow
                    width: parent.width
                    height: operationsPane.toolbarH
                    IconButton {
                        id: inputModeButton
                        width: Theme.itemSizeSmall; height: parent.height
                        icon.source: Engine.keyboardInput ? "image://theme/icon-m-dialpad" : "image://theme/icon-m-keyboard"
                        onClicked: Engine.keyboardInput = !Engine.keyboardInput
                    }
                    Label {
                        id: notice
                        function show() { opacity = 1; hide.restart() }
                        width: parent.width - (Engine.keyboardInput ? 5 : 3) * Theme.itemSizeSmall
                        height: parent.height
                        verticalAlignment: Text.AlignVCenter
                        leftPadding: Theme.paddingSmall
                        text: qsTr("Copied")
                        color: Theme.secondaryColor
                        font.pixelSize: Theme.fontSizeExtraSmall
                        opacity: 0
                        Behavior on opacity { FadeAnimation { } }
                        Timer { id: hide; interval: 1200; onTriggered: notice.opacity = 0 }
                    }
                    IconButton {
                        width: Theme.itemSizeSmall; height: parent.height
                        icon.source: "image://theme/icon-m-left"
                        onClicked: if (input.cursorPosition > 0) input.cursorPosition -= 1
                    }
                    IconButton {
                        width: Theme.itemSizeSmall; height: parent.height
                        icon.source: "image://theme/icon-m-right"
                        onClicked: if (input.cursorPosition < input.text.length) input.cursorPosition += 1
                    }
                    IconButton {
                        visible: Engine.keyboardInput
                        width: Theme.itemSizeSmall; height: parent.height
                        icon.source: "image://theme/icon-m-clear"
                        onClicked: page.act("clear")
                    }
                    BackgroundItem {
                        visible: Engine.keyboardInput
                        width: Theme.itemSizeSmall; height: parent.height
                        onClicked: page.calculate()
                        Rectangle {
                            anchors { fill: parent; margins: Theme.paddingSmall / 2 }
                            radius: Theme.paddingSmall
                            color: Theme.rgba(Theme.highlightBackgroundColor, 0.5)
                        }
                        Label {
                            anchors.centerIn: parent
                            text: "="
                            color: Theme.highlightColor
                            font.pixelSize: Theme.fontSizeLarge
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: page.isLandscape && !Engine.keyboardInput
            x: operationsPane.width
            y: Theme.paddingMedium
            width: 1
            height: flick.height - 2 * Theme.paddingMedium
            color: Theme.rgba(Theme.secondaryColor, 0.25)
        }

        Keypad {
            id: keypad
            visible: !Engine.keyboardInput
            x: page.isLandscape ? operationsPane.width : 0
            y: page.isPortrait ? operationsPane.height : Theme.paddingSmall
            width: page.isLandscape ? flick.landscapeKeypadWidth : flick.width
            height: page.isPortrait
                ? Math.max(160, flick.portraitKeypadHeight - Theme.paddingMedium)
                : Math.max(160, flick.height - Theme.paddingSmall - Theme.paddingMedium)
            onInsertRequested: page.insert(text)
            onActionRequested: page.act(action)
        }

        // Live keypad/operations split resize overlay (opened from PullDownMenu)
        Item {
            id: resizeOverlay
            anchors.fill: parent
            visible: page.resizeMode
            z: 100

            MouseArea {
                anchors.fill: parent
                onClicked: page.resizeMode = false
            }

            // Live split guide line
            Rectangle {
                x: page.isLandscape ? operationsPane.width - width / 2 : 0
                y: page.isPortrait ? operationsPane.height - height / 2 : 0
                width: page.isLandscape ? 3 : parent.width
                height: page.isPortrait ? 3 : parent.height
                color: Theme.highlightColor
                opacity: 0.9
            }

            Rectangle {
                id: resizeCard
                readonly property real cardMargin: Theme.horizontalPageMargin
                width: Math.min(parent.width - 2 * cardMargin, Theme.itemSizeHuge * 3.4)
                height: resizeCol.implicitHeight + 2 * Theme.paddingLarge
                x: page.isPortrait ? (parent.width - width) / 2 : cardMargin
                y: Theme.itemSizeSmall
                radius: Theme.paddingMedium
                color: Theme.rgba(Theme.overlayBackgroundColor, 0.92)
                border.width: 1
                border.color: Theme.rgba(Theme.highlightColor, 0.5)

                // Swallow clicks inside the control card
                MouseArea { anchors.fill: parent }

                Column {
                    id: resizeCol
                    anchors {
                        left: parent.left; right: parent.right
                        verticalCenter: parent.verticalCenter
                        margins: Theme.paddingMedium
                    }
                    spacing: Theme.paddingSmall

                    Label {
                        x: Theme.paddingSmall
                        width: parent.width - 2 * x
                        text: qsTr("Resize keypad")
                        font.pixelSize: Theme.fontSizeMedium
                        color: Theme.highlightColor
                    }

                    Label {
                        x: Theme.paddingSmall
                        width: parent.width - 2 * x
                        text: qsTr("Keypad %1%  •  Operations %2%")
                            .arg(Math.round(Engine.keypadSplit * 100))
                            .arg(Math.round((1.0 - Engine.keypadSplit) * 100))
                        font.pixelSize: Theme.fontSizeSmall
                        color: Theme.primaryColor
                    }

                    Slider {
                        id: splitSlider
                        width: parent.width
                        minimumValue: 0.30
                        maximumValue: 0.65
                        stepSize: 0.01
                        value: Engine.keypadSplit
                        valueText: Math.round(value * 100) + "%"
                        onValueChanged: {
                            if (page.resizeMode)
                                Engine.keypadSplit = Math.round(value * 100) / 100
                        }
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Theme.paddingMedium
                        Button {
                            text: qsTr("Reset (45%)")
                            preferredWidth: Theme.buttonWidthSmall
                            onClicked: {
                                Engine.keypadSplit = 0.45
                                splitSlider.value = 0.45
                            }
                        }
                        Button {
                            text: qsTr("Done")
                            preferredWidth: Theme.buttonWidthSmall
                            onClicked: page.resizeMode = false
                        }
                    }
                }
            }
        }
    }
}
