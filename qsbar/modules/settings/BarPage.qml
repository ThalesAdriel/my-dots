pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: barPage

    property string tab: "bar"

    spacing: 18

    SubTabs {
        tabs: [
            {
                value: "bar",
                label: "Bar"
            },
            {
                value: "plank",
                label: "Plank"
            },
            {
                value: "clock",
                label: "Clock"
            }
        ]
        current: barPage.tab
        onPicked: value => barPage.tab = value
    }

    Column {
        id: barTab

        readonly property string searchTitle: "Bar"
        readonly property bool hit: SettingsContext.searching && SettingsContext.anyHit(barTab.children)

        width: parent.width
        spacing: 18
        visible: SettingsContext.searching ? barTab.hit : barPage.tab === "bar"

        Group {
            title: "Bar"

            ChoiceRow {
                label: "Monitor"
                applies: Quickshell.screens.length > 1
                options: Monitors.choices(Settings.barMonitor)
                current: Settings.barMonitor
                onPicked: value => Settings.barMonitor = value
            }

            SwatchRow {
                label: "Colour"
                options: SettingsContext.surfaceColors
                current: Settings.barColor
                onPicked: value => Settings.barColor = value
            }

            SliderRow {
                label: "Opacity"
                value: Settings.barOpacity
                minimum: 0
                maximum: 1
                decimals: 2
                onAdjusted: newValue => Settings.barOpacity = newValue
            }

            SliderRow {
                label: "Height"
                value: Settings.barHeight
                minimum: 24
                maximum: 48
                suffix: "px"
                onAdjusted: newValue => Settings.barHeight = Math.round(newValue)
            }

            SliderRow {
                label: "Corner radius"
                value: Settings.barRadius
                minimum: 0
                maximum: 20
                suffix: "px"
                onAdjusted: newValue => Settings.barRadius = Math.round(newValue)
            }

            ToggleRow {
                label: "Background blur"
                checked: Settings.barBlur
                onToggled: Settings.barBlur = !Settings.barBlur
            }
        }

        Group {
            title: "Outer corners"

            ToggleRow {
                label: "Round into the screen edges"
                checked: Settings.outerCorners
                onToggled: Settings.outerCorners = !Settings.outerCorners
            }

            SliderRow {
                applies: Settings.outerCorners
                label: "Corner size"
                value: Settings.outerCornerRadius
                minimum: 4
                maximum: 32
                suffix: "px"
                onAdjusted: newValue => Settings.outerCornerRadius = Math.round(newValue)
            }
        }

        Group {
            title: "Icons and spacing"

            SliderRow {
                label: "Icon size"
                value: Settings.iconSize
                minimum: 10
                maximum: 24
                suffix: "px"
                onAdjusted: newValue => Settings.iconSize = Math.round(newValue)
            }

            SliderRow {
                label: "Icon padding"
                value: Settings.iconPadding
                minimum: 0
                maximum: 12
                suffix: "px"
                onAdjusted: newValue => Settings.iconPadding = Math.round(newValue)
            }

            SliderRow {
                label: "Module spacing"
                value: Settings.moduleSpacing
                minimum: 0
                maximum: 16
                suffix: "px"
                onAdjusted: newValue => Settings.moduleSpacing = Math.round(newValue)
            }

            SliderRow {
                label: "Workspace spacing"
                value: Settings.workspaceSpacing
                minimum: 2
                maximum: 28
                suffix: "px"
                onAdjusted: newValue => Settings.workspaceSpacing = Math.round(newValue)
            }
        }

        Group {
            title: "Bar modules"

            ToggleRow {
                label: "Wi-Fi and Ethernet"
                checked: Settings.showNetwork
                onToggled: Settings.showNetwork = !Settings.showNetwork
            }

            ToggleRow {
                label: "VPN (always shown when active)"
                checked: Settings.showVpn
                onToggled: Settings.showVpn = !Settings.showVpn
            }

            ToggleRow {
                label: "Bluetooth"
                checked: Settings.showBluetooth
                onToggled: Settings.showBluetooth = !Settings.showBluetooth
            }

            ToggleRow {
                label: "Battery"
                checked: Settings.showBattery
                onToggled: Settings.showBattery = !Settings.showBattery
            }

            ToggleRow {
                label: "Battery percentage"
                applies: Settings.showBattery
                checked: Settings.showBatteryPercent
                onToggled: Settings.showBatteryPercent = !Settings.showBatteryPercent
            }

            ChoiceRow {
                label: "Battery percentage position"
                applies: Settings.showBattery && Settings.showBatteryPercent
                options: [
                    { value: "left", label: "Left" },
                    { value: "right", label: "Right" },
                    { value: "inside", label: "Inside" }
                ]
                current: Settings.batteryPercentStyle === "outside" ? "right" : Settings.batteryPercentStyle
                onPicked: value => Settings.batteryPercentStyle = String(value)
            }

            ToggleRow {
                label: "Screen recording"
                checked: Settings.showRecording
                onToggled: Settings.showRecording = !Settings.showRecording
            }

            ToggleRow {
                label: "Keep awake"
                checked: Settings.keepAwake
                onToggled: Settings.keepAwake = !Settings.keepAwake
            }

            ToggleRow {
                label: "Keyboard cleaning lock"
                checked: Settings.showKeyboardLock
                onToggled: Settings.showKeyboardLock = !Settings.showKeyboardLock
            }
        }
    }

    Column {
        id: plankTab

        readonly property string searchTitle: "Plank dock apps pinned autohide"
        readonly property bool hit: SettingsContext.searching && SettingsContext.anyHit(plankTab.children)

        width: parent.width
        spacing: 18
        visible: SettingsContext.searching ? plankTab.hit : barPage.tab === "plank"

        Group {
            title: "Plank / Dock"

            ToggleRow {
                label: "Enable Plank dock"
                checked: Settings.plankEnabled
                onToggled: Settings.plankEnabled = !Settings.plankEnabled
            }

            ChoiceRow {
                label: "Dock position"
                applies: Settings.plankEnabled
                options: [
                    { value: "bottom", label: "Bottom" },
                    { value: "left", label: "Left" },
                    { value: "right", label: "Right" }
                ]
                current: Settings.plankPosition
                onPicked: value => Settings.plankPosition = String(value)
            }

            ChoiceRow {
                label: "Monitor"
                applies: Settings.plankEnabled && Quickshell.screens.length > 1
                options: Monitors.choices(Settings.plankMonitor)
                current: Settings.plankMonitor
                onPicked: value => Settings.plankMonitor = value
            }

            ToggleRow {
                label: "Only the windows of each monitor"
                applies: Settings.plankEnabled && Quickshell.screens.length > 1
                checked: Settings.plankPerMonitor
                onToggled: Settings.plankPerMonitor = !Settings.plankPerMonitor
            }

            ChoiceRow {
                label: "Windows and the dock"
                applies: Settings.plankEnabled
                options: [
                    { value: "reserve", label: "Reserve space" },
                    { value: "over", label: "Over the windows" },
                    { value: "hide", label: "Auto-hide" }
                ]
                current: Settings.plankAutoHide ? "hide" : (Settings.plankOverWindows ? "over" : "reserve")
                onPicked: value => {
                    Settings.plankAutoHide = value === "hide";
                    Settings.plankOverWindows = value === "over";
                }
            }

            SliderRow {
                label: "Dock icon size"
                applies: Settings.plankEnabled
                value: Settings.plankIconSize
                minimum: 28
                maximum: 72
                suffix: "px"
                onAdjusted: newValue => Settings.plankIconSize = Math.round(newValue)
            }

            SliderRow {
                label: "Hover magnification"
                applies: Settings.plankEnabled
                value: Settings.plankMagnification
                minimum: 1.0
                maximum: 1.6
                decimals: 2
                suffix: "x"
                onAdjusted: newValue => Settings.plankMagnification = Math.round(newValue * 20) / 20
            }

            SliderRow {
                label: "Dock opacity"
                applies: Settings.plankEnabled
                value: Settings.plankOpacity
                minimum: 0
                maximum: 1
                decimals: 2
                onAdjusted: newValue => Settings.plankOpacity = newValue
            }

            SliderRow {
                label: "Dock corner radius"
                applies: Settings.plankEnabled
                value: Settings.plankRadius
                minimum: 0
                maximum: 28
                suffix: "px"
                onAdjusted: newValue => Settings.plankRadius = Math.round(newValue)
            }

            SliderRow {
                label: "Icon spacing"
                applies: Settings.plankEnabled
                value: Settings.plankSpacing
                minimum: 2
                maximum: 16
                suffix: "px"
                onAdjusted: newValue => Settings.plankSpacing = Math.round(newValue)
            }

            ToggleRow {
                label: "Show app tooltips on hover"
                applies: Settings.plankEnabled
                checked: Settings.plankShowTooltips
                onToggled: Settings.plankShowTooltips = !Settings.plankShowTooltips
            }

            ToggleRow {
                label: "Show running indicator dots"
                applies: Settings.plankEnabled
                checked: Settings.plankShowRunningDots
                onToggled: Settings.plankShowRunningDots = !Settings.plankShowRunningDots
            }

            ToggleRow {
                label: "macOS border on Plank"
                applies: Settings.plankEnabled
                checked: Settings.macBorderDecoration
                onToggled: Settings.macBorderDecoration = !Settings.macBorderDecoration
            }

            ToggleRow {
                label: "Don't move mouse when clicking an app"
                applies: Settings.plankEnabled
                checked: Settings.plankKeepMouse
                onToggled: Settings.plankKeepMouse = !Settings.plankKeepMouse
            }

            ToggleRow {
                label: "Open new apps in an empty workspace"
                applies: Settings.plankEnabled
                checked: Settings.plankOpenNewWorkspace
                onToggled: Settings.plankOpenNewWorkspace = !Settings.plankOpenNewWorkspace
            }
        }
    }

    Column {
        id: clockTab

        readonly property string searchTitle: "Clock calendar overview"
        readonly property bool hit: SettingsContext.searching && SettingsContext.anyHit(clockTab.children)

        width: parent.width
        spacing: 18
        visible: SettingsContext.searching ? clockTab.hit : barPage.tab === "clock"

        Group {
            title: "Clock and calendar"

            ToggleRow {
                label: "Show seconds"
                checked: Settings.clockShowSeconds
                onToggled: Settings.clockShowSeconds = !Settings.clockShowSeconds
            }

            ToggleRow {
                label: "12 hour clock"
                checked: Settings.clockUse12Hour
                onToggled: Settings.clockUse12Hour = !Settings.clockUse12Hour
            }

            ToggleRow {
                label: "Minute progress line"
                checked: Settings.clockShowProgress
                onToggled: Settings.clockShowProgress = !Settings.clockShowProgress
            }

            ToggleRow {
                label: "Calendar opens on year view"
                checked: Settings.calendarYearView
                onToggled: Settings.calendarYearView = !Settings.calendarYearView
            }
        }

        Group {
            title: "Overview"

            ToggleRow {
                label: "Window previews in overview"
                checked: Settings.overviewPreviews
                onToggled: Settings.overviewPreviews = !Settings.overviewPreviews
            }
        }
    }
}
