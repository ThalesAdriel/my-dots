pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: trayPage

    property bool flatpakAppsOpen: false

    Component.onCompleted: FlatpakTray.refresh()

    spacing: 18

    Group {
        title: "System tray"

        PanelMessage {
            width: parent.width
            visible: TrayLayout.items.length === 0 && !SettingsContext.searching
            text: "No applications are currently showing a system tray icon."
        }

        PanelMessage {
            width: parent.width
            visible: TrayLayout.items.length > 0 && !SettingsContext.searching
            text: "Drag the icons on the bar to reorder them. Past the arrow, they stay visible with the tray closed."
        }

        Repeater {
            model: TrayLayout.items

            delegate: Item {
                id: trayRow

                required property var modelData

                readonly property string itemLabel: {
                    const candidates = [trayRow.modelData.tooltipTitle, trayRow.modelData.title, trayRow.modelData.id];
                    for (const candidate of candidates) {
                        if (typeof candidate === "string" && candidate.length > 0)
                            return candidate;
                    }
                    return "Tray item";
                }
                readonly property bool hit: SettingsContext.shows(trayRow, "tray system icon " + trayRow.itemLabel)

                width: parent.width
                height: trayRow.hit ? 38 : 0
                visible: trayRow.hit

                Row {
                    anchors.left: parent.left
                    anchors.right: trayActionBtn.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    IconImage {
                        anchors.verticalCenter: parent.verticalCenter
                        implicitSize: 18
                        source: trayRow.modelData.icon
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 28
                        textFormat: Text.PlainText
                        text: trayRow.itemLabel
                        color: Theme.textPrimary
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }
                }

                PanelButton {
                    id: trayActionBtn

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    label: "Open"
                    onActivated: trayRow.modelData.activate()
                }
            }
        }
    }

    Group {
        title: "Flatpak tray support"

        PanelMessage {
            width: parent.width
            visible: !FlatpakTray.available && !SettingsContext.searching
            warning: true
            text: "flatpak was not found. Flatpak tray overrides require Flatpak."
        }

        PanelMessage {
            width: parent.width
            visible: FlatpakTray.lastError !== "" && !SettingsContext.searching
            warning: true
            text: FlatpakTray.lastError
        }

        ChoiceRow {
            label: "Tray access mode"
            applies: FlatpakTray.available
            options: [
                { value: "global", label: "All apps" },
                { value: "per-app", label: "Per app" }
            ]
            current: FlatpakTray.globalEnabled ? "global" : "per-app"
            onPicked: value => {
                if (FlatpakTray.busy)
                    return;
                const wantGlobal = value === "global";
                if (wantGlobal !== FlatpakTray.globalEnabled)
                    FlatpakTray.setGlobal(wantGlobal);
            }
        }

        PanelMessage {
            width: parent.width
            visible: FlatpakTray.available && FlatpakTray.globalEnabled && !SettingsContext.searching
            text: "All Flatpak apps are allowed to show system tray icons (global override active)."
        }

        ButtonRow {
            label: trayPage.flatpakAppsOpen ? "Hide installed Flatpak apps" : ("Show installed Flatpak apps (" + FlatpakTray.apps.length + ")")
            applies: FlatpakTray.available && !FlatpakTray.globalEnabled && !SettingsContext.searching
            onTriggered: trayPage.flatpakAppsOpen = !trayPage.flatpakAppsOpen
        }

        Item {
            id: fpBulkRow

            readonly property bool hit: FlatpakTray.available && !FlatpakTray.globalEnabled && trayPage.flatpakAppsOpen && !SettingsContext.searching

            width: parent.width
            height: fpBulkRow.hit ? 32 : 0
            visible: fpBulkRow.hit

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                PanelButton {
                    label: "Enable all"
                    available: !FlatpakTray.busy && FlatpakTray.apps.length > 0
                    onActivated: FlatpakTray.setAllApps(true)
                }

                PanelButton {
                    label: "Disable all"
                    available: !FlatpakTray.busy && FlatpakTray.apps.length > 0
                    onActivated: FlatpakTray.setAllApps(false)
                }
            }

            PanelButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                label: FlatpakTray.busy ? "Updating..." : "Refresh"
                available: !FlatpakTray.busy
                onActivated: FlatpakTray.refresh()
            }
        }

        PanelMessage {
            width: parent.width
            visible: FlatpakTray.available && !FlatpakTray.globalEnabled && trayPage.flatpakAppsOpen && FlatpakTray.loaded && FlatpakTray.apps.length === 0 && !SettingsContext.searching
            text: "No Flatpak applications installed."
        }

        Repeater {
            model: FlatpakTray.available && !FlatpakTray.globalEnabled && (trayPage.flatpakAppsOpen || SettingsContext.searching) ? FlatpakTray.apps : []

            delegate: Item {
                id: fpRow

                required property var modelData

                readonly property bool hit: SettingsContext.shows(fpRow, "flatpak tray override statusnotifier " + fpRow.modelData.name + " " + fpRow.modelData.id)

                width: parent.width
                height: fpRow.hit ? 40 : 0
                visible: fpRow.hit

                Column {
                    anchors.left: parent.left
                    anchors.right: fpBtn.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1

                    Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        text: fpRow.modelData.name
                        color: Theme.textPrimary
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: fpRow.modelData.enabled ? Theme.fontWeightStrong : Theme.fontWeightNormal
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        text: fpRow.modelData.id + (fpRow.modelData.enabled ? " · Tray enabled" : (FlatpakTray.globalEnabled ? " · Inherited (global)" : " · Tray blocked"))
                        color: fpRow.modelData.enabled || FlatpakTray.globalEnabled ? Theme.accent : Theme.textMuted
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSizeSmall - 1
                        elide: Text.ElideRight
                    }
                }

                PanelButton {
                    id: fpBtn

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    label: fpRow.modelData.enabled ? "Disable" : "Enable"
                    accented: fpRow.modelData.enabled
                    available: !FlatpakTray.busy
                    onActivated: FlatpakTray.setApp(fpRow.modelData.id, !fpRow.modelData.enabled)
                }
            }
        }
    }

    Group {
        title: "Tray & bar indicators"

        SliderRow {
            label: "Tray icon size"
            value: Settings.iconSize
            minimum: 10
            maximum: 24
            suffix: "px"
            onAdjusted: newValue => Settings.iconSize = Math.round(newValue)
        }

        SliderRow {
            label: "Tray icon spacing"
            value: Settings.iconPadding
            minimum: 0
            maximum: 12
            suffix: "px"
            onAdjusted: newValue => Settings.iconPadding = Math.round(newValue)
        }

        ToggleRow {
            label: "Wi-Fi and Ethernet indicator"
            checked: Settings.showNetwork
            onToggled: Settings.showNetwork = !Settings.showNetwork
        }

        ToggleRow {
            label: "VPN indicator (always shown when active)"
            checked: Settings.showVpn
            onToggled: Settings.showVpn = !Settings.showVpn
        }

        ToggleRow {
            label: "Bluetooth indicator"
            checked: Settings.showBluetooth
            onToggled: Settings.showBluetooth = !Settings.showBluetooth
        }

        ToggleRow {
            label: "Battery indicator"
            checked: Settings.showBattery
            onToggled: Settings.showBattery = !Settings.showBattery
        }

        ToggleRow {
            label: "Battery percentage"
            applies: Settings.showBattery
            checked: Settings.showBatteryPercent
            onToggled: Settings.showBatteryPercent = !Settings.showBatteryPercent
        }

        ToggleRow {
            label: "Screen recording indicator"
            checked: Settings.showRecording
            onToggled: Settings.showRecording = !Settings.showRecording
        }

        ToggleRow {
            label: "Keep awake indicator"
            checked: Settings.keepAwake
            onToggled: Settings.keepAwake = !Settings.keepAwake
        }
    }
}
