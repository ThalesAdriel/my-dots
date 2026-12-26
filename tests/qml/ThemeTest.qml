import QtQuick
import Quickshell
import "root:/services"

// Picks light or dark like the Theme page does.
ShellRoot {
    Component.onCompleted: SystemTheme.refresh()

    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            if (!SystemTheme.loaded || SystemTheme.gtkThemes.length === 0)
                return;
            running = false;
            SystemTheme.set("color_scheme", Quickshell.env("TEST_SCHEME"));
            done.start();
        }
    }

    // Past the write of theme.lua.
    Timer {
        id: done

        interval: 500
        onTriggered: {
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
