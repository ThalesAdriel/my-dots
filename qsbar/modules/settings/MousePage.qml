pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: mousePage

    spacing: 18

    PanelMessage {
        width: parent.width
        visible: InputConfig.lastError !== "" && !SettingsContext.searching
        warning: true
        text: InputConfig.lastError
    }

    Group {
        title: "Mouse"

        SliderRow {
            label: "Sensitivity"
            value: InputConfig.sensitivity
            minimum: -1.0
            maximum: 1.0
            decimals: 2
            onAdjusted: newValue => InputConfig.sensitivity = Math.round(newValue * 20) / 20
        }

        ChoiceRow {
            label: "Pointer acceleration"
            current: InputConfig.accelProfile
            options: [
                {
                    label: "Flat (Off)",
                    value: "flat"
                },
                {
                    label: "Adaptive",
                    value: "adaptive"
                }
            ]
            onPicked: value => InputConfig.accelProfile = String(value)
        }

        ToggleRow {
            label: "Reverse / natural scrolling"
            checked: InputConfig.naturalScroll
            onToggled: InputConfig.naturalScroll = !InputConfig.naturalScroll
        }

        SliderRow {
            label: "Mouse scroll speed"
            value: InputConfig.scrollFactor
            minimum: 0.2
            maximum: 3.0
            decimals: 2
            suffix: "x"
            onAdjusted: newValue => InputConfig.scrollFactor = Math.round(newValue * 20) / 20
        }
    }

    Group {
        title: "Touchpad"

        ToggleRow {
            label: "Natural scrolling"
            checked: InputConfig.touchpadNaturalScroll
            onToggled: InputConfig.touchpadNaturalScroll = !InputConfig.touchpadNaturalScroll
        }

        ToggleRow {
            label: "Disable while typing"
            checked: InputConfig.touchpadDisableWhileTyping
            onToggled: InputConfig.touchpadDisableWhileTyping = !InputConfig.touchpadDisableWhileTyping
        }

        ToggleRow {
            label: "Clickfinger behavior"
            checked: InputConfig.touchpadClickfingerBehavior
            onToggled: InputConfig.touchpadClickfingerBehavior = !InputConfig.touchpadClickfingerBehavior
        }

        SliderRow {
            label: "Touchpad scroll speed"
            value: InputConfig.touchpadScrollFactor
            minimum: 0.1
            maximum: 2.0
            decimals: 2
            suffix: "x"
            onAdjusted: newValue => InputConfig.touchpadScrollFactor = Math.round(newValue * 20) / 20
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

    ButtonRow {
        label: "Restore input defaults"
        onTriggered: InputConfig.restoreDefaults()
    }
}
