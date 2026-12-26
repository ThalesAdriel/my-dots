import QtQuick
import "root:/config"

// One thing on a ScreenPreview: a click opens its settings, dragging moves it and its corner makes it bigger.
Item {
    id: part

    required property ScreenPreview stage
    required property string name

    property bool movable: true

    // What the corner changes, or 0 with nothing to change.
    property real size: 0

    // How far an arrow key takes it, and ten times that with Shift.
    property real keyStep: 1

    // Where it grows from, as a fraction of it.
    property point origin: Qt.point(0.5, 0.5)

    // A scale of its own, on top of the preview's.
    property real factor: 1

    readonly property bool chosen: part.stage.current === part.name
    readonly property int snapDistance: 6

    // The middle of it, from the top left of the screen.
    signal moved(real middleX, real middleY)
    signal resized(real newSize)

    function middle(): point {
        return part.mapToItem(part.stage.canvas, part.width / 2, part.height / 2);
    }

    // Kept on the screen, and pulled to the middle of it when `snaps`.
    function place(x: real, y: real, snaps: bool): void {
        const halfWidth = Math.min(part.width * part.factor, part.stage.screenWidth) / 2;
        const halfHeight = Math.min(part.height * part.factor, part.stage.screenHeight) / 2;
        const centre = part.stage.screenWidth / 2;
        const near = Math.abs(x - centre) * part.stage.zoom < part.snapDistance;
        part.stage.centred = snaps && near;
        part.moved(snaps && near ? centre : Math.min(Math.max(x, halfWidth), part.stage.screenWidth - halfWidth), Math.min(Math.max(y, halfHeight), part.stage.screenHeight - halfHeight));
    }

    function nudge(event: var, x: int, y: int): void {
        if (!part.movable)
            return;
        const step = part.keyStep * (event.modifiers & Qt.ShiftModifier ? 10 : 1);
        const from = part.middle();
        part.place(from.x + x * step, from.y + y * step, false);
    }

    activeFocusOnTab: true
    onActiveFocusChanged: {
        if (part.activeFocus)
            part.stage.picked(part.name);
    }

    Keys.onLeftPressed: event => part.nudge(event, -1, 0)
    Keys.onRightPressed: event => part.nudge(event, 1, 0)
    Keys.onUpPressed: event => part.nudge(event, 0, -1)
    Keys.onDownPressed: event => part.nudge(event, 0, 1)

    MouseArea {
        id: body

        property point grab
        property point from
        property bool dragging: false

        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: part.movable ? Qt.SizeAllCursor : Qt.PointingHandCursor

        onPressed: event => {
            part.forceActiveFocus();
            part.stage.picked(part.name);
            body.grab = body.mapToItem(part.stage.canvas, event.x, event.y);
            body.from = part.middle();
        }
        onPositionChanged: event => {
            if (!body.pressed || !part.movable)
                return;
            const point = body.mapToItem(part.stage.canvas, event.x, event.y);
            const x = point.x - body.grab.x;
            const y = point.y - body.grab.y;

            // A click that trembles is still a click.
            if (!body.dragging && Math.max(Math.abs(x), Math.abs(y)) * part.stage.zoom < 4)
                return;
            body.dragging = true;
            part.place(body.from.x + x, body.from.y + y, true);
        }
        onReleased: body.drop()
        onCanceled: body.drop()

        function drop(): void {
            body.dragging = false;
            part.stage.centred = false;
        }
    }

    // Back at the scale of the settings window, for a line that is one pixel wide.
    Item {
        id: frame

        readonly property real scaling: part.stage.zoom * part.factor

        width: part.width * frame.scaling
        height: part.height * frame.scaling
        transformOrigin: Item.TopLeft
        scale: 1 / frame.scaling

        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            color: "transparent"
            border.width: 1
            border.color: part.chosen ? Theme.textPrimary : Theme.textSecondary
            visible: part.chosen || body.containsMouse
        }

        Rectangle {
            id: corner

            anchors.horizontalCenter: parent.right
            anchors.verticalCenter: parent.bottom
            anchors.horizontalCenterOffset: 4
            anchors.verticalCenterOffset: 4
            width: 9
            height: 9
            radius: Theme.squareCorners ? 0 : 2
            color: Theme.accent
            border.width: 1
            border.color: Theme.textPrimary
            visible: part.chosen && part.size > 0

            MouseArea {
                id: grip

                property point still
                property real reach: 1
                property real from: 0

                function distance(event: var): real {
                    const point = grip.mapToItem(part.stage.canvas, event.x, event.y);
                    return Math.max(Math.hypot(point.x - grip.still.x, point.y - grip.still.y), 1);
                }

                anchors.fill: parent
                anchors.margins: -5
                preventStealing: true
                cursorShape: Qt.SizeFDiagCursor

                onPressed: event => {
                    grip.still = part.mapToItem(part.stage.canvas, part.width * part.origin.x, part.height * part.origin.y);
                    grip.from = part.size;
                    grip.reach = grip.distance(event);
                }
                onPositionChanged: event => {
                    if (grip.pressed)
                        part.resized(grip.from * grip.distance(event) / grip.reach);
                }
            }
        }
    }
}
