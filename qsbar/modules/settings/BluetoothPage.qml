pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: bluetoothPage

    // Paired & connected Bluetooth devices first.
    readonly property var btDevices: {
        const paired = Bluetooth.devices.filter(d => d.paired);
        const rest = Bluetooth.devices.filter(d => !d.paired);
        const rank = d => d.connected ? 0 : 1;
        return paired.slice().sort((a, b) => rank(a) - rank(b)).concat(rest);
    }

    Component.onCompleted: {
        Bluetooth.pageOpen = true;
        Bluetooth.refresh();
    }

    Component.onDestruction: {
        Bluetooth.stopScan();
        Bluetooth.pageOpen = false;
    }

    spacing: 18

    Group {
        title: "Bluetooth"

        PanelMessage {
            width: parent.width
            visible: !Bluetooth.available && !SettingsContext.searching
            warning: true
            text: "bluetoothctl was not found. Bluetooth controls require BlueZ."
        }

        ToggleRow {
            label: "Bluetooth adapter"
            applies: Bluetooth.available
            checked: Bluetooth.powered
            onToggled: Bluetooth.setPowered(!Bluetooth.powered)
        }

        ButtonRow {
            label: Bluetooth.scanning ? "Stop scanning for Bluetooth devices" : "Scan for Bluetooth devices"
            applies: Bluetooth.available && Bluetooth.powered
            enabledAction: !Bluetooth.busy
            onTriggered: {
                if (Bluetooth.scanning)
                    Bluetooth.stopScan();
                else
                    Bluetooth.scan();
            }
        }

        PanelMessage {
            width: parent.width
            visible: Bluetooth.available && Bluetooth.powered && bluetoothPage.btDevices.length === 0 && !SettingsContext.searching
            text: "No paired or nearby Bluetooth devices found."
        }

        Repeater {
            model: Bluetooth.available && Bluetooth.powered ? bluetoothPage.btDevices : []

            delegate: Item {
                id: btRow

                required property var modelData

                readonly property bool hit: SettingsContext.shows(btRow, "bluetooth device " + btRow.modelData.name + " " + btRow.modelData.address)

                width: parent.width
                height: btRow.hit ? 40 : 0
                visible: btRow.hit

                Row {
                    anchors.left: parent.left
                    anchors.right: btBtns.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    IconText {
                        anchors.verticalCenter: parent.verticalCenter
                        fillBarHeight: false
                        text: Glyphs.bluetooth
                        color: btRow.modelData.connected ? Theme.accent : Theme.textMuted
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 24
                        spacing: 1

                        Text {
                            width: parent.width
                            textFormat: Text.PlainText
                            text: btRow.modelData.name || btRow.modelData.address
                            color: Theme.textPrimary
                            font.family: Theme.sansFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: btRow.modelData.connected ? Theme.fontWeightStrong : Theme.fontWeightNormal
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            textFormat: Text.PlainText
                            text: btRow.modelData.connected ? "Connected" : (btRow.modelData.paired ? "Paired" : btRow.modelData.address)
                            color: btRow.modelData.connected ? Theme.accent : Theme.textMuted
                            font.family: Theme.sansFamily
                            font.pixelSize: Theme.fontSizeSmall - 1
                            elide: Text.ElideRight
                        }
                    }
                }

                Row {
                    id: btBtns

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    PanelButton {
                        label: btRow.modelData.connected ? "Disconnect" : (btRow.modelData.paired ? "Connect" : "Pair")
                        accented: !btRow.modelData.connected
                        available: !Bluetooth.busy
                        onActivated: {
                            if (btRow.modelData.connected)
                                Bluetooth.disconnectDevice(btRow.modelData.address);
                            else if (btRow.modelData.paired)
                                Bluetooth.connectDevice(btRow.modelData.address);
                            else
                                Bluetooth.pairDevice(btRow.modelData.address);
                        }
                    }

                    PanelButton {
                        visible: btRow.modelData.paired
                        glyph: Glyphs.xmark
                        available: !Bluetooth.busy
                        onActivated: Bluetooth.forgetDevice(btRow.modelData.address)
                    }
                }
            }
        }

        PanelMessage {
            width: parent.width
            visible: Bluetooth.lastError !== "" && !SettingsContext.searching
            warning: true
            text: Bluetooth.lastError
        }
    }
}
