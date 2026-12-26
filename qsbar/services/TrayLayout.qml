pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import "root:/config"

// The order of the tray icons, and which ones stay on the bar with the drawer closed.
Singleton {
    id: root

    readonly property var items: SystemTray.items ? SystemTray.items.values : []

    // One key per item, in the same order as the items.
    readonly property var keys: {
        const seen = {};
        return root.items.map(item => {
            // Electron calls every app chrome_status_icon_1, so those go by their name.
            const generic = /^chrome_status_icon_\d+$/.test(item.id);
            const name = (generic ? item.title || item.tooltipTitle : "") || item.id || item.title;
            seen[name] = (seen[name] || 0) + 1;
            return seen[name] > 1 ? name + "#" + seen[name] : name;
        });
    }

    // The keys on each side, in the order they are drawn. An app I never moved goes to the end of the drawer.
    readonly property var sections: {
        const order = Settings.trayOrder;
        // The engine's sort shuffles ties, so the ones without a place go by where they came in.
        const rank = key => {
            const at = order.indexOf(key);
            return at === -1 ? order.length + root.keys.indexOf(key) : at;
        };
        const sorted = root.keys.slice().sort((a, b) => rank(a) - rank(b));
        return {
            outside: sorted.filter(key => Settings.trayOutside.indexOf(key) !== -1),
            inside: sorted.filter(key => Settings.trayOutside.indexOf(key) === -1)
        };
    }

    function keyOf(item: var): string {
        return root.keys[root.items.indexOf(item)] || "";
    }

    // The sections as they would be with this key dropped there, without saving anything.
    function preview(key: string, outside: bool, index: int): var {
        const next = {
            outside: root.sections.outside.filter(other => other !== key),
            inside: root.sections.inside.filter(other => other !== key)
        };
        (outside ? next.outside : next.inside).splice(index, 0, key);
        return next;
    }

    function move(key: string, outside: bool, index: int): void {
        const next = root.preview(key, outside, index);
        const section = outside ? next.outside : next.inside;

        // Placed next to its new neighbour, so the apps that are closed right now keep their place.
        const order = Settings.trayOrder.concat(root.sections.outside, root.sections.inside).filter((other, at, all) => other !== key && all.indexOf(other) === at);
        const at = section.indexOf(key);
        if (at > 0)
            order.splice(order.indexOf(section[at - 1]) + 1, 0, key);
        else if (section.length > 1)
            order.splice(order.indexOf(section[1]), 0, key);
        else
            order.push(key);

        const kept = Settings.trayOutside.filter(other => other !== key);
        Settings.trayOutside = outside ? kept.concat([key]) : kept;
        Settings.trayOrder = order;
    }
}
