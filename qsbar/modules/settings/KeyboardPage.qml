pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: keyboardPage

    property string tab: "keyboard"

    spacing: 18

    SubTabs {
        tabs: [
            {
                value: "keyboard",
                label: "Keyboard"
            },
            {
                value: "keybinds",
                label: "Keybinds"
            }
        ]
        current: keyboardPage.tab
        onPicked: value => keyboardPage.tab = value
    }

    Column {
        id: keyboardTab

        readonly property string searchTitle: "Keyboard layout variant repeat numlock invert brightness keys cleaning lock keylock"
        readonly property bool hit: SettingsContext.searching && SettingsContext.anyHit(keyboardTab.children)

        width: parent.width
        spacing: 18
        visible: SettingsContext.searching ? keyboardTab.hit : keyboardPage.tab === "keyboard"

        PanelMessage {
            width: parent.width
            visible: InputConfig.lastError !== "" && !SettingsContext.searching
            warning: true
            text: InputConfig.lastError
        }

        Group {
            title: "Keyboard"

            FieldRow {
                label: "Layout"
                value: InputConfig.kbLayout
                placeholder: "br"
                onCommitted: text => {
                    const cleaned = InputConfig.sanitizeKeymap(text, InputConfig.defaults.kb_layout);
                    InputConfig.kbLayout = cleaned;
                }
            }

            FieldRow {
                label: "Variant"
                value: InputConfig.kbVariant
                placeholder: "abnt2"
                onCommitted: text => {
                    InputConfig.kbVariant = InputConfig.sanitizeKeymap(text, "");
                }
            }

            ToggleRow {
                label: "NumLock on startup"
                checked: InputConfig.numlockByDefault
                onToggled: InputConfig.numlockByDefault = !InputConfig.numlockByDefault
            }

            ToggleRow {
                label: "Invert brightness keys"
                checked: InputConfig.invertBrightnessKeys
                onToggled: InputConfig.invertBrightnessKeys = !InputConfig.invertBrightnessKeys
            }

            SliderRow {
                label: "Repeat delay"
                value: InputConfig.repeatDelay
                minimum: 100
                maximum: 1000
                decimals: 0
                suffix: " ms"
                onAdjusted: newValue => InputConfig.repeatDelay = Math.round(newValue / 10) * 10
            }

            SliderRow {
                label: "Repeat rate"
                value: InputConfig.repeatRate
                minimum: 10
                maximum: 100
                decimals: 0
                suffix: "/s"
                onAdjusted: newValue => InputConfig.repeatRate = Math.round(newValue)
            }
        }

        Group {
            title: "Keyboard Cleaning Lock"

            Item {
                id: keylockNote

                readonly property bool hit: SettingsContext.shows(keylockNote, "keyboard cleaning lock disable keys wipe clean unlock ctrl alt esc")

                width: parent.width
                height: keylockNote.hit ? keylockNoteText.implicitHeight + 4 : 0
                visible: keylockNote.hit

                Text {
                    id: keylockNoteText

                    width: parent.width
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    text: "Temporarily blocks all keyboard input so you can wipe and clean your keyboard without typing or triggering shortcuts, while keeping your screen awake, visible, and unlocked. Press Ctrl + Alt + Esc or click Unlock on the floating pill to unlock early."
                    color: Theme.textSecondary
                    font.family: Theme.sansFamily
                    font.pixelSize: Theme.fontSizeSmall
                    lineHeight: 1.35
                }
            }

            ToggleRow {
                label: "Show keyboard lock button in bar"
                checked: Settings.showKeyboardLock
                onToggled: Settings.showKeyboardLock = !Settings.showKeyboardLock
            }

            ToggleRow {
                label: "Auto-hide popup after 5 seconds"
                checked: Settings.keylockAutoHidePopup
                onToggled: Settings.keylockAutoHidePopup = !Settings.keylockAutoHidePopup
            }

            ChoiceRow {
                label: "Lock duration"
                options: [
                    { value: 0, label: "Infinite" },
                    { value: 30, label: "30s" },
                    { value: 60, label: "60s" },
                    { value: 120, label: "120s" },
                    { value: 300, label: "300s" }
                ]
                current: Settings.keylockDuration
                onPicked: value => Settings.keylockDuration = Number(value)
            }

            PanelMessage {
                width: parent.width
                visible: KeyboardLockService.locked && !SettingsContext.searching
                text: "Active: " + KeyboardLockService.statusText + " (" + KeyboardLockService.formattedRemaining + ")"
            }

            ButtonRow {
                label: KeyboardLockService.locked
                    ? ("Unlock keyboard (" + KeyboardLockService.formattedRemaining + ")")
                    : (Settings.keylockDuration <= 0 ? "Start keyboard cleaning lock (Infinite)" : ("Start keyboard cleaning lock (" + Settings.keylockDuration + "s)"))
                onTriggered: {
                    if (KeyboardLockService.locked) {
                        KeyboardLockService.stop();
                    } else {
                        UiState.settingsOpen = false;
                        Qt.callLater(() => KeyboardLockService.start(Settings.keylockDuration));
                    }
                }
            }
        }

        ButtonRow {
            label: "Restore input defaults"
            onTriggered: InputConfig.restoreDefaults()
        }
    }

    KeybindsPage {
        id: keybindsTab

        readonly property string searchTitle: "Keybinds shortcuts"
        readonly property bool hit: SettingsContext.searching && SettingsContext.anyHit(keybindsTab.children)

        width: parent.width
        visible: SettingsContext.searching ? keybindsTab.hit : keyboardPage.tab === "keybinds"
    }
}
