import QtQuick
import QtTest
import Quickshell
import "root:/config"
import "root:/modules"

// Selects text with the mouse and the keyboard. TEST_STEPS is a list of ["ipc", function, arguments...], the way the script calls it,
// ["drag", x, y, x, y] and ["click", x, y, times], in the coordinates of the picture, ["press", button], ["key", key, modifiers] and
// ["wait"], and what is on the screen is written after each one.
ShellRoot {
    id: root

    property var steps: JSON.parse(Quickshell.env("TEST_STEPS"))
    property int step: 0

    function find(item: var, matches: var): var {
        if (matches(item))
            return item;
        for (const child of item.children || []) {
            const found = root.find(child, matches);
            if (found)
                return found;
        }
        return null;
    }

    function shot(): var {
        return root.find(selection.window.contentItem, item => item.fillMode !== undefined);
    }

    function act(name: string, args: var): void {
        if (name === "ipc") {
            Quickshell.execDetached(["qs", "ipc", "-p", Quickshell.shellPath("shell.qml"), "call", "text"].concat(args));
            return;
        }
        const content = selection.window.contentItem;
        const events = Qt.createQmlObject("import QtTest; TestEvent {}", content);
        if (name === "drag") {
            const [x, y, toX, toY] = args;
            events.mousePress(content, root.shot().x + x, root.shot().y + y, Qt.LeftButton, Qt.NoModifier, -1);
            events.mouseMove(content, root.shot().x + (x + toX) / 2, root.shot().y + (y + toY) / 2, -1, Qt.LeftButton, Qt.NoModifier);
            events.mouseMove(content, root.shot().x + toX, root.shot().y + toY, -1, Qt.LeftButton, Qt.NoModifier);
            events.mouseRelease(content, root.shot().x + toX, root.shot().y + toY, Qt.LeftButton, Qt.NoModifier, -1);
        } else if (name === "click") {
            const x = root.shot().x + args[0];
            const y = root.shot().y + args[1];
            for (let i = 0; i < args[2]; i++) {
                events.mousePress(content, x, y, Qt.LeftButton, Qt.NoModifier, -1);
                events.mouseRelease(content, x, y, Qt.LeftButton, Qt.NoModifier, -1);
            }
        } else if (name === "press") {
            root.find(content, item => item.label === args[0] && item.available).activated();
        } else if (name === "key") {
            // There is no keyboard here for the compositor to give the window.
            content.Window.contentItem.focus = true;
            events.keyClick(args[0], args[1] || Qt.NoModifier, -1);
        }
    }

    function say(): void {
        const window = selection.window;
        if (!window) {
            console.log("TEXT closed");
            return;
        }
        const shot = root.shot();
        const label = root.find(window.contentItem, item => item.text !== undefined && item.font !== undefined);
        const marked = Array.from(shot.children).filter(item => item.ends !== undefined && item.visible).map(item => [item.x, item.y, item.width, item.height].map(Math.round).join(","));
        console.log("TEXT " + JSON.stringify({
            screen: window.screen.name,
            place: [shot.x, shot.y, shot.width, shot.height].map(Math.round),
            loaded: shot.status === Image.Ready,
            said: label.text,
            selected: selection.selected ? selection.textOf(selection.first, selection.last) : "",
            marked: marked
        }));
    }

    TextSelection {
        id: selection
    }

    Timer {
        id: next

        interval: 600
        running: true
        onTriggered: {
            const [name, ...args] = root.steps[root.step];
            root.act(name, args);
            look.start();
        }
    }

    Timer {
        id: look

        interval: 500
        onTriggered: {
            root.say();
            root.step++;
            if (root.step < root.steps.length) {
                next.interval = 50;
                next.start();
                return;
            }
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
