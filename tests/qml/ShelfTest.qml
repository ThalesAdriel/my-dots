import QtQuick
import Quickshell
import "root:/modules"
import "root:/services"

// A bar on each monitor. TEST_STEPS is a list of what happens to the shelf: "peek:2", a drag that got to the bar of that monitor,
// "open:2", "drop:path,path", "remove", the first thing on it, and "wait".
ShellRoot {
    id: root

    property var steps: Quickshell.env("TEST_STEPS").split(" ")
    property int step: 0

    function find(item: var): var {
        if (item.monitor !== undefined && item.attended !== undefined)
            return item;
        for (const child of item.children || []) {
            const found = root.find(child);
            if (found)
                return found;
        }
        return null;
    }

    function say(): void {
        const on = bars.instances.map(bar => root.find(bar.contentItem)).filter(shelf => shelf.shown).map(shelf => shelf.monitor.replace("HEADLESS-", ""));
        console.log("SHELF " + (on.length > 0 ? on.join("+") + ":" : "") + ShelfService.items.map(item => item.title).join(" "));
    }

    Variants {
        id: bars

        model: Monitors.bar

        Bar {
        }
    }

    Timer {
        id: act

        interval: 1000
        running: true
        onTriggered: {
            const [name, value] = root.steps[root.step].split(":");
            if (name === "peek")
                ShelfService.peek("HEADLESS-" + value);
            else if (name === "open")
                ShelfService.openShelf("HEADLESS-" + value);
            else if (name === "drop")
                ShelfService.addDrop({ hasUrls: true, urls: [], text: value.replace(",", "\n") });
            else if (name === "remove")
                ShelfService.removeItem(ShelfService.items[0].id);
            look.interval = name === "wait" ? 900 : 100;
            look.start();
        }
    }

    Timer {
        id: look

        onTriggered: {
            root.say();
            root.step++;
            if (root.step < root.steps.length) {
                act.interval = 50;
                act.start();
                return;
            }
            finish.start();
        }
    }

    // Past the timer that saves.
    Timer {
        id: finish

        interval: 400
        onTriggered: {
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
