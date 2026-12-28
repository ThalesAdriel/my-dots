import QtQuick
import Quickshell
import "root:/config"
import "root:/services"

// Opens Settings, as far as the updates are concerned, and says what there is to install.
ShellRoot {
    // What an earlier run saved is read after this opens.
    readonly property bool loaded: Settings.loaded
    onLoadedChanged: {
        Settings.updateCheck = Quickshell.env("TEST_CHECK") !== "no";
        Settings.updateCheckedAt = Date.now() - Number(Quickshell.env("TEST_HOURS")) * 3600000;
        Updates.opened();
    }

    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            if (!Settings.loaded || Updates.looking)
                return;
            console.log("UPDATES " + JSON.stringify({
                version: Updates.version,
                changes: Updates.changes.map(change => change.kind + "|" + change.text),
                problem: Object.keys(Updates.problems).find(key => Updates.problems[key] === Updates.problem) || Updates.problem,
                asked: Date.now() - Settings.updateCheckedAt < 60000
            }));
            if (Quickshell.env("TEST_INSTALL"))
                Updates.install();
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
