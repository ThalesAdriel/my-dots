import QtQuick
import "root:/config"
import "root:/components"
import "root:/services"

// The Font Awesome battery at any level, with the state on top of it, backed by the Battery service.
BarButton {
    id: root

    readonly property bool present: Battery.present
    readonly property real level: Battery.level
    readonly property int percent: Battery.percent
    readonly property bool charging: Battery.charging
    readonly property bool low: Battery.low

    // Done charging, which the full battery already says on its own, charger or not.
    readonly property bool full: root.percent >= 100 || (Battery.full && !Battery.chargeLimited)

    // The state, over the battery unless the percentage is already there.
    readonly property string powerGlyph: {
        if (!root.present)
            return Glyphs.xmark;
        if (Battery.pluggedIn && !root.full)
            return root.charging ? Glyphs.bolt : Glyphs.plug;
        return root.saverMode ? Glyphs.plus : "";
    }
    readonly property bool glyphInside: root.powerGlyph !== "" && !root.showInsideNumber
    readonly property bool glyphOutside: root.powerGlyph !== "" && root.showInsideNumber
    readonly property bool saverMode: root.present && !root.charging && (PowerProfiles.active === "power-saver" || Battery.chargeLimited)
    readonly property string percentStyle: {
        const s = Settings.batteryPercentStyle;
        if (s === "left" || s === "inside")
            return s;
        return "right";
    }
    readonly property bool showNumber: root.present && Settings.showBatteryPercent
    readonly property bool showInsideNumber: root.showNumber && root.percentStyle === "inside"
    readonly property bool showLeftNumber: root.showNumber && root.percentStyle === "left"
    readonly property bool showRightNumber: root.showNumber && root.percentStyle === "right"

    // The proportions of the Font Awesome battery, in whole pixels and as tall as the volume icon next to it.
    readonly property int bodyHeight: Math.min(Math.round(Theme.iconSize * 0.92), Theme.barHeight - 6)
    readonly property int bodyWidth: Math.round(root.bodyHeight * 1.65)
    readonly property int outlineWidth: Math.max(1, Math.round(root.bodyHeight * 0.18))
    readonly property int tipHeight: Math.round(root.bodyHeight * 0.45)
    readonly property int percentFontSize: Math.round(root.bodyHeight * 0.82)

    // Room for the state to stick out above and below.
    readonly property int bleed: 2

    // With something on top the battery is solid, and the empty part only faded, because an outline would run into it.
    readonly property bool solid: root.glyphInside || root.showInsideNumber

    readonly property color accentTone: {
        if (!root.present)
            return Theme.textMuted;
        if (root.charging && !root.full)
            return "#2ec27e";
        if (root.low)
            return "#ff3b30";
        if (root.saverMode)
            return "#f5c211";
        return Theme.textPrimary;
    }

    readonly property color filledTextColor: root.low && !root.charging ? "#ffffff" : "#111111"

    component PercentText: Text {
        width: root.bodyWidth
        height: batteryCanvas.height
        visible: root.showInsideNumber
        text: String(root.percent)
        font.family: Theme.sansFamily
        font.pixelSize: root.percentFontSize
        font.weight: Font.Bold
        font.letterSpacing: root.percent >= 100 ? -0.6 : -0.3
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        renderType: Text.NativeRendering
    }

    highlighted: batteryPopup.shown
    leftPadding: root.showLeftNumber ? Theme.textPadding : Theme.iconPadding
    rightPadding: root.showRightNumber || root.glyphOutside ? Theme.textPadding : Theme.iconPadding
    contentSpacing: root.showLeftNumber || root.showRightNumber ? 2 : 0
    onPrimaryClicked: batteryPopup.toggle()

    BarText {
        visible: root.showLeftNumber
        text: root.percent + "%"
        font.family: Theme.monoFamily
        font.pixelSize: Theme.fontSizeSmall
        color: root.low ? "#ff3b30" : Theme.textPrimary

        Behavior on color {
            ColorAnimation {
                duration: Theme.durationBase
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.easingCurve
            }
        }
    }

    IconStack {
        iconWidth: batteryCanvas.width

        Canvas {
            id: batteryCanvas

            property color tone: root.accentTone
            property real level: Math.min(Math.max(root.level, 0), 1)
            readonly property int filled: Math.round(batteryCanvas.level * root.bodyWidth)
            readonly property bool solid: root.solid
            readonly property string glyph: root.glyphInside ? root.powerGlyph : ""

            anchors.centerIn: parent
            width: root.bodyWidth + 2
            height: root.bodyHeight + root.bleed * 2

            onToneChanged: requestPaint()
            onLevelChanged: requestPaint()
            onSolidChanged: requestPaint()
            onGlyphChanged: requestPaint()

            Behavior on tone {
                ColorAnimation {
                    duration: Theme.durationBase
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.easingCurve
                }
            }
            Behavior on level {
                NumberAnimation {
                    duration: Theme.durationBase
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.easingCurve
                }
            }

            function drawBody(ctx: var): void {
                const radius = root.bodyHeight * 0.27;
                ctx.beginPath();
                ctx.roundedRect(0, root.bleed, root.bodyWidth, root.bodyHeight, radius, radius);
                ctx.roundedRect(root.bodyWidth - 1, root.bleed + (root.bodyHeight - root.tipHeight) / 2, 3, root.tipHeight, 1, 1);
                ctx.fill();
            }

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                ctx.fillStyle = batteryCanvas.tone;

                if (batteryCanvas.solid) {
                    // The tip only fills up with the battery full.
                    const edge = batteryCanvas.level >= 1 ? width : batteryCanvas.filled;
                    ctx.globalAlpha = 0.4;
                    batteryCanvas.drawBody(ctx);
                    ctx.globalAlpha = 1;
                    ctx.clearRect(0, 0, edge, height);
                    ctx.save();
                    ctx.beginPath();
                    ctx.rect(0, 0, edge, height);
                    ctx.clip();
                    batteryCanvas.drawBody(ctx);
                    ctx.restore();
                } else {
                    const line = root.outlineWidth;
                    const inner = root.bodyWidth - (line + 1) * 2;
                    batteryCanvas.drawBody(ctx);
                    ctx.clearRect(line, root.bleed + line, root.bodyWidth - line * 2, root.bodyHeight - line * 2);
                    if (batteryCanvas.level > 0)
                        ctx.fillRect(line + 1, root.bleed + line + 1, Math.max(Math.round(inner * batteryCanvas.level), 2), root.bodyHeight - (line + 1) * 2);
                }

                if (batteryCanvas.glyph === "")
                    return;

                // A gap cut around the state, so it reads over any level.
                const x = root.bodyWidth / 2;
                // Font Awesome centers its icons 3/8 of their size above the baseline.
                const y = (height + Theme.iconSize * 0.75) / 2;
                ctx.font = "900 " + Theme.iconSize + "px '" + Theme.iconFamily + "'";
                ctx.textAlign = "center";
                ctx.textBaseline = "alphabetic";
                ctx.lineJoin = "round";
                ctx.lineWidth = 2.4;
                ctx.globalCompositeOperation = "destination-out";
                ctx.strokeText(batteryCanvas.glyph, x, y);
                ctx.globalCompositeOperation = "source-over";
                ctx.fillStyle = Theme.textPrimary;
                ctx.fillText(batteryCanvas.glyph, x, y);
            }

            PercentText {
                color: Theme.textPrimary
            }

            // The same number in a color that reads over the fill, clipped to it.
            Item {
                width: batteryCanvas.filled
                height: parent.height
                clip: true

                PercentText {
                    color: root.filledTextColor
                }
            }
        }
    }

    // The state next to the battery, when the percentage takes the inside.
    IconText {
        visible: root.glyphOutside
        text: root.powerGlyph
        color: root.accentTone
    }

    BarText {
        visible: root.showRightNumber
        text: root.percent + "%"
        font.family: Theme.monoFamily
        font.pixelSize: Theme.fontSizeSmall
        color: root.low ? "#ff3b30" : Theme.textPrimary

        Behavior on color {
            ColorAnimation {
                duration: Theme.durationBase
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.easingCurve
            }
        }
    }

    BarPopup {
        id: batteryPopup

        anchorItem: root
        alignRight: true

        warm: root.containsMouse

        // Re-read power profiles and poll battery faster while the panel is up.
        readonly property bool wantsDetail: batteryPopup.prepared || batteryPopup.shown

        onWantsDetailChanged: {
            PowerProfiles.detailed = batteryPopup.wantsDetail;
            Battery.watching = batteryPopup.wantsDetail;
        }

        Loader {
            asynchronous: true
            active: batteryPopup.live

            sourceComponent: BatteryPanel {
                present: Battery.present
                level: Battery.level
                percent: Battery.percent
                stateLabel: Battery.stateLabel
                timeLabel: Battery.timeLabel
                low: Battery.low
                charging: Battery.charging
                saverMode: root.saverMode
                health: Battery.health
                limitSupported: Battery.limitSupported
                limitEnabled: Battery.limitEnabled
                limitPercent: Battery.limitPercent
            }
        }
    }

    BarTooltip {
        anchorItem: root
        shown: root.containsMouse && !batteryPopup.shown
        text: {
            if (!root.present)
                return "No battery";
            const remaining = Battery.timeLabel !== "" ? ", " + Battery.timeLabel : "";
            const limitNote = Battery.limitSupported && Battery.limitEnabled && !Battery.chargeLimited
                ? " (limit " + Battery.limitPercent + "%)"
                : "";
            return root.percent + "%, " + Battery.stateLabel.toLowerCase() + remaining + limitNote;
        }
    }
}
