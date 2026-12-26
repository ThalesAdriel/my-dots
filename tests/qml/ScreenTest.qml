import QtQuick
import Quickshell
import "root:/modules/settings"

// Lists everything drawn on the preview of the lock screen in Settings, in the pixels of the screen. The test puts the real
// screens in its place too.
ShellRoot {
    id: root

    function hex(color: color): string {
        return [color.a, color.r, color.g, color.b].map(part => Math.round(part * 255).toString(16).padStart(2, "0")).join("");
    }

    function list(item: Item, screen: Item): void {
        if (!item.visible || item.opacity === 0)
            return;
        // A text field is as tall as its box, and the text in the middle of it.
        const height = item.echoMode !== undefined ? item.contentHeight : item.height;
        const box = item.mapToItem(screen, 0, (item.height - height) / 2, item.width, height);
        const place = [box.x, box.y, box.width, box.height].map(value => value.toFixed(2)).join(" ");
        if (item.font !== undefined && item.text)
            console.log("DRAWN " + place + " " + root.hex(item.color) + " " + item.font.family + " " + item.font.pixelSize + " " + item.text.replace(/\n/g, "/"));
        else if (item.radius !== undefined && item.gradient !== undefined && item.color.a > 0)
            console.log("DRAWN " + place + " " + root.hex(item.color) + " " + Math.round(item.radius));
        for (const child of item.children)
            root.list(child, screen);
    }

    FloatingWindow {
        id: window

        LockPreview {
            id: view

            width: window.screen.width
            height: window.screen.height
        }
    }

    Timer {
        interval: 1200
        running: true
        onTriggered: {
            const screen = view.canvas || view;
            root.list(screen, screen);
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
