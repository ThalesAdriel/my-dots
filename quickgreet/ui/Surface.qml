import QtQuick
import Quickshell
import qs.config
import qs.services

// Everything over the background on the output that gets the card, laid out as the mockup has it.
Item {
    id: root

    property bool menuOpen: false
    readonly property alias battery: battery

    // The mockup was drawn at 1080 lines.
    readonly property real factor: Config.uiScale * root.height / 1080

    // Where something this wide goes in the layout picked in Settings.
    function side(width) {
        if (Config.cardPosition === "left")
            return Math.round(root.width * 0.08);
        return Math.round(Config.cardPosition === "right" ? root.width * 0.92 - width : (root.width - width) / 2);
    }

    // A preview has nothing to turn off: each of these closes it instead.
    function power(action) {
        if (Config.preview)
            Qt.quit();
        else
            Quickshell.execDetached(["systemctl", action]);
    }

    // After the window has mapped, or the focus lands on a surface that does not have the keyboard yet.
    Component.onCompleted: Qt.callLater(card.focusStart)

    MouseArea {
        anchors.fill: parent
        onClicked: root.menuOpen = false
    }

    Item {
        anchors.fill: parent

        opacity: Auth.launching ? 0 : 1

        Behavior on opacity {
            NumberAnimation {
                duration: Config.animNormal
                easing.type: Easing.OutQuad
            }
        }

        Text {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.margins: 24

            visible: Config.preview
            text: "Preview: nothing is launched, Esc on an empty field or any power button closes it"
            color: Config.muted
            font.family: Config.fontFamily
            font.pixelSize: Config.textSize - 2
        }

        Item {
            id: cornerHolder

            readonly property real shownWidth: width * root.factor
            readonly property real shownHeight: height * root.factor

            x: Config.place(Config.cornerX, cornerHolder.shownWidth, parent.width, parent.width - 20 - cornerHolder.shownWidth)
            y: Config.place(Config.cornerY, cornerHolder.shownHeight, parent.height, 20)

            // The menu goes over whatever it opens on.
            z: root.menuOpen ? 1 : 0
            width: corner.width
            height: corner.height

            transformOrigin: Item.TopLeft
            scale: root.factor

            Row {
                id: corner

                spacing: 10

                Tile {
                    visible: Config.showSessionMenu
                    width: Config.cornerSize
                    height: Config.cornerSize
                    glyph: ""
                    label: "Sessions"
                    glyphSize: 26
                    lit: root.menuOpen
                    onClicked: root.menuOpen = !root.menuOpen
                }

                Tile {
                    width: Config.cornerSize
                    height: Config.cornerSize
                    glyph: ""
                    label: "Keep awake"
                    glyphSize: 24
                    lit: Caffeine.active
                    warning: Caffeine.broken
                    onClicked: Caffeine.toggle()
                }

                Repeater {
                    model: Config.showPowerButtons ? [
                        {
                            glyph: "",
                            label: "Suspend",
                            action: "suspend"
                        },
                        {
                            glyph: "",
                            label: "Restart",
                            action: "reboot"
                        },
                        {
                            glyph: "",
                            label: "Power off",
                            action: "poweroff"
                        }
                    ] : []

                    Tile {
                        required property var modelData

                        width: Config.cornerSize
                        height: Config.cornerSize
                        glyph: modelData.glyph
                        label: modelData.label
                        glyphSize: 24
                        onClicked: root.power(modelData.action)
                    }
                }
            }

            SessionMenu {
                id: menu

                readonly property real roomBelow: (root.height - cornerHolder.y) / root.factor - corner.height - 2
                readonly property real roomRight: (root.width - cornerHolder.x - 20) / root.factor

                // Lined up under the gear, the first of the row, or over it with no room there.
                x: Math.min(0, menu.roomRight - menu.width)
                y: menu.height > menu.roomBelow && cornerHolder.y > root.height / 2 ? -menu.height - 2 : corner.height + 2

                open: Config.showSessionMenu && root.menuOpen
                onPicked: root.menuOpen = false
            }
        }

        // Clock & date aligned with the login card, clear of both the card and top-right corner buttons, unless they were dragged away.
        Item {
            id: clockHolder

            visible: Config.showClock
            readonly property real cardTop: (parent.height - cardHolder.height * root.factor) / 2
            readonly property real minY: Config.cardPosition === "right"
                ? 20 + cornerHolder.height * root.factor + 16 * root.factor
                : Math.max(20 * root.factor, Config.preview ? 56 : 0)

            x: Config.place(Config.clockX, width * root.factor, parent.width, root.side(width * root.factor))
            y: Config.place(Config.clockY, height * root.factor, parent.height, Math.max(minY, minY + (cardTop - minY - height * root.factor) / 2))
            width: clockColumn.implicitWidth
            height: clockColumn.implicitHeight

            transformOrigin: Item.TopLeft
            scale: root.factor

            Column {
                id: clockColumn

                readonly property int textAlign: Config.cardPosition === "left"
                    ? Text.AlignLeft
                    : (Config.cardPosition === "right" ? Text.AlignRight : Text.AlignHCenter)
                readonly property real contentWidth: Math.max(clockTime.implicitWidth, clockDate.implicitWidth)

                spacing: 4

                Text {
                    id: clockTime

                    width: clockColumn.contentWidth
                    horizontalAlignment: clockColumn.textAlign
                    text: Clock.time
                    color: Config.text
                    font.family: Config.fontFamilyClock
                    font.pixelSize: Config.clockSize
                    font.weight: Font.DemiBold
                }

                Text {
                    id: clockDate

                    width: clockColumn.contentWidth
                    horizontalAlignment: clockColumn.textAlign
                    text: Clock.date
                    color: Config.text
                    font.family: Config.fontFamilyClock
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                }
            }
        }

        // Battery indicator in the bottom-right status corner, clear of power buttons and session menu.
        BatteryLabel {
            id: battery

            visible: Config.showBattery && battery.present
            x: Config.place(Config.batteryX, width * root.factor, parent.width, parent.width - 20 - width * root.factor)
            y: Config.place(Config.batteryY, height * root.factor, parent.height, parent.height - 20 - height * root.factor)

            transformOrigin: Item.TopLeft
            scale: root.factor
        }

        // The card has its own scale for the entrance, so the screen's goes on this.
        Item {
            id: cardHolder

            x: Config.place(Config.cardX, width * root.factor, parent.width, root.side(width * root.factor))
            y: Config.place(Config.cardY, height * root.factor, parent.height, Math.floor((parent.height - height * root.factor) / 2))
            width: card.width
            height: card.height

            transformOrigin: Item.TopLeft
            scale: root.factor

            LoginCard {
                id: card

                anchors.centerIn: parent

                opacity: 0
                scale: 0.96

                Component.onCompleted: {
                    card.opacity = 1;
                    card.scale = 1;
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: 260
                        easing.type: Easing.OutQuad
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: 320
                        easing.type: Easing.OutBack
                    }
                }
            }
        }
    }
}
