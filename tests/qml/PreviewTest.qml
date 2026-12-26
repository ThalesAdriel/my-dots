import QtQuick
import QtTest
import Quickshell
import "root:/config"
import "root:/modules/settings"
import "root:/services"

// Uses the preview of a settings page with the mouse and the keyboard. TEST_STEPS is a list of "part>x,y", which drags it by that
// many pixels of the screen, "part*x,y", which drags its corner, "part", a click, "part+Key", and "=value", a choice in a row.
ShellRoot {
    id: root

    property var steps: Quickshell.env("TEST_STEPS").split(" ")
    property int step: 0
    property var part: null
    property real dx: 0
    property real dy: 0

    function find(item: Item, name: string): Item {
        if (item.stage !== undefined && item.name === name && item.visible)
            return item;
        for (const child of item.children) {
            const found = root.find(child, name);
            if (found)
                return found;
        }
        return null;
    }

    function choose(item: Item, value: string): void {
        if (item.options !== undefined && item.picked !== undefined && item.options.some(option => option.value === value))
            item.picked(value);
        for (const child of item.children)
            root.choose(child, value);
    }

    FloatingWindow {
        id: window

        Loader {
            id: page

            width: 620
            source: Quickshell.env("TEST_PAGE")
        }
    }

    TestEvent {
        id: event
    }

    Timer {
        id: act

        interval: 900
        running: true
        onTriggered: {
            const [, name, action, value] = root.steps[root.step].match(/^(\w*)([>*+=]?)(.*)$/);
            if (action === "=") {
                root.choose(page.item, value);
                root.step++;
                (root.step < root.steps.length ? act : finish).start();
                return;
            }
            root.part = root.find(page.item, name);
            const spot = {
                x: root.part.width / 2,
                y: root.part.height * 0.9
            };
            if (action === "*") {
                const scaling = root.part.stage.zoom * root.part.factor;
                spot.x = root.part.width + 4 / scaling;
                spot.y = root.part.height + 4 / scaling;
            }
            const from = root.part.mapToItem(null, spot.x, spot.y);
            const surface = window.contentItem;
            event.mousePress(surface, from.x, from.y, Qt.LeftButton, Qt.NoModifier, -1);
            if (action === ">" || action === "*") {
                [root.dx, root.dy] = value.split(",").map(Number);
                const zoom = root.part.stage.zoom;
                for (const portion of [0.3, 0.7, 1])
                    event.mouseMove(surface, from.x + root.dx * zoom * portion, from.y + root.dy * zoom * portion, -1, Qt.LeftButton, Qt.NoModifier);
                event.mouseRelease(surface, from.x + root.dx * zoom, from.y + root.dy * zoom, Qt.LeftButton, Qt.NoModifier, -1);
            } else {
                event.mouseRelease(surface, from.x, from.y, Qt.LeftButton, Qt.NoModifier, -1);
                if (action === "+")
                    event.keyClick(Qt["Key_" + value], Qt.NoModifier, -1);
            }
            root.step++;
            (root.step < root.steps.length ? act : finish).start();
        }
    }

    // Past the timer that saves.
    Timer {
        id: finish

        interval: 900
        onTriggered: {
            console.log("TAB " + page.item.tab);
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
