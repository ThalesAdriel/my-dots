pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/services"

// quickgreet's screen with its settings. The numbers in here are the ones of quickgreet/config/Config.qml and of its ui folder.
ScreenPreview {
    id: root

    readonly property var palette: GreetConfig.palette
    readonly property color cardColor: root.alpha(root.palette.active, Math.max(0.2, Math.min(1, GreetConfig.cardOpacity)))
    readonly property color fieldColor: root.alpha(root.palette.bg, 0.7)
    readonly property string side: GreetConfig.cardPosition === "left" || GreetConfig.cardPosition === "right" ? GreetConfig.cardPosition : "center"

    // The edge that stays put while something there is resized.
    readonly property real sideOrigin: root.side === "left" ? 0 : root.side === "right" ? 1 : 0.5

    readonly property string iconFamily: root.pick(["Font Awesome 7 Free Solid", "Font Awesome 6 Free Solid", "Font Awesome 7 Free", "Font Awesome 6 Free", "Font Awesome 5 Free"])

    // Follows the height of the screen like the real one.
    readonly property real factor: Math.max(0.5, Math.min(2, GreetConfig.uiScale)) * root.screenHeight / 1080

    function alpha(value: color, amount: real): color {
        return Qt.rgba(value.r, value.g, value.b, amount);
    }

    function round(size: real): real {
        return Math.max(0, Math.min(GreetConfig.rounding, size / 2));
    }

    function pick(families: var): string {
        return Theme.resolveFamily(families) || families[families.length - 1];
    }

    // Where something this wide goes in the layout picked under the preview.
    function sideX(size: real): int {
        if (root.side === "left")
            return Math.round(root.screenWidth * 0.08);
        return Math.round(root.side === "right" ? root.screenWidth * 0.92 - size : (root.screenWidth - size) / 2);
    }

    backdrop: GreetConfig.background === "color" ? GreetConfig.color : "black"
    wallpaper: GreetConfig.background === "image" ? GreetConfig.wallpaperCopied : ""
    dim: GreetConfig.dim
    blur: GreetConfig.blur

    component Label: Text {
        textFormat: Text.PlainText
        color: root.palette.fg
        font.family: root.pick(["Rubik", "Inter", "Noto Sans", "Cantarell", "DejaVu Sans"])
        font.pixelSize: 15
    }

    component ClockLabel: Label {
        width: Math.max(time.implicitWidth, date.implicitWidth)
        horizontalAlignment: root.side === "left" ? Text.AlignLeft : root.side === "right" ? Text.AlignRight : Text.AlignHCenter
        font.family: root.pick(["Space Grotesk", "Rubik", "Inter", "Noto Sans", "DejaVu Sans"])
        font.weight: Font.DemiBold
    }

    component Tile: Rectangle {
        id: tile

        property string glyph: ""
        property int glyphSize: 24
        property bool filled: false

        width: 60
        height: 60
        radius: root.round(Math.min(tile.width, tile.height))
        color: tile.filled ? root.fieldColor : root.cardColor

        Label {
            anchors.centerIn: parent
            text: tile.glyph
            color: tile.filled ? root.palette.fg : root.palette.primary
            font.family: root.iconFamily
            font.weight: Font.Black
            font.pixelSize: tile.glyphSize
        }
    }

    component Field: Rectangle {
        property alias label: fieldLabel.text
        property alias labelColor: fieldLabel.color

        height: 42
        radius: root.round(height)
        color: root.fieldColor

        Label {
            id: fieldLabel

            x: 11
            width: parent.width - 22
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    // quickgreet's own layer, from wherever it is installed.
    PathPicker {
        id: layerPick

        candidates: [(Quickshell.env("XDG_CONFIG_HOME") || GreetConfig.home + "/.config") + "/quickgreet/ui/AsciiLayer.qml", "/usr/share/quickgreet/ui/AsciiLayer.qml"]
    }

    Loader {
        id: layer

        anchors.fill: parent
        active: GreetConfig.animation !== "none" && layerPick.result !== ""
        source: layerPick.result !== "" ? "file://" + layerPick.result : ""
        opacity: GreetConfig.animationOpacity

        Binding {
            target: layer.item
            property: "animation"
            value: GreetConfig.animation
        }
        Binding {
            target: layer.item
            property: "speed"
            value: Math.max(10, GreetConfig.animationSpeed)
        }
        Binding {
            target: layer.item
            property: "palette"
            value: GreetConfig.ramp
        }
        Binding {
            target: layer.item
            property: "fontFamily"
            value: frame.font.family
        }
    }

    SystemClock {
        id: clock

        precision: GreetConfig.clockShowSeconds ? SystemClock.Seconds : SystemClock.Minutes
    }

    PreviewPart {
        id: corner

        stage: root
        name: "corner"
        factor: root.factor
        x: root.spot(GreetConfig.cornerX, corner.width * root.factor, root.screenWidth, root.screenWidth - 20 - corner.width * root.factor)
        y: root.spot(GreetConfig.cornerY, corner.height * root.factor, root.screenHeight, 20)
        width: tiles.width
        height: tiles.height
        transformOrigin: Item.TopLeft
        scale: root.factor

        onMoved: (middleX, middleY) => {
            GreetConfig.cornerX = root.fraction(middleX, root.screenWidth);
            GreetConfig.cornerY = root.fraction(middleY, root.screenHeight);
        }

        Row {
            id: tiles

            spacing: 10

            Tile {
                visible: GreetConfig.showSessionMenu
                glyph: "\uf013"
                glyphSize: 26
            }

            Tile {
                glyph: "\uf0f4"
            }

            Repeater {
                model: GreetConfig.showPowerButtons ? ["\uf186", "\uf2f9", "\uf011"] : []

                Tile {
                    required property string modelData

                    glyph: modelData
                }
            }
        }
    }

    PreviewPart {
        id: battery

        stage: root
        name: "corner"
        factor: root.factor
        visible: GreetConfig.showBattery && Battery.present
        x: root.spot(GreetConfig.batteryX, battery.width * root.factor, root.screenWidth, root.screenWidth - 20 - battery.width * root.factor)
        y: root.spot(GreetConfig.batteryY, battery.height * root.factor, root.screenHeight, root.screenHeight - 20 - battery.height * root.factor)
        width: charge.width + 24
        height: 38
        transformOrigin: Item.TopLeft
        scale: root.factor

        onMoved: (middleX, middleY) => {
            GreetConfig.batteryX = root.fraction(middleX, root.screenWidth);
            GreetConfig.batteryY = root.fraction(middleY, root.screenHeight);
        }

        Rectangle {
            anchors.fill: parent
            radius: root.round(height)
            color: root.cardColor
        }

        Row {
            id: charge

            anchors.centerIn: parent
            spacing: 8

            Label {
                text: Battery.charging ? Glyphs.bolt : Glyphs.batteryLevels[Math.min(Math.floor((Battery.percent + 12) / 25), 4)]
                color: Battery.charging ? root.palette.accent : root.palette.primary
                font.family: root.iconFamily
                font.weight: Font.Black
            }

            Label {
                text: Battery.percent + (Battery.charging ? "% Charging" : "%")
            }
        }
    }

    PreviewPart {
        id: clockPart

        readonly property real cardTop: (root.screenHeight - card.height * root.factor) / 2
        readonly property real highest: root.side === "right" ? 20 + (corner.height + 16) * root.factor : 20 * root.factor

        stage: root
        name: "clock"
        size: GreetConfig.clockSize
        origin: Qt.point(GreetConfig.clockX < 0 ? root.sideOrigin : 0.5, GreetConfig.clockY < 0 ? 0 : 0.5)
        factor: root.factor
        visible: GreetConfig.showClock
        x: root.spot(GreetConfig.clockX, clockPart.width * root.factor, root.screenWidth, root.sideX(clockPart.width * root.factor))
        y: root.spot(GreetConfig.clockY, clockPart.height * root.factor, root.screenHeight, Math.max(clockPart.highest, clockPart.highest + (clockPart.cardTop - clockPart.highest - clockPart.height * root.factor) / 2))
        width: lines.width
        height: lines.height
        transformOrigin: Item.TopLeft
        scale: root.factor

        onMoved: (middleX, middleY) => {
            GreetConfig.clockX = root.fraction(middleX, root.screenWidth);
            GreetConfig.clockY = root.fraction(middleY, root.screenHeight);
        }
        onResized: newSize => GreetConfig.clockSize = Math.round(Math.max(36, Math.min(96, newSize)))

        Column {
            id: lines

            spacing: 4

            ClockLabel {
                id: time

                text: Qt.formatDateTime(clock.date, (GreetConfig.clockUse12Hour ? "hh:mm" : "HH:mm") + (GreetConfig.clockShowSeconds ? ":ss" : "") + (GreetConfig.clockUse12Hour ? " AP" : ""))
                font.pixelSize: Math.max(36, Math.min(96, GreetConfig.clockSize))
            }

            ClockLabel {
                id: date

                text: Qt.formatDateTime(clock.date, "dddd, MMMM dd")
                font.pixelSize: 17
            }
        }
    }

    PreviewPart {
        id: card

        stage: root
        name: "card"
        size: GreetConfig.uiScale
        origin: Qt.point(GreetConfig.cardX < 0 ? root.sideOrigin : 0.5, 0.5)
        factor: root.factor
        x: root.spot(GreetConfig.cardX, card.width * root.factor, root.screenWidth, root.sideX(card.width * root.factor))
        y: root.spot(GreetConfig.cardY, card.height * root.factor, root.screenHeight, Math.floor((root.screenHeight - card.height * root.factor) / 2))
        width: 462
        height: GreetConfig.showAvatar ? 305 : 186
        transformOrigin: Item.TopLeft
        scale: root.factor

        onMoved: (middleX, middleY) => {
            GreetConfig.cardX = root.fraction(middleX, root.screenWidth);
            GreetConfig.cardY = root.fraction(middleY, root.screenHeight);
        }
        onResized: newSize => GreetConfig.uiScale = Math.round(Math.max(0.5, Math.min(1.5, newSize)) * 20) / 20

        Rectangle {
            anchors.fill: parent
            radius: root.round(height)
            color: root.cardColor
        }

        Repeater {
            model: GreetConfig.border === "brackets" ? [-11, card.width + 8] : []

            Rectangle {
                required property int modelData

                x: modelData
                anchors.verticalCenter: parent.verticalCenter
                width: 3
                height: Math.round(card.height * 0.8)
                color: root.palette.primary
            }
        }

        // The same characters round the card, up to a cell wider and taller than it.
        Text {
            id: frame

            readonly property string glyphs: ({
                    corners: "┌┐└┘  ",
                    dashed: "┌┐└┘╌╎",
                    rounded: "╭╮╰╯─│",
                    double: "╔╗╚╝═║",
                    ascii: "++++-|"
                })[GreetConfig.border] || ""
            readonly property int rowHeight: Math.ceil(metrics.height)

            anchors.centerIn: parent
            visible: frame.glyphs !== ""
            color: root.palette.primary
            font.family: root.pick(["JetBrainsMono Nerd Font Mono", "JetBrains Mono", "DejaVu Sans Mono", "Noto Sans Mono", "monospace"])
            font.pixelSize: 16
            textFormat: Text.PlainText
            lineHeightMode: Text.FixedHeight
            lineHeight: frame.rowHeight

            text: {
                const s = frame.glyphs;
                if (s === "")
                    return "";
                const inner = Math.max(0, Math.ceil(card.width / Math.max(1, em.advanceWidth)) - 1);
                const rows = Math.max(0, Math.ceil(card.height / frame.rowHeight) - 1);
                return s[0] + s[4].repeat(inner) + s[1] + "\n" + (s[5] + " ".repeat(inner) + s[5] + "\n").repeat(rows) + s[2] + s[4].repeat(inner) + s[3];
            }

            FontMetrics {
                id: metrics

                font: frame.font
            }

            TextMetrics {
                id: em

                font: frame.font
                text: "M"
            }
        }

        PreviewPart {
            stage: root
            name: "avatar"
            carrier: card
            factor: root.factor
            visible: GreetConfig.showAvatar
            anchors.horizontalCenter: parent.horizontalCenter
            y: 18
            width: 112
            height: 112

            Rectangle {
                anchors.fill: parent
                radius: root.round(width)
                color: root.fieldColor
                clip: true

                Label {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: -9
                    visible: !face.ready
                    text: "\uf007"
                    color: root.palette.primary
                    font.family: root.iconFamily
                    font.weight: Font.Black
                    font.pixelSize: 87
                }
            }

            PreviewPicture {
                id: face

                anchors.fill: parent
                source: GreetConfig.avatarCopied || (accountIcon.result !== "" ? "file://" + accountIcon.result : "")
                radius: root.round(width)
            }

            PathPicker {
                id: accountIcon

                candidates: ["/var/lib/AccountsService/icons/" + userField.label]
            }
        }

        Field {
            id: userField

            anchors.horizontalCenter: parent.horizontalCenter
            y: GreetConfig.showAvatar ? 147 : 28
            width: 300
            label: Quickshell.env("USER") || ""
        }

        Field {
            anchors.left: userField.left
            anchors.top: userField.bottom
            anchors.topMargin: 17
            width: 222
            label: "Password"
            labelColor: root.palette.muted
        }

        Tile {
            anchors.right: userField.right
            anchors.top: userField.bottom
            anchors.topMargin: 17
            width: 70
            height: 42
            glyph: "\uf054"
            glyphSize: 16
            filled: true
        }
    }
}
