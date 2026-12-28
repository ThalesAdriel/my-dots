import QtQuick
import QtQuick.Shapes
import "root:/config"

// One line just outside the bar and what hangs from it, from one side of the screen to the other. It starts at the bottom of the bar.
Shape {
    id: root

    // What hangs from the bar, at the right of the screen, and how wide the flares that join them are.
    required property Item block
    required property int fillet

    // The rounded corner of a bar without flares.
    required property int barCorner

    // Without a bar on this screen the line only goes around the block.
    required property bool hasBar

    readonly property int thickness: 1

    // The line is drawn by its middle, half of it away from what it goes around.
    readonly property real half: root.thickness / 2
    readonly property real blockLeft: root.block.x - root.half
    readonly property real blockRight: root.block.x + root.block.width + root.half
    readonly property real flare: root.fillet - root.half
    readonly property real corner: Theme.cardRadius + root.half

    // Never so short that the corners meet, which only happens as the block closes.
    readonly property real blockBottom: Math.max(root.block.height, root.fillet + Theme.cardRadius) + root.half

    // The flare of the block meets the one of the bar in a tip.
    readonly property real tipX: root.width - root.fillet / 2
    readonly property real tipY: root.fillet - Math.sqrt(root.flare * root.flare - root.fillet * root.fillet / 4)

    // From the left side of the screen to under the bar.
    readonly property string start: {
        if (!root.hasBar)
            return `M ${root.blockLeft - Math.max(root.flare, 0)} ${root.half}`;
        if (root.fillet > 0)
            return `M ${root.half} ${root.fillet} ${root.arc(root.flare, true, root.fillet, root.half)}`;
        return `M ${-root.half} ${-root.barCorner} ${root.arc(root.barCorner + root.half, false, root.barCorner, root.half)}`;
    }

    // Back up the right side of the block, which without flares is the one of the screen.
    readonly property string end: {
        if (root.fillet <= 0)
            return "";
        if (!root.hasBar)
            return `V ${root.fillet} ${root.arc(root.flare, true, root.width, root.half)}`;
        return `V ${root.fillet} ${root.arc(root.flare, true, root.tipX, root.tipY)} ${root.arc(root.flare, true, root.width - root.half, root.fillet)}`;
    }

    function arc(radius: real, clockwise: bool, x: real, y: real): string {
        return `A ${radius} ${radius} 0 0 ${clockwise ? 1 : 0} ${x} ${y}`;
    }

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeColor: Theme.urgent
        strokeWidth: root.thickness
        fillColor: "transparent"
        capStyle: ShapePath.FlatCap
        joinStyle: ShapePath.MiterJoin

        PathSvg {
            path: [
                root.start,
                root.fillet > 0 ? `H ${root.blockLeft - root.flare} ${root.arc(root.flare, true, root.blockLeft, root.fillet)}` : `H ${root.blockLeft}`,
                `V ${root.blockBottom - root.corner}`,
                root.arc(root.corner, false, root.blockLeft + root.corner, root.blockBottom),
                `H ${root.blockRight - root.corner}`,
                root.arc(root.corner, false, root.blockRight, root.blockBottom - root.corner),
                root.end
            ].join(" ")
        }
    }
}
