import QtQuick
import Quickshell
import "root:/modules/settings"
import "root:/services"

// Flips a toggle and tells where its knob is in each frame, then does the same to one of the Startup page.
ShellRoot {
    id: root

    property var watched: null
    property string step: ""

    function find(item: var, height: int): var {
        if (item.stretch !== undefined && item.height === height)
            return item;
        for (const child of item.children) {
            const found = root.find(child, height);
            if (found)
                return found;
        }
        return null;
    }

    function watch(step: string, toggle: var): void {
        root.step = step;
        root.watched = toggle;
    }

    Item {
        width: 600

        ToggleRow {
            id: row

            checked: true
        }

        StartupPage {
            id: page

            width: 600
        }
    }

    FrameAnimation {
        running: root.watched !== null
        onTriggered: {
            for (const knob of root.watched.children) {
                if (knob.radius !== undefined && knob.width < root.watched.width)
                    console.log("KNOB " + [root.step, knob.x, knob.y, knob.width, knob.height].join(" "));
            }
        }
    }

    Component.onCompleted: {
        root.watch("born", root.find(row, 24));
        steps.start();
    }

    SequentialAnimation {
        id: steps

        PauseAnimation {
            duration: 300
        }
        ScriptAction {
            script: {
                root.watch("off", root.find(row, 24));
                row.checked = false;
            }
        }
        PauseAnimation {
            duration: 700
        }
        ScriptAction {
            script: {
                StartupApps.add("One", "one", 0, false);
                StartupApps.toggle(0);
                root.watch("on", root.find(row, 24));
                row.checked = true;
            }
        }
        PauseAnimation {
            duration: 700
        }
        ScriptAction {
            script: {
                root.watch("startup", root.find(page, 18));
                StartupApps.toggle(0);
            }
        }
        PauseAnimation {
            duration: 700
        }
        ScriptAction {
            script: {
                StartupApps.remove(0);
                console.log("LEFT " + root.find(page, 18));
                console.log("RESULT ok");
                Qt.exit(0);
            }
        }
    }
}
