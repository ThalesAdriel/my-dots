import QtQuick
import "root:/config"
import "root:/components"
import "root:/services"

BarButton {
    id: root

    readonly property bool badgeShown: Notifications.count > 0 && !Notifications.doNotDisturb

    // The two switches of the macOS control center, at the size and weight of the Font Awesome icons around them.
    readonly property int switchWidth: Math.round(Theme.iconSize * 7 / 6)
    readonly property int switchHeight: Math.round(Theme.iconSize * 0.42)
    readonly property int switchGap: Math.round(Theme.iconSize / 6)
    readonly property int iconHeight: root.switchHeight * 2 + root.switchGap

    highlighted: controlCenter.shown

    // One digit fits in the padding, more than that needs room of its own.
    rightPadding: Theme.iconPadding + (root.badgeShown ? badge.width - badge.height : 0)

    onPrimaryClicked: controlCenter.toggle()
    onSecondaryClicked: Notifications.doNotDisturb = !Notifications.doNotDisturb

    IconStack {
        iconWidth: root.switchWidth

        Canvas {
            id: switches

            readonly property bool quiet: Notifications.doNotDisturb

            // Room for the moon to stick out above.
            readonly property int bleed: 4

            // Grows with the badge, and cuts it and a gap around it out of the switches.
            readonly property real cut: badge.scale * badge.opacity

            x: Math.floor((parent.width - root.switchWidth) / 2)
            y: Math.floor((parent.height - root.iconHeight) / 2) - switches.bleed
            width: root.switchWidth + 6
            height: root.iconHeight + switches.bleed

            onQuietChanged: requestPaint()
            onCutChanged: requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                const size = root.switchHeight;
                const top = switches.bleed;
                const bottom = top + size + root.switchGap;
                ctx.reset();
                ctx.fillStyle = Theme.textPrimary;
                ctx.strokeStyle = Theme.textPrimary;

                // Off: an outline as thick as the ones of the font, with the knob on the left.
                const line = Theme.iconSize / 8;
                ctx.lineWidth = line;
                ctx.beginPath();
                ctx.roundedRect(line / 2, top + line / 2, root.switchWidth - line, size - line, (size - line) / 2, (size - line) / 2);
                ctx.stroke();
                ctx.beginPath();
                ctx.arc(size / 2, top + size / 2, size / 2, 0, Math.PI * 2);
                ctx.fill();

                // On: filled, with the knob cut out on the right.
                ctx.beginPath();
                ctx.roundedRect(0, bottom, root.switchWidth, size, size / 2, size / 2);
                ctx.fill();
                ctx.globalCompositeOperation = "destination-out";
                ctx.beginPath();
                ctx.arc(root.switchWidth - size / 2, bottom + size / 2, size / 2 - 1, 0, Math.PI * 2);
                ctx.fill();

                if (switches.cut > 0) {
                    const cutWidth = (badge.width + 3) * switches.cut;
                    const cutHeight = (badge.height + 3) * switches.cut;
                    ctx.beginPath();
                    ctx.roundedRect(badge.x - switches.x + (badge.width - cutWidth) / 2, badge.y - switches.y + (badge.height - cutHeight) / 2, cutWidth, cutHeight, cutHeight / 2, cutHeight / 2);
                    ctx.fill();
                }

                if (!switches.quiet)
                    return;

                // Do not disturb: the moon of the macOS focus where the badge goes.
                const moon = Math.round(Theme.iconSize * 0.75);
                ctx.font = "900 " + moon + "px '" + Theme.iconFamily + "'";
                ctx.textAlign = "center";
                ctx.lineJoin = "round";
                ctx.lineWidth = 3;
                ctx.strokeText(Glyphs.moon, root.switchWidth, moon);
                ctx.globalCompositeOperation = "source-over";
                ctx.fillText(Glyphs.moon, root.switchWidth, moon);
            }
        }

        Rectangle {
            id: badge

            x: switches.x + root.switchWidth - 5
            y: Math.max(switches.y - 1, 1)
            width: Math.max(Math.ceil(badgeLabel.implicitWidth) + 4, badge.height)
            height: 11
            radius: badge.height / 2
            color: Theme.accent

            opacity: root.badgeShown ? 1 : 0
            scale: root.badgeShown ? 1 : 0.4

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.durationBase
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.easingCurve
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.durationSlow
                    easing.type: Easing.OutBack
                }
            }

            Text {
                id: badgeLabel
                anchors.centerIn: parent
                text: Notifications.count > 9 ? "9+" : String(Notifications.count)
                color: Theme.textPrimary
                font.family: Theme.monoFamily
                font.pixelSize: 9
                font.weight: Font.Bold
            }
        }
    }

    ControlCenter {
        id: controlCenter
        anchorItem: root
    }

    BarTooltip {
        anchorItem: root
        shown: root.containsMouse && !controlCenter.shown
        text: {
            const count = Notifications.count === 1 ? "1 notification" : Notifications.count + " notifications";
            return Notifications.doNotDisturb ? "Do not disturb, " + count : count;
        }
    }
}
