pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: powerPage

    property int pendingLimitPercent: Battery.limitPercent

    Connections {
        target: Battery

        function onLimitPercentChanged(): void {
            powerPage.pendingLimitPercent = Battery.limitPercent;
        }
    }

    Component.onCompleted: {
        Battery.watching = true;
        Battery.refresh();
        PowerProfiles.detailed = true;
        PowerProfiles.refresh();
    }

    Component.onDestruction: {
        Battery.watching = false;
        PowerProfiles.detailed = false;
    }

    spacing: 18

    // =========================================================================
    // Power Profile
    // =========================================================================
    Group {
        title: "Power profile"

        PanelMessage {
            width: parent.width
            visible: (!PowerProfiles.available || PowerProfiles.sortedProfiles.length === 0) && !SettingsContext.searching
            warning: !PowerProfiles.available
            text: PowerProfiles.lastError !== "" ? PowerProfiles.lastError : "No power profiles available (requires power-profiles-daemon)."
        }

        ChoiceRow {
            label: "Active power plan"
            applies: PowerProfiles.available && PowerProfiles.sortedProfiles.length > 0
            options: PowerProfiles.sortedProfiles.map(profile => ({
                value: profile,
                label: PowerProfiles.label(profile)
            }))
            current: PowerProfiles.active
            onPicked: value => PowerProfiles.set(String(value))
        }
    }

    // =========================================================================
    // Battery & Charge Limiter (30% - 80%)
    // =========================================================================
    Group {
        title: "Battery & charge limiter"

        PanelMessage {
            width: parent.width
            visible: !Battery.present && !SettingsContext.searching
            text: "No internal battery detected on this system."
        }

        Item {
            id: batterySummaryRow

            readonly property bool hit: Battery.present && SettingsContext.shows(batterySummaryRow, "battery charge status health percentage " + Battery.stateLabel)

            width: parent.width
            height: batterySummaryRow.hit ? 40 : 0
            visible: batterySummaryRow.hit

            Row {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                IconText {
                    anchors.verticalCenter: parent.verticalCenter
                    fillBarHeight: false
                    text: Battery.charging ? Glyphs.bolt : Glyphs.batteryLevels[Math.min(4, Math.floor(Battery.percent / 21))]
                    color: Battery.low ? Theme.urgent : (Battery.charging ? "#34c759" : (Battery.chargeLimited ? "#f5c211" : Theme.accent))
                    font.pixelSize: Theme.fontSize
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 28
                    spacing: 2

                    Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        text: Battery.percent + "%  ·  " + Battery.stateLabel + (Battery.timeLabel !== "" ? "  ·  " + Battery.timeLabel : "")
                        color: Theme.textPrimary
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Theme.fontWeightStrong
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        visible: Battery.health > 0 || Battery.limitEnabled
                        textFormat: Text.PlainText
                        text: (Battery.health > 0 ? "Battery health: " + Battery.health + "%" : "") + (Battery.health > 0 && Battery.limitEnabled ? "  ·  " : "") + (Battery.limitEnabled ? "Charge limit active (" + Battery.limitPercent + "%)" : "")
                        color: Theme.textSecondary
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSizeSmall - 1
                        elide: Text.ElideRight
                    }
                }
            }
        }

        ToggleRow {
            label: "Warn when the battery is running out (20%, 10% and 5%)"
            applies: Battery.present
            checked: Settings.batteryWarnings
            onToggled: Settings.batteryWarnings = !Settings.batteryWarnings
        }

        ToggleRow {
            label: "Suspend at 5%"
            applies: Battery.present
            checked: Settings.batterySuspend
            onToggled: Settings.batterySuspend = !Settings.batterySuspend
        }

        ToggleRow {
            label: "Limit maximum battery charge (30%–80%)"
            applies: Battery.present && Battery.limitSupported
            checked: Battery.limitEnabled
            onToggled: Battery.setChargeLimit(!Battery.limitEnabled, powerPage.pendingLimitPercent)
        }

        SliderRow {
            label: "Charge limit threshold"
            applies: Battery.present && Battery.limitSupported && Battery.limitKind !== "conservation_mode"
            value: powerPage.pendingLimitPercent
            minimum: 30
            maximum: 80
            suffix: "%"
            onAdjusted: newValue => {
                const clamped = Math.min(80, Math.max(30, Math.round(newValue / 5) * 5));
                powerPage.pendingLimitPercent = clamped;
                if (Battery.limitEnabled)
                    Battery.setChargeLimit(true, clamped);
            }
        }

        PanelMessage {
            width: parent.width
            visible: Battery.present && Battery.limitSupported && Battery.limitKind === "conservation_mode" && !SettingsContext.searching
            text: "Hardware uses fixed conservation mode (~60% charge threshold)."
        }

        PanelMessage {
            width: parent.width
            visible: Battery.present && !Battery.limitSupported && !SettingsContext.searching
            text: "This battery does not expose a charge threshold interface in sysfs."
        }

        PanelMessage {
            width: parent.width
            visible: Battery.limitError !== "" && !SettingsContext.searching
            warning: true
            text: Battery.limitError
        }
    }

    // =========================================================================
    // Idle & Sleep Timeouts
    // =========================================================================
    Group {
        title: "Idle & sleep"

        ToggleRow {
            label: "Keep awake (pause idle timeouts)"
            checked: Settings.keepAwake
            onToggled: Settings.keepAwake = !Settings.keepAwake
        }

        SliderRow {
            label: "Lock after"
            value: Settings.idleLockMinutes
            minimum: 0
            maximum: 60
            valueText: Settings.idleLockMinutes === 0 ? "never" : Settings.idleLockMinutes + " min"
            onAdjusted: newValue => Settings.idleLockMinutes = Math.round(newValue)
        }

        SliderRow {
            label: "Turn screens off after"
            value: Settings.idleScreenOffMinutes
            minimum: 0
            maximum: 60
            valueText: Settings.idleScreenOffMinutes === 0 ? "never" : Settings.idleScreenOffMinutes + " min"
            onAdjusted: newValue => Settings.idleScreenOffMinutes = Math.round(newValue)
        }

        SliderRow {
            label: "Suspend after"
            value: Settings.idleSuspendMinutes
            minimum: 0
            maximum: 120
            valueText: Settings.idleSuspendMinutes === 0 ? "never" : Settings.idleSuspendMinutes + " min"
            onAdjusted: newValue => Settings.idleSuspendMinutes = Math.round(newValue)
        }
    }
}
