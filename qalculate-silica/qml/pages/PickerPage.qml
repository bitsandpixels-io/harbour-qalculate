import QtQuick 2.0
import Sailfish.Silica 1.0

// Generic searchable single-choice list. model: [{label, subtitle, value}]
Page {
    id: page
    allowedOrientations: Orientation.All
    property string title
    property var items: []
    property var callback
    property string filter: ""

    function matches(it) {
        if (filter === "") return true
        var f = filter.toLowerCase()
        return it.label.toLowerCase().indexOf(f) >= 0 ||
               (it.subtitle && it.subtitle.toLowerCase().indexOf(f) >= 0)
    }
    function rebuild() {
        listModel.clear()
        for (var i = 0; i < items.length; i++)
            if (matches(items[i])) listModel.append({ label: items[i].label, subtitle: items[i].subtitle || "", idx: i })
    }
    Component.onCompleted: rebuild()
    onFilterChanged: rebuild()

    ListModel { id: listModel }

    SilicaListView {
        anchors.fill: parent
        model: listModel
        header: Column {
            width: parent.width
            PageHeader { title: page.title }
            SearchField {
                width: parent.width
                placeholderText: qsTr("Search")
                onTextChanged: page.filter = text
                EnterKey.iconSource: "image://theme/icon-m-enter-close"
                EnterKey.onClicked: focus = false
            }
        }
        delegate: ListItem {
            contentHeight: Theme.itemSizeMedium
            onClicked: { page.callback(page.items[idx]); pageStack.pop() }
            Column {
                anchors { left: parent.left; right: parent.right; margins: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                Label { width: parent.width; text: label; truncationMode: TruncationMode.Fade
                    color: highlighted ? Theme.highlightColor : Theme.primaryColor }
                Label { width: parent.width; text: subtitle; visible: subtitle !== ""
                    font.pixelSize: Theme.fontSizeExtraSmall; color: Theme.secondaryColor; truncationMode: TruncationMode.Fade }
            }
        }
        VerticalScrollDecorator { }
    }
}
