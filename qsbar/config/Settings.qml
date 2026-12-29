pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // All of it, for Backup.
    readonly property var stored: adapter

    property alias barColor: adapter.barColor
    property alias barOpacity: adapter.barOpacity
    property alias barRadius: adapter.barRadius
    property alias barHeight: adapter.barHeight
    // The one monitor the bar or the Plank is on, by name, or "" for all of them.
    property alias barMonitor: adapter.barMonitor
    property alias plankMonitor: adapter.plankMonitor

    property alias outerCorners: adapter.outerCorners
    property alias outerCornerRadius: adapter.outerCornerRadius
    property alias barBlur: adapter.barBlur
    property alias panelRadius: adapter.panelRadius
    property alias panelGap: adapter.panelGap
    property alias surfaceColor: adapter.surfaceColor
    property alias panelOpacity: adapter.panelOpacity
    property alias panelBlur: adapter.panelBlur

    property alias hoverOpacity: adapter.hoverOpacity
    property alias hoverRadius: adapter.hoverRadius
    property alias accentColor: adapter.accentColor

    property alias iconSize: adapter.iconSize
    property alias iconPadding: adapter.iconPadding
    property alias moduleSpacing: adapter.moduleSpacing
    property alias workspaceSpacing: adapter.workspaceSpacing

    // The four bar modules that stay off until asked for: each costs a polled process while it is on.
    property alias showNetwork: adapter.showNetwork
    property alias showVpn: adapter.showVpn
    property alias vpnAutoconnect: adapter.vpnAutoconnect
    property alias showBluetooth: adapter.showBluetooth
    property alias showBattery: adapter.showBattery
    property alias showBatteryPercent: adapter.showBatteryPercent
    property alias batteryPercentStyle: adapter.batteryPercentStyle

    // Toasts at 20, 10 and 5%, and suspending at 5%.
    property alias batteryWarnings: adapter.batteryWarnings
    property alias batterySuspend: adapter.batterySuspend

    property alias showRecording: adapter.showRecording
    property alias showKeyboardLock: adapter.showKeyboardLock
    property alias showNightLight: adapter.showNightLight
    property alias showPowerProfiles: adapter.showPowerProfiles
    property alias nightLightEnabled: adapter.nightLightEnabled
    property alias nightLightTemperature: adapter.nightLightTemperature

    // "off", "sunset" or "hours", from and until in minutes of the day, and when the schedule last had its say.
    property alias nightLightSchedule: adapter.nightLightSchedule
    property alias nightLightFrom: adapter.nightLightFrom
    property alias nightLightUntil: adapter.nightLightUntil
    property alias nightLightDecidedAt: adapter.nightLightDecidedAt

    // The saved monitor arrangement, keyed by connector.
    property alias displayLayout: adapter.displayLayout

    // How bright the picture of a screen is that cannot be dimmed itself, by connector and model.
    property alias darkenedScreens: adapter.darkenedScreens

    // The one for all the screens from before that. Only read to put it back.
    property alias gammaBrightness: adapter.gammaBrightness

    // Where a toast is drawn: "integrated" hangs it off the bar, "floating" is the detached card.
    property alias notificationStyle: adapter.notificationStyle

    // How wide a toast is drawn, and how long one that named no timeout of its own stays.
    property alias notificationWidth: adapter.notificationWidth

    // A floor rather than a fixed height.
    property alias notificationHeight: adapter.notificationHeight
    property alias notificationSeconds: adapter.notificationSeconds
    property alias dndOnFullscreen: adapter.dndOnFullscreen

    // The list of the control center is there again after the bar, or the computer, restarts.
    property alias keepNotifications: adapter.keepNotifications

    // Copy sound effects.
    property alias copySoundEnabled: adapter.copySoundEnabled
    property alias copySoundVolume: adapter.copySoundVolume
    property alias copySoundPreset: adapter.copySoundPreset
    property alias copySoundCustomPath: adapter.copySoundCustomPath
    property alias copySoundVaryPitch: adapter.copySoundVaryPitch

    // Screenshot feedback style ("thumbnail" or "notification"), shutter sound, and duration.
    property alias screenshotStyle: adapter.screenshotStyle
    property alias screenshotSound: adapter.screenshotSound
    property alias screenshotThumbnailSeconds: adapter.screenshotThumbnailSeconds

    // What the text of the screen is read in, as tesseract calls them.
    property alias ocrLanguages: adapter.ocrLanguages

    // macOS-style subtle translucent border decoration on bar/popups/dock/settings.
    property alias macBorderDecoration: adapter.macBorderDecoration

    // Show hidden hardware pages (Wi-Fi / Bluetooth) even when hardware is not detected.
    property alias showAllHardwarePages: adapter.showAllHardwarePages

    // Plank / Dock settings.
    property alias plankEnabled: adapter.plankEnabled
    property alias plankAutoHide: adapter.plankAutoHide
    property alias plankOverWindows: adapter.plankOverWindows
    property alias plankPerMonitor: adapter.plankPerMonitor
    property alias plankIconSize: adapter.plankIconSize
    property alias plankPosition: adapter.plankPosition
    property alias plankMagnification: adapter.plankMagnification
    property alias plankOpacity: adapter.plankOpacity
    property alias plankRadius: adapter.plankRadius
    property alias plankSpacing: adapter.plankSpacing
    property alias plankShowTooltips: adapter.plankShowTooltips
    property alias plankShowRunningDots: adapter.plankShowRunningDots
    property alias plankKeepMouse: adapter.plankKeepMouse
    property alias plankOpenNewWorkspace: adapter.plankOpenNewWorkspace
    property alias plankPinnedApps: adapter.plankPinnedApps

    // Floating Shelf & Keyboard Cleaning Lock.
    property alias shelfEnabled: adapter.shelfEnabled
    property alias shelfAutoOpenOnDrag: adapter.shelfAutoOpenOnDrag
    property alias shelfAutoHideAfterDrop: adapter.shelfAutoHideAfterDrop
    property alias shelfShowOnHover: adapter.shelfShowOnHover
    property alias shelfMaxItems: adapter.shelfMaxItems
    property alias keylockDuration: adapter.keylockDuration
    property alias keylockAutoHidePopup: adapter.keylockAutoHidePopup

    // Saved custom appearance presets.
    property alias appearancePresets: adapter.appearancePresets

    // Scroll smoothing and scroll speed multiplier for the settings window.
    property alias smoothScrolling: adapter.smoothScrolling
    property alias settingsScrollSpeed: adapter.settingsScrollSpeed

    // Real surface captures in the overview.
    property alias overviewPreviews: adapter.overviewPreviews

    // How awww moves from one desktop wallpaper to the next.
    property alias wallpaperTransition: adapter.wallpaperTransition
    property alias wallpaperTransitionSeconds: adapter.wallpaperTransitionSeconds

    // awww's --resize.
    property alias wallpaperResize: adapter.wallpaperResize

    // The folder both wallpaper grids list, for the desktop and for the lock screen.
    property alias wallpaperFolder: adapter.wallpaperFolder

    // Minutes between one picture and the next, 0 for never and 1440 for a new day, and when it last changed.
    property alias wallpaperEvery: adapter.wallpaperEvery
    property alias wallpaperShuffle: adapter.wallpaperShuffle
    property alias wallpaperChangedAt: adapter.wallpaperChangedAt

    // Looking for a new version when Settings opens, and when it last could.
    property alias updateCheck: adapter.updateCheck
    property alias updateCheckedAt: adapter.updateCheckedAt

    // The bar's keep awake button, one state for every screen's bar and kept across restarts.
    property alias keepAwake: adapter.keepAwake
    property alias trayOrder: adapter.trayOrder
    property alias trayOutside: adapter.trayOutside

    // Minutes idle before hypridle locks, turns the screens off and suspends, 0 for never.
    property alias idleLockMinutes: adapter.idleLockMinutes
    property alias idleScreenOffMinutes: adapter.idleScreenOffMinutes
    property alias idleSuspendMinutes: adapter.idleSuspendMinutes

    // Hyprland's misc:vrr and render:direct_scanout, which HyprSync writes into hypr/hyprland/gaming.lua.
    property alias vrr: adapter.vrr
    property alias directScanout: adapter.directScanout

    // Set once settings.json has been read, or found missing and written.
    property bool loaded: false

    // No settings.json yet, so nobody has been here before.
    property bool firstRun: false

    property alias clockShowSeconds: adapter.clockShowSeconds
    property alias clockUse12Hour: adapter.clockUse12Hour
    property alias clockShowProgress: adapter.clockShowProgress
    property alias calendarYearView: adapter.calendarYearView

    readonly property string clockFormat: {
        const hour = adapter.clockUse12Hour ? "hh" : "HH";
        const suffix = adapter.clockUse12Hour ? " AP" : "";
        return adapter.clockShowSeconds ? hour + ":mm:ss" + suffix : hour + ":mm" + suffix;
    }

    function restoreDefaults(): void {
        adapter.barColor = "#000000";
        adapter.barOpacity = 0.30;
        adapter.barRadius = 0;
        adapter.barHeight = 25;
        adapter.barMonitor = "";
        adapter.outerCorners = true;
        adapter.outerCornerRadius = 12;
        adapter.barBlur = true;
        adapter.panelRadius = 0;
        adapter.panelGap = 0;
        adapter.surfaceColor = "#000000";
        adapter.panelOpacity = 0.30;
        adapter.panelBlur = true;
        adapter.hoverOpacity = 0.26;
        adapter.hoverRadius = 4;
        adapter.accentColor = "#791b1f";
        adapter.iconSize = 12;
        adapter.iconPadding = 3;
        adapter.moduleSpacing = 0;
        adapter.workspaceSpacing = 2;
        adapter.trayOrder = [];
        adapter.trayOutside = [];
        adapter.showNetwork = false;
        adapter.showVpn = false;
        adapter.vpnAutoconnect = false;
        adapter.showBluetooth = false;
        adapter.showBattery = false;
        adapter.showBatteryPercent = false;
        adapter.batteryPercentStyle = "right";
        adapter.batteryWarnings = true;
        adapter.batterySuspend = false;
        adapter.showRecording = false;
        adapter.showKeyboardLock = false;
        adapter.showNightLight = true;
        adapter.showPowerProfiles = true;
        adapter.nightLightEnabled = false;
        adapter.nightLightTemperature = 4000;
        adapter.nightLightSchedule = "off";
        adapter.nightLightFrom = 1200;
        adapter.nightLightUntil = 420;
        adapter.notificationStyle = "integrated";
        adapter.notificationWidth = 380;
        adapter.notificationHeight = 64;
        adapter.notificationSeconds = 10;
        adapter.dndOnFullscreen = false;
        adapter.keepNotifications = true;
        adapter.copySoundEnabled = false;
        adapter.copySoundVolume = 0.45;
        adapter.copySoundPreset = "pencil";
        adapter.copySoundCustomPath = "";
        adapter.copySoundVaryPitch = false;
        adapter.screenshotStyle = "thumbnail";
        adapter.screenshotSound = true;
        adapter.screenshotThumbnailSeconds = 5;
        adapter.ocrLanguages = ["eng"];
        adapter.macBorderDecoration = true;
        adapter.showAllHardwarePages = false;
        adapter.plankEnabled = false;
        adapter.plankAutoHide = false;
        adapter.plankOverWindows = false;
        adapter.plankPerMonitor = false;
        adapter.plankMonitor = "";
        adapter.plankIconSize = 44;
        adapter.plankPosition = "bottom";
        adapter.plankMagnification = 1.25;
        adapter.plankOpacity = 0.72;
        adapter.plankRadius = 18;
        adapter.plankSpacing = 8;
        adapter.plankShowTooltips = true;
        adapter.plankShowRunningDots = true;
        adapter.plankKeepMouse = false;
        adapter.plankOpenNewWorkspace = false;
        adapter.plankPinnedApps = ["firefox", "kitty", "luciole"];
        adapter.shelfEnabled = true;
        adapter.shelfAutoOpenOnDrag = true;
        adapter.shelfAutoHideAfterDrop = false;
        adapter.shelfShowOnHover = false;
        adapter.shelfMaxItems = 12;
        adapter.keylockDuration = 60;
        adapter.keylockAutoHidePopup = false;
        adapter.appearancePresets = [];
        adapter.smoothScrolling = true;
        adapter.settingsScrollSpeed = 2.3;
        adapter.overviewPreviews = true;
        adapter.wallpaperTransition = "fade";
        adapter.wallpaperTransitionSeconds = 1.2;
        adapter.wallpaperResize = "crop";
        adapter.wallpaperEvery = 0;
        adapter.wallpaperShuffle = false;
        adapter.updateCheck = true;
        adapter.clockShowSeconds = true;
        adapter.clockUse12Hour = false;
        adapter.clockShowProgress = false;
        adapter.calendarYearView = true;
    }

    FileView {
        id: fileView

        path: Quickshell.statePath("settings.json")
        watchChanges: true

        onFileChanged: reload()

        // Debounced rather than written on the spot.
        onAdapterUpdated: writeTimer.restart()

        // Only to put the file there the first time.
        onLoadFailed: {
            writeAdapter();
            root.firstRun = true;
            root.loaded = true;
        }

        onLoaded: root.loaded = true

        JsonAdapter {
            id: adapter

            property string barColor: "#000000"
            property real barOpacity: 0.30
            property int barRadius: 0
            property int barHeight: 25
            property string barMonitor: ""
            property bool outerCorners: true
            property int outerCornerRadius: 12
            property bool barBlur: true
            property int panelRadius: 0
            property int panelGap: 0
            property string surfaceColor: "#000000"
            property real panelOpacity: 0.30
            property bool panelBlur: true

            property real hoverOpacity: 0.26
            property int hoverRadius: 4
            property string accentColor: "#791b1f"

            property int iconSize: 12
            property int iconPadding: 3
            property int moduleSpacing: 0
            property int workspaceSpacing: 2

            property bool showNetwork: false
            property bool showVpn: false
            property bool vpnAutoconnect: false
            property bool showBluetooth: false
            property bool showBattery: false
            property bool showBatteryPercent: false
            property string batteryPercentStyle: "right"
            property bool batteryWarnings: true
            property bool batterySuspend: false
            property bool showRecording: false
            property bool showKeyboardLock: false
            property bool showNightLight: true
            property bool showPowerProfiles: true
            property bool nightLightEnabled: false
            property int nightLightTemperature: 4000
            property string nightLightSchedule: "off"
            property int nightLightFrom: 1200
            property int nightLightUntil: 420
            property double nightLightDecidedAt: 0

            property var displayLayout: ({})

            property var darkenedScreens: ({})
            property int gammaBrightness: 100

            property string notificationStyle: "integrated"
            property int notificationWidth: 380
            property int notificationHeight: 64
            property int notificationSeconds: 10
            property bool dndOnFullscreen: false
            property bool keepNotifications: true

            property bool copySoundEnabled: false
            property real copySoundVolume: 0.45
            property string copySoundPreset: "pencil"
            property string copySoundCustomPath: ""
            property bool copySoundVaryPitch: false
            property string screenshotStyle: "thumbnail"
            property bool screenshotSound: true
            property int screenshotThumbnailSeconds: 5
            property var ocrLanguages: ["eng"]
            property bool macBorderDecoration: true
            property bool showAllHardwarePages: false

            property bool plankEnabled: false
            property bool plankAutoHide: false
            property bool plankOverWindows: false
            property bool plankPerMonitor: false
            property string plankMonitor: ""
            property int plankIconSize: 44
            property string plankPosition: "bottom"
            property real plankMagnification: 1.25
            property real plankOpacity: 0.72
            property int plankRadius: 18
            property int plankSpacing: 8
            property bool plankShowTooltips: true
            property bool plankShowRunningDots: true
            property bool plankKeepMouse: false
            property bool plankOpenNewWorkspace: false
            property var plankPinnedApps: ["firefox", "kitty", "luciole"]

            property bool shelfEnabled: true
            property bool shelfAutoOpenOnDrag: true
            property bool shelfAutoHideAfterDrop: false
            property bool shelfShowOnHover: false
            property int shelfMaxItems: 12
            property int keylockDuration: 60
            property bool keylockAutoHidePopup: false

            property var appearancePresets: []
            property bool smoothScrolling: true
            property real settingsScrollSpeed: 2.3

            property bool overviewPreviews: true

            property string wallpaperTransition: "fade"
            property real wallpaperTransitionSeconds: 1.2
            property string wallpaperResize: "crop"
            property string wallpaperFolder: "~/.config/wallpapers"
            property int wallpaperEvery: 0
            property bool wallpaperShuffle: false
            property double wallpaperChangedAt: 0

            property bool updateCheck: true
            property double updateCheckedAt: 0

            property bool keepAwake: true
            property var trayOrder: []
            property var trayOutside: []
            property int idleLockMinutes: 5
            property int idleScreenOffMinutes: 10
            property int idleSuspendMinutes: 15
            property int vrr: 2
            property int directScanout: 0

            property bool clockShowSeconds: true
            property bool clockUse12Hour: false
            property bool clockShowProgress: false
            property bool calendarYearView: true
        }
    }

    function saveNow(): void {
        if (!root.loaded)
            return;
        writeTimer.stop();
        fileView.writeAdapter();
    }

    onPlankPinnedAppsChanged: {
        if (root.loaded)
            Qt.callLater(root.saveNow);
    }

    Timer {
        id: writeTimer

        interval: 400
        onTriggered: fileView.writeAdapter()
    }
}
