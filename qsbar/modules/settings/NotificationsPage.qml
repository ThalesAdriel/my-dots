pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: notificationsPage

    spacing: 18

    Group {
        title: "Toast popups"

        ChoiceRow {
            label: "Toast style"
            options: [
                {
                    value: "integrated",
                    label: "Attached"
                },
                {
                    value: "floating",
                    label: "Floating"
                }
            ]
            current: Settings.notificationStyle
            onPicked: value => Settings.notificationStyle = value
        }

        SliderRow {
            label: "Width"
            value: Settings.notificationWidth
            minimum: 280
            maximum: 560
            suffix: "px"
            onAdjusted: newValue => Settings.notificationWidth = Math.round(newValue)
        }

        SliderRow {
            label: "Minimum height"
            value: Settings.notificationHeight
            minimum: 44
            maximum: 140
            suffix: "px"
            onAdjusted: newValue => Settings.notificationHeight = Math.round(newValue)
        }

        SliderRow {
            label: "Time on screen"
            value: Settings.notificationSeconds
            minimum: 2
            maximum: 30
            suffix: "s"
            onAdjusted: newValue => Settings.notificationSeconds = Math.round(newValue)
        }

        ToggleRow {
            label: "Pause popups in fullscreen"
            checked: Settings.dndOnFullscreen
            onToggled: Settings.dndOnFullscreen = !Settings.dndOnFullscreen
        }
    }

    Group {
        title: "Copy sound effects"

        ToggleRow {
            label: "Play sound when copying to clipboard"
            checked: Settings.copySoundEnabled
            onToggled: Settings.copySoundEnabled = !Settings.copySoundEnabled
        }

        ChoiceRow {
            label: "Sound style"
            applies: Settings.copySoundEnabled
            options: [
                { value: "pencil", label: "Pencil" },
                { value: "custom", label: "Custom" }
            ]
            current: Settings.copySoundPreset
            onPicked: value => Settings.copySoundPreset = String(value)
        }

        ToggleRow {
            label: "Variable pitch"
            applies: Settings.copySoundEnabled
            checked: Settings.copySoundVaryPitch
            onToggled: Settings.copySoundVaryPitch = !Settings.copySoundVaryPitch
        }

        FieldRow {
            label: "Custom sound file"
            applies: Settings.copySoundEnabled && Settings.copySoundPreset === "custom"
            value: Settings.copySoundCustomPath
            placeholder: "~/Sounds/copy.wav"
            browse: "file"
            nameFilters: ["*.wav", "*.ogg", "*.mp3", "*.flac"]
            onCommitted: text => Settings.copySoundCustomPath = text.trim()
        }

        SliderRow {
            label: "Copy sound volume"
            applies: Settings.copySoundEnabled
            value: Math.round(Settings.copySoundVolume * 100)
            minimum: 5
            maximum: 100
            suffix: "%"
            onAdjusted: newValue => Settings.copySoundVolume = Math.round(newValue) / 100
        }

        ButtonRow {
            label: "Preview copy sound"
            applies: Settings.copySoundEnabled
            onTriggered: CopySound.playPreview()
        }
    }

    Group {
        title: "Screenshot preview"

        ChoiceRow {
            label: "Screenshot feedback"
            options: [
                { value: "thumbnail", label: "Floating thumbnail" },
                { value: "notification", label: "Notification" }
            ]
            current: Settings.screenshotStyle
            onPicked: value => Settings.screenshotStyle = String(value)
        }

        ToggleRow {
            label: "Play shutter sound"
            checked: Settings.screenshotSound
            onToggled: Settings.screenshotSound = !Settings.screenshotSound
        }

        SliderRow {
            applies: Settings.screenshotStyle === "thumbnail"
            label: "Thumbnail duration"
            value: Settings.screenshotThumbnailSeconds
            minimum: 3
            maximum: 15
            suffix: "s"
            onAdjusted: newValue => Settings.screenshotThumbnailSeconds = Math.round(newValue)
        }
    }
}
