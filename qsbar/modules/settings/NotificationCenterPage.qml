pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: notificationCenterPage

    spacing: 18

    Group {
        title: "Control Center"

        ToggleRow {
            label: "Night light in Control Center"
            checked: Settings.showNightLight
            onToggled: Settings.showNightLight = !Settings.showNightLight
        }

        ToggleRow {
            label: "Night light active"
            checked: Settings.nightLightEnabled
            onToggled: Settings.nightLightEnabled = !Settings.nightLightEnabled
        }

        SliderRow {
            label: "Night light temperature"
            applies: Settings.nightLightEnabled || Settings.showNightLight
            value: Settings.nightLightTemperature
            minimum: 2000
            maximum: 6500
            suffix: "K"
            onAdjusted: newValue => Settings.nightLightTemperature = Math.round(newValue / 100) * 100
        }

        ToggleRow {
            label: "Power plan in Control Center"
            checked: Settings.showPowerProfiles
            onToggled: Settings.showPowerProfiles = !Settings.showPowerProfiles
        }
    }

    Group {
        title: "Notification Center"

        ToggleRow {
            label: "Do not disturb"
            checked: Notifications.doNotDisturb
            onToggled: Notifications.doNotDisturb = !Notifications.doNotDisturb
        }

        ToggleRow {
            label: "Keep notifications after a restart"
            checked: Settings.keepNotifications
            onToggled: Settings.keepNotifications = !Settings.keepNotifications
        }

        ButtonRow {
            label: Notifications.count > 0 ? ("Clear all notifications (" + Notifications.count + ")") : "No unread notifications"
            enabledAction: Notifications.count > 0
            onTriggered: Notifications.dismissAll()
        }
    }
}
