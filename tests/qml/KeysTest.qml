import QtQuick
import Quickshell
import "root:/config"
import "root:/modules"
import "root:/services"

// Presses the volume keys on an output that is not there, and tells what the bar says about it.
ShellRoot {
    id: root

    property int step: 0
    readonly property var output: ({
            ready: true,
            audio: {
                muted: true,
                volume: 0.52
            }
        })

    function tell(what: string): void {
        const audio = root.output.audio;
        console.log("STATE " + [what, Math.round(audio.volume * 100), audio.muted, Notifications.popups.map(toast => toast.summary + " " + Notifications.iconGlyph(toast).charCodeAt(0).toString(16)).join("|"), Notifications.count].join(";"));
    }

    MediaKeys {
        id: keys
    }

    NotificationPopups {
    }

    // Apart enough for each press to count, unless it says otherwise.
    Timer {
        interval: 150
        running: true
        repeat: true
        onTriggered: {
            const presses = [
                () => {
                    keys.nudge(root.output, 1);
                    root.tell("up");
                },
                () => {
                    for (let n = 0; n < 30; n++)
                        keys.nudge(root.output, 1);
                    root.tell("held");
                },
                () => {
                    root.output.audio.volume = 0.98;
                    keys.nudge(root.output, 1);
                    root.tell("ceiling");
                },
                () => {
                    root.output.audio.volume = 1.2;
                    keys.nudge(root.output, 1);
                    root.tell("above");
                },
                () => {
                    keys.nudge(root.output, -1);
                    root.tell("below");
                },
                () => {
                    root.output.audio.volume = 0.03;
                    keys.nudge(root.output, -1);
                    root.tell("floor");
                },
                () => {
                    keys.toggleMute(root.output);
                    root.tell("mute");
                },
                () => {
                    keys.toggleMicrophone(root.output);
                    root.tell("microphone");
                },
                () => {
                    keys.nudge(null, 1);
                    root.tell("nothing");
                },
                () => {
                    Notifications.doNotDisturb = true;
                    keys.nudge(root.output, 1);
                    root.tell("quiet");
                }
            ];
            if (root.step < presses.length) {
                presses[root.step]();
                root.step++;
                return;
            }
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
