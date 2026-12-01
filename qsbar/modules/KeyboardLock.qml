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

    property bool grabSuppressed: false

    Connections {
        target: KeyboardLockService

        function onLockedChanged(): void {
            if (KeyboardLockService.locked) {
                scope.grabSuppressed = false;
                focusTimer.restart();
            } else {
                focusTimer.stop();
                reassertFocusTimer.stop();
                scope.grabSuppressed = false;
                Qt.callLater(gc);
            }
        }
    }

    Timer {
        id: focusTimer

        interval: 20
        onTriggered: {
            if (KeyboardLockService.locked && lockWindowLoader.item)
                lockWindowLoader.item.focusKeys();
        }
    }

    Timer {
        id: reassertFocusTimer

        interval: 40
        onTriggered: {
            if (KeyboardLockService.locked && lockWindowLoader.item) {
                scope.grabSuppressed = true;
                Qt.callLater(() => {
                    if (KeyboardLockService.locked && lockWindowLoader.item) {
                        scope.grabSuppressed = false;
                        lockWindowLoader.item.focusKeys();
                    }
                });
            }
        }
    }

    IpcHandler {
        target: "keylock"

        function start(seconds: string): void {
            KeyboardLockService.start(seconds);
        }

        function stop(): void {
            KeyboardLockService.stop();
        }

        function toggle(): void {
            KeyboardLockService.toggle();
        }

        function status(): string {
            return KeyboardLockService.statusText;
        }
    }

    Loader {
        id: lockWindowLoader

        active: KeyboardLockService.locked

        onLoaded: {
            if (KeyboardLockService.locked && item)
                item.focusKeys();
        }

        sourceComponent: Component {
            PanelWindow {
                id: lockWindow

                function focusKeys(): void {
                    keySink.forceActiveFocus();
                }

                screen: {
                    for (const candidate of Quickshell.screens) {
                        if (candidate.name === KeyboardLockService.openedOn)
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

                WlrLayershell.namespace: KeyboardLockService.popupHidden ? "qsbar" : Theme.panelLayerNamespace
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

                implicitWidth: 432
                implicitHeight: 68
                exclusiveZone: 0
                color: "transparent"
                visible: true

                // When the visual pill auto-hides after 5s, let mouse clicks pass through while keeping
                // the window mapped with exclusive keyboard focus and idle inhibition 100% active.
                mask: Region {
                    item: KeyboardLockService.popupHidden ? null : pill
                }

                // Keep the screen awake, visible, and unlocked while cleaning (loaded lazily like IdleToggle).
                Loader {
                    id: inhibitorLoader

                    source: "root:/modules/WaylandIdleInhibitor.qml"
                }

                Binding {
                    target: inhibitorLoader.item
                    property: "window"
                    value: lockWindow
                    when: inhibitorLoader.status === Loader.Ready
                }

                Binding {
                    target: inhibitorLoader.item
                    property: "enabled"
                    value: KeyboardLockService.locked && lockWindow.visible
                    when: inhibitorLoader.status === Loader.Ready
                }

                // Exclusive Hyprland focus grab so keyboard events never leak to underlying windows.
                HyprlandFocusGrab {
                    id: focusGrab

                    windows: [lockWindow]
                    active: KeyboardLockService.locked && lockWindow.visible && !scope.grabSuppressed
                    onCleared: {
                        if (KeyboardLockService.locked && !scope.grabSuppressed)
                            reassertFocusTimer.restart();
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
                    KeyboardLockService.stop();
                    return;
                }
                // Swallow every other key press while cleaning lock is active.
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
                opacity: KeyboardLockService.popupHidden ? 0.0 : 1.0
                scale: KeyboardLockService.popupHidden ? 0.94 : 1.0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.durationBase
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Theme.easingCurve
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.durationBase
                        easing.type: Easing.Bezier
                        easing.bezierCurve: Theme.easingCurve
                    }
                }

                // Bottom progress bar (countdown mode) or full subtle accent strip (infinite mode).
                Rectangle {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    height: 3
                    width: KeyboardLockService.infinite ? parent.width : (KeyboardLockService.totalSeconds > 0 ? parent.width * (KeyboardLockService.remainingSeconds / KeyboardLockService.totalSeconds) : 0)
                    color: Theme.accent
                    opacity: KeyboardLockService.infinite ? 0.65 : 1.0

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
                            text: KeyboardLockService.infinite ? "Until unlocked — Ctrl + Alt + Esc" : "Press Ctrl + Alt + Esc to unlock early"
                            color: Theme.textSecondary
                            font.family: Theme.sansFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }
                    }

                    Text {
                        text: KeyboardLockService.formattedRemaining
                        color: Theme.textPrimary
                        font.family: Theme.monoFamily
                        font.pixelSize: KeyboardLockService.infinite ? 22 : 16
                        font.weight: Theme.fontWeightStrong
                    }

                    PanelButton {
                        label: "Unlock"
                        accented: true
                        onActivated: KeyboardLockService.stop()
                    }
                }
            }
        }
            }
        }
    }
}
