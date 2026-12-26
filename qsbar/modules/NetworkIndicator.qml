import QtQuick
import "root:/config"
import "root:/components"
import "root:/services"

BarButton {
    id: root

    // A computer without Wi-Fi has no page for it.
    readonly property bool onWifi: Network.wifiDevice !== null && !Network.wired

    highlighted: networkPopup.shown

    onPrimaryClicked: networkPopup.toggle()
    onSecondaryClicked: contextMenu.openUnder(root, [
        {
            label: root.onWifi ? "Wi-Fi settings" : "Network settings",
            icon: Glyphs.gear,
            action: () => UiState.settingsPageAsked(root.onWifi ? "wifi" : "network")
        }
    ])

    ContextMenu {
        id: contextMenu
    }

    IconStack {
        glyph: icon.text

        IconText {
            id: icon

            anchors.centerIn: parent

            // A cable beats a radio.
            text: Network.wired ? Glyphs.networkWired : Glyphs.wifi
            color: {
                if (!Network.available)
                    return Theme.textMuted;
                if (Network.connected)
                    return Theme.textPrimary;
                return Theme.textMuted;
            }

            Behavior on color {
                ColorAnimation {
                    duration: Theme.durationBase
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.easingCurve
                }
            }
        }
    }

    // Signal strength as the same hairline the volume module draws rather than a graded wifi glyph.
    overlayContent: Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 4

        width: parent.width - 10
        height: 2
        radius: Theme.pill(2)
        color: Theme.fillTrack

        opacity: Network.wifiConnected && !Network.wired ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durationBase
                easing.type: Easing.Bezier
                easing.bezierCurve: Theme.easingCurve
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top

            height: parent.height
            radius: parent.radius
            width: parent.width * Math.min(Math.max(Network.signalStrength / 100, 0), 1)
            color: Network.signalStrength < 35 ? Theme.urgent : Theme.accent

            Behavior on width {
                NumberAnimation {
                    duration: Theme.durationBase
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.easingCurve
                }
            }
        }
    }

    BarPopup {
        id: networkPopup

        anchorItem: root
        alignRight: true

        warm: root.containsMouse

        // The access point list and the saved profiles are only read while this is open.
        readonly property bool wantsDetail: networkPopup.prepared || networkPopup.shown

        onWantsDetailChanged: Network.networkPopupDetailed = networkPopup.wantsDetail

        onShownChanged: {
            if (!networkPopup.shown && panelLoader.item)
                panelLoader.item.reset();
        }

        // A rescan is the radio, not a read.
        onSettledChanged: {
            if (networkPopup.settled)
                Network.rescan();
        }

        Loader {
            id: panelLoader

            asynchronous: true
            active: networkPopup.live

            sourceComponent: NetworkPanel {}
        }
    }

    BarTooltip {
        anchorItem: root
        shown: root.containsMouse && !networkPopup.shown && !contextMenu.shown
        text: Network.summary
    }
}
