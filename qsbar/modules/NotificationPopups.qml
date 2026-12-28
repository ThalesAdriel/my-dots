pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "root:/config"
import "root:/components"
import "root:/services"

// One surface for both toast styles, since only the placement and the card change.
// Wrapped in LazyLoader so 0 EGL swapchain/surface memory sits in RAM when no toast popups are active.
Scope {
    id: scope

    LazyLoader {
        id: windowLoader

        active: Notifications.popups.length > 0

        onActiveChanged: {
            if (!windowLoader.active)
                Qt.callLater(gc);
        }

        PanelWindow {
            id: root

    readonly property bool integrated: Settings.notificationStyle === "integrated"

    // Blur follows whichever surface the toast belongs to.
    WlrLayershell.namespace: root.integrated ? Theme.toastLayerNamespace : Theme.panelLayerNamespace

    readonly property int cardWidth: Settings.notificationWidth

    // The flare that joins the block to the bar.
    readonly property int fillet: root.integrated && Settings.outerCorners ? Settings.outerCornerRadius : 0

    // How far up the rounded corners of a bar without flares start.
    readonly property int barCorner: root.integrated && !Settings.outerCorners ? Settings.barRadius : 0

    // The block and the bar are one shape, so something critical outlines both.
    readonly property bool critical: {
        for (const toast of stack.children) {
            if (toast.critical === true)
                return true;
        }
        return false;
    }

    // Same corner as the bell and the control centre it belongs to, and as wide as the bar for the outline to follow it.
    anchors {
        top: true
        left: root.integrated
        right: true
    }

    margins.top: root.integrated ? -root.barCorner : Settings.panelGap
    margins.right: root.integrated ? 0 : 8

    exclusiveZone: 0
    color: "transparent"

    visible: Notifications.popups.length > 0
    implicitWidth: root.cardWidth + root.fillet * 2
    implicitHeight: Math.max(root.heldHeight, 1)

    // The window only grows while toasts are up, and when it does it takes room to spare.
    // ponytail: a fixed slack, so a toast growing by more than that costs a second resize.
    property int heldHeight: 0
    readonly property int slack: 240

    // For all the toasts once they are open.
    readonly property int needed: {
        let height = 0;
        for (const toast of stack.children) {
            if (toast.fullHeight !== undefined)
                height += toast.fullHeight + stack.spacing;
        }
        return height > 0 ? Math.ceil(height) + root.barCorner + outline.thickness : 0;
    }

    function hold(): void {
        if (root.needed > root.heldHeight)
            root.heldHeight = root.heldHeight > 0 ? root.needed + root.slack : root.needed;
    }

    onNeededChanged: root.hold()

    onVisibleChanged: {
        if (!root.visible)
            root.heldHeight = 0;
        root.hold();
    }

    mask: Region {
        item: surface
    }

    // The block itself, inset from the screen edge by the width of its own flare.
    Item {
        id: surface

        anchors.right: parent.right
        anchors.rightMargin: root.fillet
        anchors.top: parent.top
        anchors.topMargin: root.barCorner

        width: root.cardWidth
        implicitHeight: stack.implicitHeight

        // Cut to its own height, as the window used to cut it.
        clip: true

        // Single background shifted up by cardRadius so its top corners are clipped square against the bar without double-blending translucent alpha.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            y: -Theme.cardRadius
            height: parent.height + Theme.cardRadius
            visible: root.integrated
            color: Theme.barBackground
            radius: Theme.cardRadius
        }

        Column {
            id: stack

            width: parent.width

            // Floating toasts are separate cards and stand apart; integrated ones are one surface and must not.
            spacing: root.integrated ? 0 : 8

            Repeater {
                // A plain javascript array as a model rebuilds every delegate on each change.
                model: ScriptModel {
                    values: Notifications.popups
                }

                delegate: Item {
                    id: wrapper

                    required property var modelData
                    required property int index

                    // 0 means it never times out on its own: critical urgency, or the app asked for that explicitly.
                    readonly property int timeout: Notifications.popupTimeout(wrapper.modelData)

                    property bool closing: false
                    property bool dismissOnFinish: false
                    property bool dropped: false

                    readonly property real fullHeight: card.implicitHeight

                    // Not before there is a window to see it in.
                    property bool created: false
                    readonly property bool open: wrapper.created && root.backingWindowVisible

                    readonly property bool critical: wrapper.open && !wrapper.closing && card.item.critical

                    // Of the same app, and there is one of them on screen already: this one comes in where that one was.
                    readonly property int more: Notifications.coveredBy(wrapper.modelData)

                    // Where the card comes in from.
                    readonly property real slideX: root.integrated || wrapper.more > 0 ? 0 : wrapper.width
                    readonly property real slideY: root.integrated || wrapper.more > 0 ? -14 : 0

                    function finish(dismiss: bool): void {
                        if (wrapper.closing)
                            return;
                        wrapper.dismissOnFinish = dismiss;
                        wrapper.closing = true;
                        removeTimer.start();
                    }

                    width: stack.width

                    // Integrated ones come down from the bar like its panels.
                    height: wrapper.closing || (root.integrated && !wrapper.open && wrapper.more === 0) ? 0 : wrapper.fullHeight
                    clip: true

                    Behavior on height {
                        NumberAnimation {
                            duration: Theme.durationBase
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.easingCurve
                        }
                    }

                    HoverHandler {
                        id: hover
                    }

                    // Holds the notification alive for as long as this toast exists.
                    RetainableLock {
                        object: wrapper.modelData === Notifications.keyToast ? null : wrapper.modelData
                        locked: true

                        // The app withdrew it.
                        onDropped: {
                            wrapper.dropped = true;
                            wrapper.finish(false);
                        }
                    }

                    // New text gets the whole time again, as with a volume key held down.
                    Connections {
                        target: wrapper.modelData

                        function onSummaryChanged(): void {
                            if (expiry.running)
                                expiry.restart();
                        }
                    }

                    Timer {
                        id: expiry

                        interval: Math.max(wrapper.timeout, 1)
                        running: wrapper.timeout > 0 && !wrapper.closing && !hover.hovered
                        onTriggered: wrapper.finish(false)
                    }

                    Timer {
                        id: removeTimer

                        interval: Theme.durationBase
                        onTriggered: {
                            const notification = wrapper.modelData;

                            if (wrapper.dropped)
                                Notifications.removePopup(notification);
                            else if (wrapper.dismissOnFinish)
                                Notifications.close(notification);
                            else
                                Notifications.releasePopup(notification);
                        }
                    }

                    // Both cards take the same properties and raise the same signal.
                    Loader {
                        id: card

                        width: wrapper.width
                        x: wrapper.slideX
                        y: wrapper.slideY
                        opacity: 0

                        sourceComponent: root.integrated ? integratedCard : floatingCard
                    }

                    Component {
                        id: integratedCard

                        BarNotification {
                            notification: wrapper.modelData
                            more: wrapper.more
                            width: wrapper.width
                            onCloseRequested: wrapper.finish(true)
                        }
                    }

                    Component {
                        id: floatingCard

                        NotificationCard {
                            notification: wrapper.modelData
                            more: wrapper.more
                            width: wrapper.width
                            onCloseRequested: wrapper.finish(true)
                        }
                    }

                    // One surface means nothing separates two stacked toasts, so a hairline does.
                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12

                        height: 1
                        visible: root.integrated && wrapper.index > 0
                        color: Qt.rgba(1, 1, 1, 0.08)
                        opacity: card.opacity
                    }

                    Component.onCompleted: wrapper.created = true
                    onOpenChanged: {
                        if (wrapper.open)
                            entrance.start();
                    }
                    onClosingChanged: {
                        if (wrapper.closing)
                            exit.start();
                    }

                    ParallelAnimation {
                        id: entrance

                        NumberAnimation {
                            target: card
                            property: "x"
                            to: 0
                            duration: Theme.durationSlow
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.easingCurve
                        }
                        NumberAnimation {
                            target: card
                            property: "y"
                            to: 0
                            duration: Theme.durationSlow
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.easingCurve
                        }
                        NumberAnimation {
                            target: card
                            property: "opacity"
                            to: 1
                            duration: Theme.durationSlow
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.easingCurve
                        }
                    }

                    ParallelAnimation {
                        id: exit

                        NumberAnimation {
                            target: card
                            property: "x"
                            to: wrapper.slideX
                            duration: Theme.durationBase
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.easingCurve
                        }
                        NumberAnimation {
                            target: card
                            property: "y"
                            to: wrapper.slideY
                            duration: Theme.durationBase
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.easingCurve
                        }
                        NumberAnimation {
                            target: card
                            property: "opacity"
                            to: 0
                            duration: Theme.durationBase
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.easingCurve
                        }
                    }
                }
            }
        }
    }

    // The two quarter circles that flare the block back out into the bar above it, filled with the bar's own colour so the three read as one shape.
    // The flares end where the block does.
    Item {
        anchors.right: surface.left
        anchors.top: surface.top
        width: root.fillet
        height: Math.min(root.fillet, surface.height)
        clip: true

        OuterCorner {
            size: root.fillet
            fillColor: Theme.barBackground
            centreRight: true
        }
    }

    Item {
        anchors.left: surface.right
        anchors.top: surface.top
        width: root.fillet
        height: Math.min(root.fillet, surface.height)
        clip: true

        OuterCorner {
            size: root.fillet
            fillColor: Theme.barBackground
            centreRight: false
        }
    }

    BarOutline {
        id: outline

        width: parent.width
        y: root.barCorner
        block: surface
        fillet: root.fillet
        barCorner: root.barCorner
        hasBar: Monitors.bar.includes(root.screen)

        opacity: root.integrated && root.critical ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durationFast
            }
        }
    }
        }
    }
}
