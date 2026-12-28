import QtQuick
import "root:/config"

// The knob stretches on its way and squashes against the end it arrives at.
Rectangle {
    id: root

    property bool checked: false

    readonly property int gap: Math.round(root.height / 8)
    readonly property int knobSize: root.height - root.gap * 2

    // From 0, off, to 1, on. It goes a little past the end and comes back.
    property real position: root.checked ? 1 : 0

    // How much longer than round the knob is: most halfway, and shorter past the end.
    readonly property real stretch: 1.5 * root.position * (1 - root.position) + 0.2 * root.press
    property real press: mouse.containsPress ? 1 : 0

    signal toggled

    implicitWidth: 44
    implicitHeight: 24
    radius: Theme.pill(root.height)
    color: root.checked ? Theme.accent : Theme.fillTrack

    activeFocusOnTab: true
    Keys.onSpacePressed: root.toggled()
    Keys.onReturnPressed: root.toggled()
    Keys.onEnterPressed: root.toggled()

    Behavior on color {
        ColorAnimation {
            duration: Theme.durationBase
        }
    }

    Behavior on position {
        NumberAnimation {
            duration: Theme.durationSlow
            easing.type: Easing.OutBack
        }
    }

    Behavior on press {
        NumberAnimation {
            duration: Theme.durationFast
        }
    }

    FocusRing {
        radius: Theme.pill(root.height + 6)
    }

    Rectangle {
        // Thinner as it gets longer, and never out of the track.
        width: root.knobSize * (1 + root.stretch)
        height: root.knobSize / (1 + root.stretch)
        radius: Theme.pill(height)
        x: root.gap + Math.min(Math.max(root.position, 0), 1) * (root.width - root.gap * 2 - width)
        y: (root.height - height) / 2
        color: Theme.textPrimary
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        onClicked: root.toggled()
    }
}
