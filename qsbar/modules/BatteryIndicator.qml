import QtQuick
import "root:/config"
import "root:/components"
import "root:/services"

// Font Awesome 7 Free-matched geometric battery indicator backed by the Battery service.
BarButton {
    id: root

    readonly property bool present: Battery.present
    readonly property real level: Battery.level
    readonly property int percent: Battery.percent
    readonly property bool charging: Battery.charging
    readonly property bool low: Battery.low

    // The bolt or the plug, inside the battery unless the percentage is already there.
    readonly property string powerGlyph: root.charging ? Glyphs.bolt : Battery.pluggedIn ? Glyphs.plug : ""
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

    // Match Font Awesome 7 Free Solid optical weight at Theme.iconSize.
    readonly property int bodyHeight: Math.max(12, Math.min(Theme.iconSize + 1, Theme.barHeight - 7))
    readonly property int bodyWidth: {
        if (!root.showInsideNumber)
            return Math.round(root.bodyHeight * 1.48);
        return root.percent >= 100 ? Math.round(root.bodyHeight * 1.80) : Math.round(root.bodyHeight * 1.55);
    }
    readonly property real bodyRadius: Math.max(2.5, Math.min(3, root.bodyHeight * 0.22))
    readonly property real outlineWidth: 1.4
    readonly property int percentFontSize: Math.max(9, Math.round(root.bodyHeight * 0.78))

    readonly property color accentTone: {
        if (!root.present)
            return Theme.textMuted;
        if (root.charging)
            return "#2ec27e";
        if (root.low)
            return "#ff3b30";
        if (root.saverMode)
            return "#f5c211";
        return Theme.textPrimary;
    }

    readonly property color filledTextColor: root.low && !root.charging ? "#ffffff" : "#111111"

    highlighted: batteryPopup.shown
    leftPadding: root.showLeftNumber ? 6 : Theme.iconPadding
    rightPadding: root.showRightNumber ? 6 : Theme.iconPadding
    contentSpacing: (root.showLeftNumber || root.showRightNumber) ? 5 : 0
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

    Item {
        id: batteryVisual

        implicitWidth: iconRow.implicitWidth
        implicitHeight: Theme.barHeight

        Row {
            id: iconRow

            anchors.centerIn: parent
            spacing: root.glyphOutside || root.saverMode ? 2 : 1

            // Crisp Font Awesome-proportioned battery body with 1.5px outline and proportional fill.
            Rectangle {
                id: batteryBody

                anchors.verticalCenter: parent.verticalCenter
                width: root.bodyWidth
                height: root.bodyHeight
                radius: root.bodyRadius
                color: Qt.rgba(1, 1, 1, 0.08)
                border.width: root.outlineWidth
                border.color: root.accentTone

                Behavior on border.color {
                    ColorAnimation {
                        duration: Theme.durationBase
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Theme.easingCurve
                    }
                }

                // Unfilled-area percentage text (light on dark interior).
                Text {
                    anchors.fill: parent
                    visible: root.showInsideNumber
                    text: String(root.percent)
                    color: Theme.textPrimary
                    font.family: Theme.sansFamily
                    font.pixelSize: root.percentFontSize
                    font.weight: Font.Bold
                    font.letterSpacing: root.percent >= 100 ? -0.6 : -0.3
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    renderType: Text.NativeRendering
                }

                // Missing-battery mark.
                IconText {
                    anchors.centerIn: parent
                    visible: !root.present
                    fillBarHeight: false
                    text: Glyphs.xmark
                    color: Theme.textMuted
                    font.pixelSize: Math.max(7, Math.round(root.bodyHeight * 0.6))
                }

                // Proportional inner fill clipped to level while keeping crisp rounded corners.
                Item {
                    id: fillArea

                    visible: root.present
                    anchors.fill: parent
                    anchors.margins: root.outlineWidth

                    Item {
                        id: fillClip

                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        width: fillArea.width * Math.min(Math.max(root.level, 0), 1)
                        clip: true

                        Behavior on width {
                            NumberAnimation {
                                duration: Theme.durationBase
                                easing.type: Easing.Bezier
                                easing.bezierCurve: Theme.easingCurve
                            }
                        }

                        Rectangle {
                            visible: !root.glyphInside
                            width: fillArea.width
                            height: fillArea.height
                            radius: Math.max(1, root.bodyRadius - root.outlineWidth)
                            color: root.accentTone

                            Behavior on color {
                                ColorAnimation {
                                    duration: Theme.durationBase
                                    easing.type: Easing.Bezier
                                    easing.bezierCurve: Theme.easingCurve
                                }
                            }
                        }

                        // Inverted high-contrast percentage text over the filled region.
                        Text {
                            x: -root.outlineWidth
                            y: -root.outlineWidth
                            width: batteryBody.width
                            height: batteryBody.height
                            visible: root.showInsideNumber
                            text: String(root.percent)
                            color: root.filledTextColor
                            font.family: Theme.sansFamily
                            font.pixelSize: root.percentFontSize
                            font.weight: Font.Bold
                            font.letterSpacing: root.percent >= 100 ? -0.6 : -0.3
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            renderType: Text.NativeRendering

                            Behavior on color {
                                ColorAnimation {
                                    duration: Theme.durationBase
                                    easing.type: Easing.Bezier
                                    easing.bezierCurve: Theme.easingCurve
                                }
                            }
                        }
                    }

                    // The fill again with the bolt or the plug on top, and a gap cut around it so it reads over any level.
                    Canvas {
                        id: glyphCanvas

                        property color tone: root.accentTone
                        readonly property color glyphColor: Theme.textPrimary
                        readonly property string glyph: root.powerGlyph
                        readonly property real filled: fillClip.width
                        readonly property int glyphSize: Math.round(root.bodyHeight * 0.66)

                        anchors.fill: parent
                        visible: root.glyphInside

                        onToneChanged: requestPaint()
                        onGlyphColorChanged: requestPaint()
                        onGlyphChanged: requestPaint()
                        onFilledChanged: requestPaint()
                        onGlyphSizeChanged: requestPaint()

                        Behavior on tone {
                            ColorAnimation {
                                duration: Theme.durationBase
                                easing.type: Easing.Bezier
                                easing.bezierCurve: Theme.easingCurve
                            }
                        }

                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();

                            const radius = Math.max(1, root.bodyRadius - root.outlineWidth);
                            ctx.save();
                            ctx.beginPath();
                            ctx.rect(0, 0, glyphCanvas.filled, height);
                            ctx.clip();
                            ctx.beginPath();
                            ctx.roundedRect(0, 0, width, height, radius, radius);
                            ctx.fillStyle = glyphCanvas.tone;
                            ctx.fill();
                            ctx.restore();

                            if (glyphCanvas.glyph === "")
                                return;
                            ctx.font = "900 " + glyphCanvas.glyphSize + "px '" + Theme.iconFamily + "'";
                            ctx.textAlign = "center";
                            ctx.textBaseline = "middle";
                            ctx.lineJoin = "round";
                            ctx.lineWidth = 2.4;
                            ctx.globalCompositeOperation = "destination-out";
                            ctx.strokeText(glyphCanvas.glyph, width / 2, height / 2);
                            ctx.globalCompositeOperation = "source-over";
                            ctx.fillStyle = glyphCanvas.glyphColor;
                            ctx.fillText(glyphCanvas.glyph, width / 2, height / 2);
                        }
                    }
                }
            }

            // Crisp Font Awesome-style terminal nub.
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.glyphOutside && !root.saverMode
                width: 2
                height: Math.max(4, Math.round(root.bodyHeight * 0.44))
                radius: 1
                color: root.accentTone

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.durationBase
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Theme.easingCurve
                    }
                }
            }

            // The bolt or the plug next to the battery, when the percentage takes the inside.
            IconText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.glyphOutside
                fillBarHeight: false
                text: root.powerGlyph
                color: root.accentTone
                font.pixelSize: Math.max(9, Math.round(root.bodyHeight * 0.84))
            }

            // Font Awesome '+' when power saver or charge limit is active.
            IconText {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.saverMode && !root.glyphOutside
                fillBarHeight: false
                text: Glyphs.plus
                color: "#f5c211"
                font.pixelSize: Math.max(8, Math.round(root.bodyHeight * 0.72))
            }
        }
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
