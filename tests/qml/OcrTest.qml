import QtQuick
import Quickshell
import "root:/config"
import "root:/modules/settings"
import "root:/services"

// Uses the real Text Recognition page. TEST_STEPS is a list of "search:text", "download:por", "switch:por", "remove:por", and "wait",
// and what is on the page is written after each one.
ShellRoot {
    id: root

    property var steps: Quickshell.env("TEST_STEPS").split(" ")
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

    // The row of a language, in either list.
    function row(code: string): var {
        return root.find(page, item => item.modelData === code || (item.modelData !== undefined && item.modelData.code === code));
    }

    function press(code: string): void {
        root.find(root.row(code), item => item.available !== undefined && item.activated !== undefined && item.visible).activated();
    }

    Item {
        width: 800
        height: 700

        OcrPage {
            id: page

            width: 800
        }
    }

    Timer {
        id: act

        interval: 600
        running: true
        onTriggered: {
            const [name, value] = root.steps[root.step].split(":");
            if (name === "search")
                root.find(page, item => item.placeholder !== undefined).text = value;
            else if (name === "switch")
                root.find(root.row(value), item => item.toggled !== undefined).toggled();
            else if (name !== "wait")
                root.press(value);
            look.start();
        }
    }

    Timer {
        id: look

        interval: 700
        onTriggered: {
            const installed = Ocr.installed.map(language => language.code + (language.own ? "*" : "")).join(" ");
            console.log("OCR " + installed + " | " + Settings.ocrLanguages.join("+") + " | " + page.matches.slice(0, 3).join(" ") + " | " + Ocr.error);
            root.step++;
            if (root.step < root.steps.length)
                act.start();
            else
                finish.start();
        }
    }

    // Past the timer that saves.
    Timer {
        id: finish

        interval: 500
        onTriggered: {
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
