import QtQuick
import "root:/config"

// Material 3 segmented slider respecting Theme.radius and Theme.squareCorners.
Item {
    id: root

    property real value: 0
    property real maximum: 1.0
    property color fillColor: Theme.accent

    signal moved(real newValue)

    readonly property real ratio: root.maximum > 0 ? Math.min(Math.max(root.value / root.maximum, 0), 1) : 0
    readonly property int trackHeight: 12
    readonly property int handleGap: 4
    readonly property real outerRadius: Theme.squareCorners ? 0 : Math.min(Theme.radius, root.trackHeight / 2)
    readonly property real innerRadius: Theme.squareCorners ? 0 : Math.min(2, Theme.radius)

    // Single animated position driver so active track, handle, and inactive track move in exact lockstep.
    property real displayRatio: root.ratio

    Behavior on displayRatio {
        enabled: !dragArea.pressed
        NumberAnimation {
            duration: Theme.durationFast
            easing.type: Easing.Bezier
            easing.bezierCurve: Theme.easingCurve
        }
    }

    implicitHeight: 24
    implicitWidth: 120

    function applyPosition(positionX: real): void {
        if (root.width <= 0)
            return;
        const clamped = Math.min(Math.max(positionX / root.width, 0), 1);
        root.moved(clamped * root.maximum);
    }

    // Active track (left of handle gap).
    Rectangle {
        id: activeTrack

        x: 0
        width: Math.max(0, handleBar.x - root.handleGap)
        height: root.trackHeight
        anchors.verticalCenter: parent.verticalCenter
        visible: width > 0.5

        topLeftRadius: root.outerRadius
        bottomLeftRadius: root.outerRadius
        topRightRadius: root.innerRadius
        bottomRightRadius: root.innerRadius
        color: root.fillColor
    }

    // Inactive track (right of handle gap) with Material 3 end stop indicator.
    Rectangle {
        id: inactiveTrack

        x: handleBar.x + handleBar.width + root.handleGap
        width: Math.max(0, root.width - x)
        height: root.trackHeight
        anchors.verticalCenter: parent.verticalCenter
        visible: width > 0.5

        topLeftRadius: root.innerRadius
        bottomLeftRadius: root.innerRadius
        topRightRadius: root.outerRadius
        bottomRightRadius: root.outerRadius
        color: Theme.fillTrack

        Rectangle {
            width: 3
            height: 3
            radius: Theme.squareCorners ? 0 : 1.5
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            color: root.fillColor
            opacity: 0.55
            visible: root.ratio < 0.96 && parent.width >= 10
        }
    }

    // Material 3 vertical bar handle.
    Rectangle {
        id: handleBar

        width: dragArea.pressed ? 2.5 : (dragArea.containsMouse ? 4.5 : 4)
        height: 22
        radius: Theme.squareCorners ? 0 : Math.min(Theme.radius, width / 2)
        anchors.verticalCenter: parent.verticalCenter

        x: Math.min(Math.max(root.displayRatio * root.width - width / 2, 0), Math.max(0, root.width - width))
        color: (dragArea.pressed || dragArea.containsMouse) ? Qt.lighter(root.fillColor, 1.18) : root.fillColor

        Behavior on width {
            NumberAnimation {
                duration: Theme.durationFast
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.easingCurve
            }
        }

        Behavior on color {
            ColorAnimation {
                duration: Theme.durationFast
            }
        }
    }

    MouseArea {
        id: dragArea

        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.PointingHandCursor

        onPressed: event => root.applyPosition(event.x)
        onPositionChanged: event => {
            if (dragArea.pressed)
                root.applyPosition(event.x);
        }
    }
}
