pragma ComponentBehavior: Bound

import QtQuick
import "root:/components"

Item {
    id: toggleRow

    property string label: ""
    property bool checked: false

    property bool applies: true
    readonly property bool hit: toggleRow.applies && SettingsContext.shows(toggleRow, toggleRow.label)

    signal toggled

    width: parent.width
    height: 34
    visible: toggleRow.hit

    RowLabel {
        anchors.left: parent.left
        anchors.right: toggle.left
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: toggleRow.label
    }

    Toggle {
        id: toggle

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        checked: toggleRow.checked
        onToggled: toggleRow.toggled()
    }
}
