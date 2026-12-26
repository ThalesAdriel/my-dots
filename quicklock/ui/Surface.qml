import QtQuick
import qs.config
import qs.services

Item {
    id: root

    focus: true

    Keys.onPressed: event => Auth.handleKey(event)

    Component.onCompleted: root.forceActiveFocus()

    Backdrop {
        anchors.fill: parent
    }

    // pointChanged also fires for a pointer that has not moved.
    HoverHandler {
        id: pointer

        property point lastCounted: Qt.point(NaN, NaN)

        onPointChanged: {
            const p = pointer.point.position;
            if (isNaN(pointer.lastCounted.x) || Math.abs(p.x - pointer.lastCounted.x) + Math.abs(p.y - pointer.lastCounted.y) >= 4) {
                pointer.lastCounted = p;
                pointerSettle.start();
            }
        }
    }

    // A pointer reports at up to a thousand hertz and every report was restarting a two second fade timer. start() rather than restart().
    Timer {
        id: pointerSettle

        interval: 100
        onTriggered: Auth.activity()
    }

    Item {
        anchors.fill: parent

        opacity: Auth.unlocking ? 0 : 1

        Behavior on opacity {
            NumberAnimation {
                duration: Config.animNormal
                easing.type: Easing.OutQuad
            }
        }

        StatusLine {
            id: battery

            x: Config.place(Config.batteryX, battery.width, parent.width, Config.statusMarginX)
            y: Config.place(Config.batteryY, battery.height, parent.height, Config.statusMarginY)
        }

        CaffeineToggle {
            id: caffeine

            x: Config.place(Config.caffeineX, caffeine.width, parent.width, parent.width - caffeine.width - Config.statusMarginX + caffeine.pad)
            y: Config.place(Config.caffeineY, caffeine.height, parent.height, Config.statusMarginY - caffeine.pad)
        }

        // Placed by the middle of the time, which the date hangs from.
        Item {
            id: clock

            anchors.centerIn: parent
            anchors.horizontalCenterOffset: Config.inside(Config.clockX, clock.width, parent.width)
            anchors.verticalCenterOffset: Config.inside((clock.height - time.height) / 2 - Config.clockOffset, clock.height, parent.height)
            width: Math.max(time.width, date.width)
            height: date.y + date.height

            TextLabel {
                id: time

                anchors.horizontalCenter: parent.horizontalCenter

                text: Clock.time
                font.family: Config.fontFamilyClock
                font.weight: Font.DemiBold
                font.pixelSize: Config.clockSize
            }

            TextLabel {
                id: date

                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round((time.height - date.height) / 2) + Config.dateGap

                text: Clock.date
                font.family: Config.fontFamilyClock
                font.weight: Font.DemiBold
                font.pixelSize: Config.dateSize
            }
        }

        Avatar {
            id: avatar

            anchors.centerIn: parent
            anchors.horizontalCenterOffset: Config.inside(Config.avatarX, avatar.width, parent.width)
            anchors.verticalCenterOffset: Config.inside(-Config.avatarOffset, avatar.height, parent.height)
        }

        InputField {
            id: field

            anchors.centerIn: parent
            anchors.horizontalCenterOffset: Config.inside(Config.fieldX, field.width, parent.width)
            anchors.verticalCenterOffset: Config.inside(-Config.fieldOffset, field.height, parent.height)
        }

        UserTag {
            id: user

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset: Config.inside(Config.userX, user.width, parent.width)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Math.max(0, Math.min(Config.userOffset, parent.height - user.height))
        }
    }
}
