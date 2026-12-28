import QtQuick
import Quickshell
import "root:/modules/settings"

// Tells how the Keyboard shortcuts page names each line of keybinds.lua and user.lua, and the ones the welcome teaches.
ShellRoot {
    KeybindsPage {
        id: page

        width: 600
    }

    WelcomePage {
        id: welcome

        width: 600
    }

    Timer {
        interval: 700
        running: true
        onTriggered: {
            for (const entry of page.entries)
                console.log("SHORTCUT " + entry.combo + "=" + entry.action);
            for (const entry of page.own.binds)
                console.log("YOURS " + entry.combo + "=" + entry.action);
            for (const entry of welcome.shortcuts)
                console.log("WELCOME " + entry.combo + "=" + entry.action);
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
