// The atlas that small icons share is as wide as the screen by default, about 7 MB for a few icons.
//@ pragma Env QSG_ATLAS_WIDTH=512
//@ pragma Env QSG_ATLAS_HEIGHT=512

// The class of the settings window, which docks also look for an icon by.
//@ pragma AppId preferences-system

import QtQuick
import Quickshell
import "root:/config"
import "root:/modules"
import "root:/services"

ShellRoot {
    // Built from the start rather than when the theme page first asks for it.
    Component.onCompleted: {
        SystemTheme.followAccent();
        Network.enforceStartupPolicy();
        CopySound.init();
        Wallpaper.init();
        NightLight.init();
    }

    Variants {
        model: Monitors.bar

        Bar {
        }
    }

    Plank {
    }

    NotificationPopups {
    }

    ScreenshotThumbnail {
    }

    TextSelection {
    }

    // One instance, not one per output.
    MediaKeys {
    }

    PolkitDialog {
    }

    EmojiPicker {
    }

    KeyboardLock {
    }

    BatteryWarnings {
    }

    // The first steps, once and over the desktop already in place.
    Timer {
        running: Settings.firstRun
        interval: 1500
        onTriggered: UiState.settingsAsked("welcome")
    }

    // The idle timeouts and game options go out to hypridle and Hyprland as files.
    HyprSync {
    }

    // Covers the whole output, so it hangs off the root rather than the bar.
    Overview {
    }

    // One window for every output, opened on whichever had focus.
    SettingsWindow {
    }

    // Three seconds on screen after Identify is pressed, but one per output.
    Variants {
        model: Quickshell.screens

        IdentifyOverlay {
        }
    }
}
