pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: advancedPage

    spacing: 18

    Group {
        title: "Hardware & sidebar"

        ToggleRow {
            label: "Show hidden hardware pages (Wi-Fi / Bluetooth)"
            checked: Settings.showAllHardwarePages
            onToggled: Settings.showAllHardwarePages = !Settings.showAllHardwarePages
        }
    }

    Group {
        title: "Panels & surface"

        SwatchRow {
            label: "Surface colour"
            options: SettingsContext.surfaceColors
            current: Settings.surfaceColor
            onPicked: value => Settings.surfaceColor = value
        }

        SliderRow {
            label: "Panel opacity"
            value: Settings.panelOpacity
            minimum: 0.3
            maximum: 1
            decimals: 2
            onAdjusted: newValue => Settings.panelOpacity = newValue
        }

        SliderRow {
            label: "Distance from bar"
            value: Settings.panelGap
            minimum: 0
            maximum: 24
            suffix: "px"
            onAdjusted: newValue => Settings.panelGap = Math.round(newValue)
        }

        ToggleRow {
            label: "Panel background blur"
            checked: Settings.panelBlur
            onToggled: Settings.panelBlur = !Settings.panelBlur
        }

        ButtonRow {
            label: "Match bar colour and opacity"
            enabledAction: Settings.surfaceColor !== Settings.barColor || Settings.panelOpacity !== Settings.barOpacity
            onTriggered: {
                Settings.surfaceColor = Settings.barColor;
                Settings.panelOpacity = Settings.barOpacity;
            }
        }
    }

    Group {
        title: "Hover & interaction"

        SliderRow {
            label: "Hover opacity"
            value: Settings.hoverOpacity
            minimum: 0
            maximum: 0.6
            decimals: 2
            onAdjusted: newValue => Settings.hoverOpacity = newValue
        }

        SliderRow {
            label: "Hover corner radius"
            value: Settings.hoverRadius
            minimum: 0
            maximum: 20
            suffix: "px"
            onAdjusted: newValue => Settings.hoverRadius = Math.round(newValue)
        }
    }

    Group {
        title: "Scrolling"

        ToggleRow {
            label: "Smooth scrolling"
            checked: Settings.smoothScrolling
            onToggled: Settings.smoothScrolling = !Settings.smoothScrolling
        }

        SliderRow {
            label: "Shell scroll speed"
            value: Settings.settingsScrollSpeed
            minimum: 0.4
            maximum: 2.5
            decimals: 1
            suffix: "x"
            onAdjusted: newValue => Settings.settingsScrollSpeed = Math.round(newValue * 10) / 10
        }
    }

    Group {
        title: "Backup"

        FieldRow {
            label: "File with all the settings"
            value: Backup.path
            placeholder: "~/my-dots-settings.json"
            browse: "file"
            nameFilters: ["*.json"]
            onCommitted: text => Backup.path = text
        }

        ButtonRow {
            label: "Export all settings to it"
            onTriggered: Backup.save()
        }

        ButtonRow {
            label: "Import all settings from it"
            onTriggered: Backup.load()
        }

        ButtonRow {
            label: "Undo the import"
            applies: Backup.before !== null
            onTriggered: Backup.undo()
        }

        PanelMessage {
            width: parent.width
            visible: !SettingsContext.searching
            warning: Backup.failed
            text: Backup.message || "Takes your startup apps and user.lua too, which run commands: only import a file of yours. The monitor layout and the pictures stay out."
        }
    }

    Group {
        title: "Reset"

        ButtonRow {
            label: "Restore all shell defaults"
            onTriggered: Settings.restoreDefaults()
        }
    }
}
