import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "root:/config"
import "root:/components"
import "root:/services"

Scope {
    id: scope

    property bool active: false
    property bool infinite: false
    property int totalSeconds: 60
    property int remainingSeconds: 0
    property string openedOn: ""

    function defaultDuration(): int {
        return Settings.keylockDuration !== undefined ? Settings.keylockDuration : 60;
    }

    function resolveDuration(raw: var): int {
        const str = raw === undefined || raw === null ? "" : String(raw).trim();
        let value;
        if (str === "") {
            value = scope.defaultDuration();
        } else {
            const parsed = parseInt(str, 10);
            value = isNaN(parsed) ? scope.defaultDuration() : parsed;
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

    function enterSubmap(): void {
        Hypr.dispatch("hl.dsp.submap('qsbar-keylock')", "submap qsbar-keylock");
    }

    function exitSubmap(): void {
        Hypr.dispatch("hl.dsp.submap('reset')", "submap reset");
    }

    function start(seconds: var): void {
        const duration = scope.resolveDuration(seconds);
        scope.openedOn = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        scope.infinite = duration === 0;
        scope.totalSeconds = duration;
        scope.remainingSeconds = duration;
        scope.active = true;
        UiState.keyboardCapture = true;
        scope.enterSubmap();
        if (scope.infinite)
            countdownTimer.stop();
        else
            countdownTimer.restart();
        focusTimer.restart();
    }

    function stop(): void {
        if (!scope.active)
            return;
        countdownTimer.stop();
        focusTimer.stop();
        scope.active = false;
        scope.infinite = false;
        scope.remainingSeconds = 0;
        UiState.keyboardCapture = false;
        scope.exitSubmap();
    }

    function toggle(): void {
        if (scope.active)
            scope.stop();
        else
            scope.start(scope.defaultDuration());
    }

    Component.onDestruction: {
        if (scope.active)
            scope.exitSubmap();
    }

    Timer {
        id: countdownTimer

        interval: 1000
        repeat: true
        onTriggered: {
            if (scope.infinite) {
                countdownTimer.stop();
                return;
            }
            if (scope.remainingSeconds <= 1) {
                scope.stop();
            } else {
                scope.remainingSeconds -= 1;
            }
        }
    }

    Timer {
        id: focusTimer

        interval: 25
        onTriggered: {
            if (scope.active)
                keySink.forceActiveFocus();
        }
    }

    IpcHandler {
        target: "keylock"

        function start(seconds: string): void {
            scope.start(seconds);
        }

        function stop(): void {
            scope.stop();
        }

        function toggle(): void {
            scope.toggle();
        }

        function status(): string {
            if (!scope.active)
                return "unlocked";
            return scope.infinite ? "locked infinite" : ("locked " + scope.remainingSeconds + "s");
        }
    }

    PanelWindow {
        id: pillWindow

        screen: {
            for (const candidate of Quickshell.screens) {
                if (candidate.name === scope.openedOn)
                    return candidate;
            }
            return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
        }

        anchors {
            top: true
        }

        margins {
            top: Theme.barHeight + 18
        }

        WlrLayershell.namespace: Theme.panelLayerNamespace
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: scope.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        implicitWidth: 432
        implicitHeight: 68
        exclusiveZone: 0
        color: "transparent"
        visible: scope.active

        // Keep the screen awake, visible, and unlocked while cleaning (loaded lazily like IdleToggle).
        Loader {
            id: inhibitorLoader

            source: "root:/modules/WaylandIdleInhibitor.qml"
        }

        Binding {
            target: inhibitorLoader.item
            property: "window"
            value: pillWindow
            when: inhibitorLoader.status === Loader.Ready
        }

        Binding {
            target: inhibitorLoader.item
            property: "enabled"
            value: scope.active && pillWindow.visible
            when: inhibitorLoader.status === Loader.Ready
        }

        // Keep exclusive keyboard focus on the pill so typing never reaches underlying windows.
        HyprlandFocusGrab {
            windows: [pillWindow]
            active: scope.active && pillWindow.visible
            onCleared: {
                if (scope.active)
                    focusTimer.restart();
            }
        }

        Item {
            id: keySink

            anchors.fill: parent
            focus: true

            Keys.onPressed: event => {
                const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                const alt = (event.modifiers & Qt.AltModifier) !== 0;
                if (ctrl && alt && event.key === Qt.Key_Escape) {
                    event.accepted = true;
                    scope.stop();
                    return;
                }
                // Swallow all other keyboard input while cleaning lock is active.
                event.accepted = true;
            }

            Keys.onReleased: event => {
                event.accepted = true;
            }

            Rectangle {
                id: pill

                anchors.fill: parent
                radius: Theme.cardRadius
                color: Theme.popupBackground
                border.width: 1
                border.color: Theme.cardBorder
                clip: true

                // Bottom progress bar (countdown mode) or full subtle accent strip (infinite mode).
                Rectangle {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    height: 3
                    width: scope.infinite ? parent.width : (scope.totalSeconds > 0 ? parent.width * (scope.remainingSeconds / scope.totalSeconds) : 0)
                    color: Theme.accent
                    opacity: scope.infinite ? 0.65 : 1.0

                    Behavior on width {
                        NumberAnimation {
                            duration: 950
                            easing.type: Easing.Linear
                        }
                    }
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 12
                    anchors.topMargin: 10
                    anchors.bottomMargin: 12
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        radius: Theme.radius
                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                        border.width: 1
                        border.color: Theme.accent

                        IconText {
                            anchors.centerIn: parent
                            fillBarHeight: false
                            text: Glyphs.lock
                            color: Theme.textPrimary
                            font.pixelSize: 15
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            text: "Keyboard Cleaning Lock"
                            color: Theme.textPrimary
                            font.family: Theme.sansFamily
                            font.pixelSize: Theme.fontSize
                            font.weight: Theme.fontWeightStrong
                        }

                        Text {
                            text: scope.infinite ? "Until unlocked — Ctrl + Alt + Esc" : "Press Ctrl + Alt + Esc to unlock early"
                            color: Theme.textSecondary
                            font.family: Theme.sansFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    Text {
                        text: scope.infinite ? "∞" : scope.formatTime(scope.remainingSeconds)
                        color: Theme.textPrimary
                        font.family: Theme.monoFamily
                        font.pixelSize: scope.infinite ? 22 : 16
                        font.weight: Theme.fontWeightStrong
                    }

                    PanelButton {
                        label: "Unlock"
                        accented: true
                        onActivated: scope.stop()
                    }
                }
            }
        }
    }
}
