import QtQuick
import "root:/config"
import "root:/components"
import "root:/services"

// The screen capture dot, the way macOS puts one in the menu bar.
BarButton {
    id: root

    IconStack {
        glyph: Glyphs.circle
        glyphSize: Theme.iconSize - 2

        IconText {
            id: dot

            anchors.centerIn: parent
            text: Glyphs.circle
            color: Theme.urgent
            font.pixelSize: Theme.iconSize - 2

            // Slow enough to read as a state rather than as an alarm.
            SequentialAnimation on opacity {
                running: true
                loops: Animation.Infinite

                NumberAnimation {
                    from: 1.0
                    to: 0.35
                    duration: 1100
                    easing.type: Easing.InOutSine
                }
                NumberAnimation {
                    from: 0.35
                    to: 1.0
                    duration: 1100
                    easing.type: Easing.InOutSine
                }
            }
        }
    }

    BarTooltip {
        anchorItem: root
        shown: root.containsMouse
        text: "Recording the screen, " + Recording.elapsedLabel
    }
}
