pragma ComponentBehavior: Bound

import QtQuick
import "root:/config"

// The keys of a shortcut ("Super + Q"), each drawn as one.
Row {
    id: keyCaps

    property string combo: ""

    spacing: 4

    Repeater {
        model: keyCaps.combo.split(" + ")

        delegate: Rectangle {
            id: keycap

            required property string modelData

            width: capText.implicitWidth + 12
            height: 22
            radius: Theme.radius
            color: Theme.fillTrack
            border.width: 1
            border.color: Theme.cardBorder

            Text {
                id: capText

                anchors.centerIn: parent
                text: keycap.modelData
                textFormat: Text.PlainText
                color: Theme.textPrimary
                font.family: Theme.monoFamily
                font.pixelSize: Theme.fontSizeSmall - 1
            }
        }
    }
}
