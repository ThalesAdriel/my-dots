import QtQuick
import QtTest
import Quickshell
import "root:/config"
import "root:/modules"
import "root:/services"

// Drags the icons of the real tray with the mouse. TEST_DRAGS is "name>place", where place is "out" or "in" and a slot, "arrow" or "click".
ShellRoot {
    id: root

    property var drags: Quickshell.env("TEST_DRAGS").split(",").filter(drag => drag !== "")
    property int step: 0
    property int clicks: 0
    property real targetX: 0
    property var entry: null

    function state(): string {
        return (TrayLayout.sections.outside.join(",") + "|" + TrayLayout.sections.inside.join(","));
    }

    // Where a slot is, in the coordinates of the tray.
    function xOf(place: string): real {
        if (place === "arrow")
            return tray.width - 3;
        const slots = place.startsWith("out") ? 0 : tray.width - 5 - tray.insideCount * tray.step + tray.itemSpacing;
        return slots + (Number(place.replace(/\D/g, "")) + 0.5) * tray.step;
    }

    FloatingWindow {
        implicitWidth: 600
        implicitHeight: 60

        TrayDrawer {
            id: tray

            anchors.right: parent.right
            anchors.rightMargin: 100
        }
    }

    TestEvent {
        id: mouse
    }

    SequentialAnimation {
        id: run

        PauseAnimation {
            duration: 700
        }
        ScriptAction {
            script: {
                const [name, place] = root.drags[root.step].split(">");
                root.entry = Array.from(tray.children).find(child => child.key === name);
                mouse.mousePress(root.entry, root.entry.width / 2, 5, Qt.LeftButton, Qt.NoModifier, -1);
                if (place === "click") {
                    root.targetX = root.entry.x + root.entry.width / 2 + 2;
                } else {
                    mouse.mouseMove(root.entry, root.entry.width / 2 + 15, 5, -1, Qt.LeftButton, Qt.NoModifier);
                }
            }
        }
        // Twice, because the tray changes width once the icon crosses the arrow.
        PauseAnimation {
            duration: 400
        }
        ScriptAction {
            script: {
                const place = root.drags[root.step].split(">")[1];
                if (place !== "click")
                    root.targetX = root.xOf(place);
                mouse.mouseMove(tray, root.targetX, 5, -1, Qt.LeftButton, Qt.NoModifier);
            }
        }
        PauseAnimation {
            duration: 400
        }
        ScriptAction {
            script: {
                const place = root.drags[root.step].split(">")[1];
                if (place !== "click")
                    root.targetX = root.xOf(place);
                mouse.mouseMove(tray, root.targetX, 5, -1, Qt.LeftButton, Qt.NoModifier);
            }
        }
        PauseAnimation {
            duration: 700
        }
        ScriptAction {
            script: {
                mouse.mouseRelease(root.entry, root.entry.width / 2, 5, Qt.LeftButton, Qt.NoModifier, -1);
                root.step++;
                if (root.step < root.drags.length)
                    run.restart();
                else
                    done.start();
            }
        }
    }

    Timer {
        interval: 200
        running: true
        onTriggered: {
            tray.expanded = Quickshell.env("TEST_CLOSED") !== "1";
            if (root.drags.length > 0)
                run.start();
            else
                done.start();
        }
    }

    Timer {
        id: done

        interval: 1000
        onTriggered: {
            console.log("FINAL " + root.state());
            const shown = Array.from(tray.children).filter(child => child.key && child.opacity === 1 && child.x + child.width <= tray.width).sort((a, b) => a.x - b.x);
            console.log("SHOWN " + shown.map(child => child.key).join(","));
            console.log("OPEN " + tray.expanded);
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
