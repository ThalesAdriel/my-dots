pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import "root:/config"

// In-process shared state & timers for Keyboard Cleaning Lock.
Singleton {
    id: root

    property bool locked: false
    property bool infinite: false
    property bool popupHidden: false
    property int totalSeconds: 60
    property int remainingSeconds: 0
    property string openedOn: ""

    readonly property bool autoHidePopup: Settings.keylockAutoHidePopup !== undefined ? Boolean(Settings.keylockAutoHidePopup) : false
    readonly property int defaultDuration: Settings.keylockDuration !== undefined ? Settings.keylockDuration : 60
    readonly property string formattedRemaining: root.infinite ? "∞" : root.formatTime(root.remainingSeconds)
    readonly property string statusText: {
        if (!root.locked)
            return "unlocked";
        return root.infinite ? "locked infinite" : ("locked " + root.remainingSeconds + "s");
    }

    function resolveDuration(raw: var): int {
        const str = raw === undefined || raw === null ? "" : String(raw).trim();
        let value;
        if (str === "") {
            value = root.defaultDuration;
        } else {
            const parsed = parseInt(str, 10);
            value = isNaN(parsed) ? root.defaultDuration : parsed;
        }
        if (value <= 0)
            return 0;
        return Math.max(5, Math.min(600, value));
    }

    function formatTime(secs: int): string {
        const clamped = Math.max(0, secs);
        const mins = Math.floor(clamped / 60);
        const rem = clamped % 60;
        return (mins < 10 ? "0" : "") + mins + ":" + (rem < 10 ? "0" : "") + rem;
    }

    function start(seconds: var): void {
        const duration = root.resolveDuration(seconds);
        root.openedOn = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        root.infinite = duration === 0;
        root.totalSeconds = duration;
        root.remainingSeconds = duration;
        root.popupHidden = false;
        root.locked = true;
        UiState.keyboardCapture = true;

        if (root.infinite)
            countdownTimer.stop();
        else
            countdownTimer.restart();

        if (root.autoHidePopup)
            autoHideTimer.restart();
        else
            autoHideTimer.stop();
    }

    function stop(): void {
        if (!root.locked)
            return;
        countdownTimer.stop();
        autoHideTimer.stop();
        root.locked = false;
        root.infinite = false;
        root.popupHidden = false;
        root.remainingSeconds = 0;
        UiState.keyboardCapture = false;
    }

    function toggle(): void {
        if (root.locked)
            root.stop();
        else
            root.start(root.defaultDuration);
    }

    function revealPopup(): void {
        if (!root.locked)
            return;
        root.popupHidden = false;
        if (root.autoHidePopup)
            autoHideTimer.restart();
    }

    Timer {
        id: countdownTimer

        interval: 1000
        repeat: true
        onTriggered: {
            if (!root.locked || root.infinite) {
                countdownTimer.stop();
                return;
            }
            if (root.remainingSeconds <= 1) {
                root.stop();
            } else {
                root.remainingSeconds -= 1;
            }
        }
    }

    Timer {
        id: autoHideTimer

        interval: 5000
        onTriggered: {
            if (root.locked && root.autoHidePopup)
                root.popupHidden = true;
        }
    }
}
