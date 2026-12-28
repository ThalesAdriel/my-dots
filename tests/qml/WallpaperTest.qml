import QtQuick
import Quickshell
import "root:/config"
import "root:/services"

// The desktop pictures as the bar leaves them: at login, with TEST_NEXT also changing them that many times, and with
// TEST_EVERY changing by themselves.
ShellRoot {
    id: root

    property int left: Number(Quickshell.env("TEST_NEXT") || 0)

    // What an earlier run saved is read after this opens.
    readonly property bool loaded: Settings.loaded
    onLoadedChanged: {
        Wallpaper.init();
        for (const [every, passed, name] of [[30, 29, "soon"], [30, 30, "on time"], [30, -5, "clock set back"], [180, 60, "not yet"]]) {
            // The last change first, as in setEvery, or it would be long overdue and change right here.
            Settings.wallpaperChangedAt = Date.now() - passed * 60000 + 1000;
            Settings.wallpaperEvery = every;
            console.log("DUE " + name + "=" + Wallpaper.isDue(new Date()));
        }
        Settings.wallpaperEvery = 1440;
        Settings.wallpaperChangedAt = new Date(2026, 5, 10, 0, 5).getTime();
        console.log("DUE same day=" + Wallpaper.isDue(new Date(2026, 5, 10, 23, 59)));
        console.log("DUE next day=" + Wallpaper.isDue(new Date(2026, 5, 11, 0, 0)));

        Settings.wallpaperShuffle = Quickshell.env("TEST_SHUFFLE") === "yes";
        Settings.wallpaperChangedAt = Date.now() - Number(Quickshell.env("TEST_PASSED") || 0) * 60000;
        Settings.wallpaperEvery = Number(Quickshell.env("TEST_EVERY") || 0);
        if (Quickshell.env("TEST_PLUG"))
            Quickshell.execDetached(["sh", "-c", "sleep 1; swaymsg create_output"]);
    }

    Timer {
        interval: 700
        running: root.left > 0
        repeat: true
        onTriggered: {
            root.left--;
            Wallpaper.advance();
        }
    }

    Timer {
        interval: Number(Quickshell.env("TEST_WAIT") || 2000)
        running: true
        onTriggered: {
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
