pragma ComponentBehavior: Bound

import QtQuick
import "root:/config"
import "root:/components"
import "root:/services"

// The first thing on screen after the first login, and only then. All of it is somewhere else in Settings too, so a search
// leaves it out.
Column {
    id: welcomePage

    // As keybinds.lua has them, which is new here too.
    readonly property var shortcuts: [
        {
            combo: "Super + Space",
            action: "Open an app"
        },
        {
            combo: "Super + Return",
            action: "Terminal"
        },
        {
            combo: "Super + E",
            action: "Files"
        },
        {
            combo: "Super + Q",
            action: "Close the window"
        },
        {
            combo: "Super + Tab",
            action: "See every workspace"
        },
        {
            combo: "Super + V",
            action: "What was copied before"
        },
        {
            combo: "Super + Shift + S",
            action: "Screenshot of a region"
        },
        {
            combo: "Super + L",
            action: "Lock the screen"
        },
        {
            combo: "Super + M",
            action: "Restart or power off"
        },
        {
            combo: "Super + I",
            action: "These settings"
        }
    ]

    spacing: 18
    visible: !SettingsContext.searching

    Component.onCompleted: {
        Wallpaper.scan();
        Wallpaper.refresh();
    }

    Group {
        title: "Keys to start with"

        Grid {
            id: keys

            readonly property int gap: 32

            width: parent.width
            columns: width > 560 ? 2 : 1
            columnSpacing: keys.gap

            Repeater {
                model: welcomePage.shortcuts

                delegate: Item {
                    id: shortcut

                    required property var modelData

                    width: (keys.width - keys.gap * (keys.columns - 1)) / keys.columns
                    height: 32

                    Text {
                        anchors.left: parent.left
                        anchors.right: caps.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: shortcut.modelData.action
                        elide: Text.ElideRight
                        color: Theme.textSecondary
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    KeyCaps {
                        id: caps

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        combo: shortcut.modelData.combo
                    }
                }
            }
        }

        PanelMessage {
            width: parent.width
            text: "Super is the key with the Windows logo. The rest of them are in Keyboard, under Keybinds."
        }
    }

    Group {
        title: "Make it yours"

        SwatchRow {
            label: "Accent colour"
            options: SettingsContext.accentColors
            current: Settings.accentColor
            onPicked: value => Settings.accentColor = value
        }

        WallpaperGrid {
            selected: Object.values(Wallpaper.current)
            onPicked: path => Wallpaper.apply(path, "")
        }
    }

    Group {
        title: "Next"

        ButtonRow {
            label: "Arrange the monitors, and their resolution"
            onTriggered: UiState.settingsAsked("displays")
        }

        ButtonRow {
            label: "Keyboard layout"
            onTriggered: UiState.settingsAsked("keyboard")
        }

        ButtonRow {
            label: "What the bar shows"
            onTriggered: UiState.settingsAsked("bar")
        }
    }
}
