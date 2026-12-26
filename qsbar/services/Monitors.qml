pragma Singleton

import QtQuick
import Quickshell
import "root:/config"

// Which of the connected monitors the bar and the Plank are on.
Singleton {
    id: root

    readonly property var bar: root.screensFor(Settings.barMonitor)
    readonly property var plank: root.screensFor(Settings.plankMonitor)

    // With the picked monitor unplugged another one takes its place, until it comes back.
    function screensFor(name: string): var {
        // Not on every monitor for a moment before the choice is known.
        if (!Settings.loaded)
            return [];

        const connected = Array.from(Quickshell.screens);
        if (name === "")
            return connected;
        const picked = connected.filter(screen => screen.name === name);
        return picked.length > 0 ? picked : connected.slice(0, 1);
    }

    // What Settings offers, with the picked monitor in the list even while it is unplugged.
    function choices(name: string): var {
        const names = Array.from(Quickshell.screens).map(screen => screen.name);
        const list = [{ value: "", label: "All" }].concat(names.map(connected => ({ value: connected, label: connected })));
        if (name !== "" && names.indexOf(name) === -1)
            list.push({ value: name, label: name + " (unplugged)" });
        return list;
    }
}
