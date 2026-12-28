pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: wallpaperColumn

    // Which output a click sets, or all of them.
    property string target: ""

    spacing: 18

    Component.onCompleted: {
        Wallpaper.scan();
        Wallpaper.refresh();
    }

    PanelMessage {
        width: parent.width
        visible: !Wallpaper.available && !SettingsContext.searching
        warning: true
        text: "awww is not answering, so the desktop wallpaper cannot be changed. Is awww-daemon running?"
    }

    Group {
        title: "Desktop"

        // Only asked with more than one output to tell apart.
        ChoiceRow {
            applies: Wallpaper.outputs.length > 1
            label: "Screen"
            options: [
                {
                    value: "",
                    label: "All"
                }
            ].concat(Wallpaper.outputs.map(name => ({
                        value: name,
                        label: name
                    })))
            current: wallpaperColumn.target
            onPicked: value => wallpaperColumn.target = value
        }

        WallpaperGrid {
            selected: {
                if (wallpaperColumn.target === "")
                    return Object.values(Wallpaper.current);
                const shown = Wallpaper.current[wallpaperColumn.target];
                return shown !== undefined ? [shown] : [];
            }
            onPicked: path => Wallpaper.apply(path, wallpaperColumn.target)
        }

        // Only shows once awww draws again.
        ChoiceRow {
            label: "Scaling"
            options: [
                {
                    value: "crop",
                    label: "Fill"
                },
                {
                    value: "fit",
                    label: "Fit"
                },
                {
                    value: "no",
                    label: "Center"
                }
            ]
            current: Settings.wallpaperResize
            onPicked: value => {
                Settings.wallpaperResize = value;
                Wallpaper.reapply();
            }
        }

        PanelMessage {
            width: parent.width
            visible: Wallpaper.lastError !== "" && !SettingsContext.searching
            warning: true
            text: Wallpaper.lastError
        }

        // The lock screen grid lists the same folder.
        FieldRow {
            label: "Folder"
            value: Settings.wallpaperFolder
            placeholder: "~/.config/wallpapers"
            browse: "folder"
            onCommitted: text => Settings.wallpaperFolder = text.trim()
        }
    }

    Group {
        title: "Change by itself"

        ChoiceRow {
            label: "Next picture every"
            options: [
                {
                    value: 0,
                    label: "Never"
                },
                {
                    value: 30,
                    label: "30 min"
                },
                {
                    value: 60,
                    label: "1 h"
                },
                {
                    value: 180,
                    label: "3 h"
                },
                {
                    value: 1440,
                    label: "Day"
                }
            ]
            current: Settings.wallpaperEvery
            onPicked: value => Wallpaper.setEvery(value)
        }

        ToggleRow {
            label: "Random order"
            applies: Settings.wallpaperEvery > 0
            checked: Settings.wallpaperShuffle
            onToggled: Settings.wallpaperShuffle = !Settings.wallpaperShuffle
        }

        ButtonRow {
            label: "Next picture now"
            enabledAction: Wallpaper.images.length > 1
            onTriggered: Wallpaper.advance()
        }
    }

    Group {
        title: "Transition"

        ChoiceRow {
            label: "Style"
            options: Wallpaper.transitions
            current: Settings.wallpaperTransition
            onPicked: value => Settings.wallpaperTransition = value
        }

        SliderRow {
            applies: Settings.wallpaperTransition !== "none"
            label: "Duration"
            value: Settings.wallpaperTransitionSeconds
            minimum: 0.2
            maximum: 3
            decimals: 1
            suffix: "s"
            onAdjusted: newValue => Settings.wallpaperTransitionSeconds = Math.round(newValue * 10) / 10
        }
    }
}
