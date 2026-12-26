import QtQuick
import Quickshell
import "root:/config"
import "root:/services"
import "root:/modules/settings"

// Shows what the Wallpaper page says about a folder, then picks one with the folder button.
ShellRoot {
    id: root

    property int step: 0

    function find(item: var, test: var): var {
        if (test(item))
            return item;
        for (const child of item.children || []) {
            const found = root.find(child, test);
            if (found)
                return found;
        }
        return null;
    }

    Component.onCompleted: {
        if (Quickshell.env("TEST_FOLDER"))
            Settings.wallpaperFolder = Quickshell.env("TEST_FOLDER");
    }

    Item {
        WallpaperPage {
            id: page

            width: 600
        }
    }

    Timer {
        interval: 700
        running: true
        repeat: true
        onTriggered: {
            root.step++;
            if (root.step === 1) {
                const note = root.find(page, item => item.text !== undefined && String(item.text).indexOf(Wallpaper.folderProblem || "No images in ") === 0);
                console.log("IMAGES " + Wallpaper.images.join(","));
                console.log("NOTE " + (note && Wallpaper.images.length === 0 ? note.text : ""));
                root.find(page, item => item.glyph === Glyphs.folderOpen).activated();
                return;
            }
            const browser = root.find(page, item => item.effectiveNameFilters !== undefined);
            console.log("BROWSER " + (browser ? browser.current : "none"));
            if (browser)
                root.find(browser, item => item.label === "Use this folder").activated();
            console.log("SAVED " + Settings.wallpaperFolder);
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
