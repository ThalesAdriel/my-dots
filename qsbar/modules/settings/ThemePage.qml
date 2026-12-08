pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    spacing: 18

    Component.onCompleted: SystemTheme.refresh()

    PanelMessage {
        width: parent.width
        visible: !SystemTheme.loaded && !SettingsContext.searching
        warning: true
        text: SystemTheme.path + " could not be read. Changes apply to this session but are not kept for the next one."
    }

    Group {
        title: "Applications"

        PickerRow {
            label: "GTK theme"
            options: SystemTheme.gtkThemes
            current: SystemTheme.gtkTheme
            onPicked: value => SystemTheme.set("gtk_theme", value)
        }

        PickerRow {
            label: "Icon theme"
            options: SystemTheme.iconThemes
            current: SystemTheme.iconTheme
            onPicked: value => SystemTheme.set("icon_theme", value)
        }

        ChoiceRow {
            label: "Style"
            options: [
                {
                    value: "prefer-dark",
                    label: "Dark"
                },
                {
                    value: "prefer-light",
                    label: "Light"
                }
            ]
            current: SystemTheme.colorScheme
            onPicked: value => SystemTheme.set("color_scheme", value)
        }

        ChoiceRow {
            label: "Title bar buttons"
            options: [
                {
                    value: "close",
                    label: "Close"
                },
                {
                    value: "all",
                    label: "All"
                },
                {
                    value: "none",
                    label: "None"
                }
            ]
            current: SystemTheme.titleButtons
            onPicked: value => SystemTheme.set("title_buttons", value)
        }

        // libadwaita takes nine named accents rather than a colour.
        ToggleRow {
            label: "Accent from the bar"
            checked: SystemTheme.accentFromBar
            onToggled: SystemTheme.set("accent_from_bar", SystemTheme.accentFromBar ? 0 : 1)
        }

        ToggleRow {
            label: "Theme Flatpak apps too"
            checked: SystemTheme.flatpakTheme
            onToggled: SystemTheme.set("flatpak_theme", SystemTheme.flatpakTheme ? 0 : 1)
        }
    }

    Group {
        title: "Fonts"

        FontPickerRow {
            label: "Interface font"
            options: SystemTheme.fontFamilies
            current: SystemTheme.familyOf(SystemTheme.fontName)
            onPicked: value => SystemTheme.set("font_name", value + " " + SystemTheme.sizeOf(SystemTheme.fontName, 11))
        }

        StepperRow {
            label: "Interface font size"
            value: SystemTheme.sizeOf(SystemTheme.fontName, 11)
            minimum: 6
            maximum: 32
            onAdjusted: newValue => SystemTheme.set("font_name", SystemTheme.familyOf(SystemTheme.fontName) + " " + newValue)
        }

        FontPickerRow {
            label: "Monospace font"
            options: SystemTheme.monoFamilies
            current: SystemTheme.familyOf(SystemTheme.monospaceFontName)
            onPicked: value => SystemTheme.set("monospace_font_name", value + " " + SystemTheme.sizeOf(SystemTheme.monospaceFontName, 10))
        }

        StepperRow {
            label: "Monospace font size"
            value: SystemTheme.sizeOf(SystemTheme.monospaceFontName, 10)
            minimum: 6
            maximum: 32
            onAdjusted: newValue => SystemTheme.set("monospace_font_name", SystemTheme.familyOf(SystemTheme.monospaceFontName) + " " + newValue)
        }

        Rectangle {
            id: fontPreviewCard

            readonly property bool hit: SettingsContext.shows(fontPreviewCard, "font preview interface monospace sample live")
            readonly property string uiFamily: SystemTheme.familyOf(SystemTheme.fontName) || Theme.sansFamily
            readonly property real uiSize: Math.max(8, Math.min(36, Math.round(SystemTheme.sizeOf(SystemTheme.fontName, 11) * SystemTheme.textScale)))
            readonly property string monoFamily: SystemTheme.familyOf(SystemTheme.monospaceFontName) || Theme.monoFamily
            readonly property real monoSize: Math.max(8, Math.min(36, Math.round(SystemTheme.sizeOf(SystemTheme.monospaceFontName, 10) * SystemTheme.textScale)))

            width: parent.width
            height: fontPreviewCard.hit ? fontPreviewCol.implicitHeight + 20 : 0
            visible: fontPreviewCard.hit
            radius: Theme.radius
            color: Theme.fillTrack

            Column {
                id: fontPreviewCol

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                Column {
                    width: parent.width
                    spacing: 2

                    Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        text: "INTERFACE · " + fontPreviewCard.uiFamily + " " + SystemTheme.sizeOf(SystemTheme.fontName, 11) + "pt"
                        color: Theme.textMuted
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSizeSmall - 2
                        font.weight: Theme.fontWeightStrong
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                        text: "The quick brown fox jumps over the lazy dog · Áéíóú 0123456789"
                        color: Theme.textPrimary
                        font.family: fontPreviewCard.uiFamily
                        font.pixelSize: fontPreviewCard.uiSize
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.fillTrack
                }

                Column {
                    width: parent.width
                    spacing: 2

                    Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        text: "MONOSPACE · " + fontPreviewCard.monoFamily + " " + SystemTheme.sizeOf(SystemTheme.monospaceFontName, 10) + "pt"
                        color: Theme.textMuted
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSizeSmall - 2
                        font.weight: Theme.fontWeightStrong
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                        text: "const ok = (a !== b) => [0, 1, 2]; // 1234567890"
                        color: Theme.textSecondary
                        font.family: fontPreviewCard.monoFamily
                        font.pixelSize: fontPreviewCard.monoSize
                    }
                }
            }
        }

        ChoiceRow {
            label: "Antialiasing"
            options: [
                {
                    value: "none",
                    label: "None"
                },
                {
                    value: "grayscale",
                    label: "Grayscale"
                },
                {
                    value: "rgba",
                    label: "Subpixel"
                }
            ]
            current: SystemTheme.fontAntialiasing
            onPicked: value => SystemTheme.set("font_antialiasing", value)
        }

        ChoiceRow {
            label: "Hinting"
            options: [
                {
                    value: "none",
                    label: "None"
                },
                {
                    value: "slight",
                    label: "Slight"
                },
                {
                    value: "medium",
                    label: "Medium"
                },
                {
                    value: "full",
                    label: "Full"
                }
            ]
            current: SystemTheme.fontHinting
            onPicked: value => SystemTheme.set("font_hinting", value)
        }

        StepperRow {
            label: "Text scaling factor"
            value: SystemTheme.textScale
            minimum: 0.5
            maximum: 3
            step: 0.01
            decimals: 2
            onAdjusted: newValue => SystemTheme.set("text_scaling_factor", newValue)
        }
    }

    Group {
        title: "Cursor"

        PickerRow {
            label: "Cursor theme"
            options: SystemTheme.cursorThemes
            current: SystemTheme.cursorTheme
            onPicked: value => SystemTheme.set("cursor_theme", value)
        }

        ChoiceRow {
            label: "Size"
            options: SystemTheme.cursorSizes.map(size => ({
                        value: size,
                        label: String(size)
                    }))
            current: SystemTheme.cursorSize
            onPicked: value => SystemTheme.set("cursor_size", value)
        }

        PanelMessage {
            width: parent.width
            visible: SystemTheme.cursorError !== "" && !SettingsContext.searching
            warning: true
            text: "Hyprland did not take the cursor: " + SystemTheme.cursorError
        }
    }
}
