import QtQuick
import "root:/config"

// Stays at the top of the page while the rows scroll under it.
Rectangle {
    id: header

    default property alias content: column.data

    // The page area, whichever it is that scrolls this.
    property Item scroller: null

    // Read by the page area, which has nothing to scroll into view here.
    readonly property bool pinned: true

    Component.onCompleted: {
        for (let node = header.parent; node; node = node.parent) {
            if (node.contentY !== undefined) {
                header.scroller = node;
                return;
            }
        }
    }

    Binding {
        target: SettingsContext
        property: "pinnedHeight"
        value: header.visible ? header.height : 0
        restoreMode: Binding.RestoreValue
    }

    width: parent.width
    height: column.height + 10
    z: 1
    visible: !SettingsContext.searching
    color: Theme.solidBackground

    transform: Translate {
        y: header.scroller ? Math.max(header.scroller.contentY - header.y, 0) : 0
    }

    Column {
        id: column

        width: parent.width
        spacing: 10
    }
}
