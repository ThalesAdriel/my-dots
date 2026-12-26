pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/services"

// quicklock's screen with its settings, where everything on it can be dragged. The numbers in here are the ones of
// quicklock/config/Config.qml and quicklock/ui/Surface.qml.
ScreenPreview {
    id: root

    readonly property color textColor: "#d7e4ef"
    readonly property color entryBackground: "#11111d25"
    readonly property color entryBorder: "#55919091"

    // Qt reads anything between single quotes as literal text.
    readonly property bool secondsVisible: (LockConfig.timeFormat + LockConfig.dateFormat).replace(/'[^']*'/g, "").indexOf("s") !== -1

    function round(value: int, size: real): real {
        return value < 0 ? size / 2 : Math.min(value, size / 2);
    }

    function inside(offset: real, size: real, room: real): int {
        const most = Math.max(0, (room - size) / 2);
        return Math.round(Math.max(-most, Math.min(most, offset)));
    }

    backdrop: "#181818"
    wallpaper: wallpaperPick.result !== "" ? "file://" + wallpaperPick.result : ""
    dim: LockConfig.dim
    blur: LockConfig.blur
    contrast: LockConfig.contrast
    vibrancy: LockConfig.vibrancy

    component Label: Text {
        textFormat: Text.PlainText
        color: root.textColor
        font.family: "Rubik"
        font.pixelSize: 14
    }

    component ClockLabel: Label {
        anchors.horizontalCenter: parent.horizontalCenter
        font.family: "Space Grotesk"
        font.weight: Font.DemiBold
    }

    PathPicker {
        id: wallpaperPick

        candidates: [LockConfig.expand(LockConfig.wallpaper), LockConfig.dir + "/wallpaper", LockConfig.home + "/Pictures/wallpapers/w.jpg"].filter(path => path !== "")
    }

    PathPicker {
        id: avatarPick

        candidates: [LockConfig.expand(LockConfig.avatar), LockConfig.dir + "/avatar", LockConfig.dir + "/avatar.png", LockConfig.dir + "/avatar.jpg", LockConfig.home + "/.face", LockConfig.home + "/.face.icon", "/var/lib/AccountsService/icons/" + userName.text].filter(path => path !== "")
    }

    SystemClock {
        id: clock

        precision: root.secondsVisible ? SystemClock.Seconds : SystemClock.Minutes
    }

    PreviewPart {
        id: battery

        stage: root
        name: "behaviour"
        visible: Battery.present
        x: root.spot(LockConfig.batteryX, battery.width, root.screenWidth, 30)
        y: root.spot(LockConfig.batteryY, battery.height, root.screenHeight, 30)
        width: charge.width
        height: charge.height

        onMoved: (middleX, middleY) => {
            LockConfig.batteryX = root.fraction(middleX, root.screenWidth);
            LockConfig.batteryY = root.fraction(middleY, root.screenHeight);
        }

        Label {
            id: charge

            text: Battery.charging ? "(+) " + Battery.percent + "%" : Battery.percent + "% remaining"
        }
    }

    PreviewPart {
        id: caffeine

        stage: root
        name: "behaviour"
        x: root.spot(LockConfig.caffeineX, caffeine.width, root.screenWidth, root.screenWidth - 57)
        y: root.spot(LockConfig.caffeineY, caffeine.height, root.screenHeight, 21)
        width: 36
        height: 36

        onMoved: (middleX, middleY) => {
            LockConfig.caffeineX = root.fraction(middleX, root.screenWidth);
            LockConfig.caffeineY = root.fraction(middleY, root.screenHeight);
        }

        Rectangle {
            anchors.fill: parent
            radius: root.round(LockConfig.rounding, height)
            color: LockConfig.caffeine ? root.entryBackground : "transparent"
        }

        Label {
            anchors.centerIn: parent
            text: LockConfig.caffeineIcon || "\uf0f4"
            opacity: LockConfig.caffeine ? 1 : 0.45
            font.family: LockConfig.iconFont
            font.weight: Font.Black
            font.pixelSize: 18
        }
    }

    PreviewPart {
        id: clockPart

        stage: root
        name: "clock"
        size: LockConfig.clockSize
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.inside(LockConfig.clockX, clockPart.width, parent.width)
        anchors.verticalCenterOffset: root.inside((clockPart.height - time.height) / 2 - LockConfig.clockOffset, clockPart.height, parent.height)
        width: Math.max(time.width, date.width)
        height: date.y + date.height

        onMoved: (middleX, middleY) => {
            LockConfig.clockX = Math.round(middleX - root.screenWidth / 2);
            LockConfig.clockOffset = Math.round(root.screenHeight / 2 - middleY + (clockPart.height - time.height) / 2);
        }
        onResized: newSize => LockConfig.clockSize = Math.round(Math.max(24, Math.min(200, newSize)))

        ClockLabel {
            id: time

            text: Qt.formatDateTime(clock.date, LockConfig.timeFormat)
            font.pixelSize: LockConfig.clockSize
        }

        ClockLabel {
            id: date

            y: Math.round((time.height - date.height) / 2) + Math.round(LockConfig.clockSize * 12 / 13)
            text: Qt.formatDateTime(clock.date, LockConfig.dateFormat)
            font.pixelSize: 17
        }
    }

    PreviewPart {
        id: avatar

        stage: root
        name: "avatar"
        size: LockConfig.avatarSize
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.inside(LockConfig.avatarX, avatar.width, parent.width)
        anchors.verticalCenterOffset: root.inside(-LockConfig.avatarOffset, avatar.height, parent.height)
        width: LockConfig.avatarSize
        height: LockConfig.avatarSize
        visible: avatarPick.result !== ""

        onMoved: (middleX, middleY) => {
            LockConfig.avatarX = Math.round(middleX - root.screenWidth / 2);
            LockConfig.avatarOffset = Math.round(root.screenHeight / 2 - middleY);
        }
        onResized: newSize => LockConfig.avatarSize = Math.round(Math.max(48, Math.min(240, newSize)))

        PreviewPicture {
            anchors.fill: parent
            source: avatarPick.result !== "" ? "file://" + avatarPick.result : ""
            radius: root.round(LockConfig.avatarRounding, width)
        }

        Rectangle {
            anchors.fill: parent
            radius: root.round(LockConfig.avatarRounding, width)
            color: "transparent"
            border.width: 2

            // Thinner than a pixel here, and without this some of its sides are not drawn.
            antialiasing: true
            border.color: root.entryBorder
        }
    }

    PreviewPart {
        id: field

        stage: root
        name: "password"
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.inside(LockConfig.fieldX, field.width, parent.width)
        anchors.verticalCenterOffset: root.inside(-LockConfig.fieldOffset, field.height, parent.height)
        width: 254
        height: 54

        onMoved: (middleX, middleY) => {
            LockConfig.fieldX = Math.round(middleX - root.screenWidth / 2);
            LockConfig.fieldOffset = Math.round(root.screenHeight / 2 - middleY);
        }

        Rectangle {
            anchors.fill: parent
            radius: root.round(LockConfig.rounding, height)
            color: root.entryBackground
            border.width: 2

            // Thinner than a pixel here, and without this some of its sides are not drawn.
            antialiasing: true
            border.color: root.entryBorder
        }

        Label {
            anchors.centerIn: parent
            visible: !field.chosen
            width: 240
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.StyledText
            text: "<i>Input Password...</i>"
            font.pixelSize: 15
        }

        // Half typed while its settings are open, or the corners of the dots would not show.
        Row {
            anchors.centerIn: parent
            visible: field.chosen
            spacing: 3

            Repeater {
                model: 8

                Rectangle {
                    width: 10
                    height: 10
                    radius: root.round(LockConfig.dotRounding, height)
                    color: root.textColor
                }
            }
        }
    }

    PreviewPart {
        id: user

        stage: root
        name: "user"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: root.inside(LockConfig.userX, user.width, parent.width)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.max(0, Math.min(LockConfig.userOffset, parent.height - user.height))
        width: userIcon.width + 14 + userName.width
        height: Math.max(userIcon.height, userName.height)

        onMoved: (middleX, middleY) => {
            LockConfig.userX = Math.round(middleX - root.screenWidth / 2);
            LockConfig.userOffset = Math.round(root.screenHeight - middleY - user.height / 2);
        }

        Label {
            id: userIcon

            anchors.verticalCenter: parent.verticalCenter
            text: "\uf2be"
            font.family: "Material Symbols Rounded"
            font.pixelSize: 20
        }

        Label {
            id: userName

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: Quickshell.env("USER") || Quickshell.env("LOGNAME") || "user"
            font.pixelSize: 20
        }
    }
}
