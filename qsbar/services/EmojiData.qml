pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property var categories: ["Recent", "Smileys", "Gestures", "Nature", "Food", "Travel", "Activities", "Objects", "Symbols", "Flags"]

    readonly property var categoryIcons: ({
        "Recent": "🕒",
        "Smileys": "😀",
        "Gestures": "👋",
        "Nature": "🌿",
        "Food": "🍕",
        "Travel": "✈️",
        "Activities": "🎮",
        "Objects": "💻",
        "Symbols": "✨",
        "Flags": "🏁"
    })

    property alias recent: adapter.recent
    property bool loaded: false
    property bool _requested: false
    property var items: []
    property var _byEmoji: ({})
    property var _byCategory: ({})

    function ensureLoaded(): void {
        if (root._requested)
            return;
        root._requested = true;
    }

    function unload(): void {
        if (!root._requested && !root.loaded)
            return;
        root._requested = false;
        root.loaded = false;
        root.items = [];
        root._byEmoji = ({});
        root._byCategory = ({});
        Qt.callLater(gc);
    }

    function _parseDataset(raw: string): void {
        if (!raw || raw.trim() === "")
            return;
        let parsed = [];
        try {
            parsed = JSON.parse(raw);
        } catch (err) {
            console.warn("qsbar: failed to parse emojis.json:", err);
            return;
        }
        if (!Array.isArray(parsed))
            return;

        const list = [];
        const byEmoji = {};
        const byCat = {};

        for (let i = 0; i < parsed.length; i++) {
            const row = parsed[i];
            if (!row || !row.e)
                continue;
            const sc = String(row.s || "").toLowerCase();
            const kw = String(row.k || "").toLowerCase();
            const cat = String(row.c || "Symbols");
            const entry = {
                emoji: row.e,
                shortcode: sc,
                keywords: kw,
                category: cat,
                _hay: sc + " " + kw + " " + cat.toLowerCase()
            };
            list.push(entry);
            byEmoji[entry.emoji] = entry;
            if (byCat[cat] === undefined)
                byCat[cat] = [];
            byCat[cat].push(entry);
        }

        root._byEmoji = byEmoji;
        root._byCategory = byCat;
        root.items = list;
        root.loaded = true;
    }

    function findByEmoji(emoji: string): var {
        const found = root._byEmoji[emoji];
        return found !== undefined ? found : null;
    }

    function recordRecent(emoji: string): void {
        if (!emoji)
            return;
        const current = Array.isArray(adapter.recent) ? adapter.recent : [];
        const next = [emoji];
        for (let i = 0; i < current.length; i++) {
            if (current[i] !== emoji && next.length < 24)
                next.push(current[i]);
        }
        adapter.recent = next;
    }

    function normalizeQuery(raw: string): string {
        let q = (raw || "").trim().toLowerCase();
        while (q.startsWith(":"))
            q = q.slice(1);
        while (q.endsWith(":"))
            q = q.slice(0, -1);
        return q.trim();
    }

    function search(query: string, category: string): var {
        if (!root.loaded)
            return [];

        const q = root.normalizeQuery(query);
        if (q === "") {
            if (category === "Recent") {
                const rec = Array.isArray(adapter.recent) ? adapter.recent : [];
                const out = [];
                for (let i = 0; i < rec.length; i++) {
                    const found = root.findByEmoji(rec[i]);
                    if (found)
                        out.push(found);
                }
                return out;
            }
            const bucket = root._byCategory[category];
            return bucket !== undefined ? bucket : [];
        }

        const exact = [];
        const prefix = [];
        const contains = [];
        const keywordMatch = [];
        const terms = q.indexOf(" ") !== -1 ? q.split(/\s+/).filter(t => t.length > 0) : null;
        const list = root.items;

        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            const sc = item.shortcode;

            if (item.emoji === q || sc === q) {
                exact.push(item);
            } else if (sc.startsWith(q)) {
                prefix.push(item);
            } else if (sc.indexOf(q) !== -1) {
                contains.push(item);
            } else if (terms === null) {
                if (item._hay.indexOf(q) !== -1)
                    keywordMatch.push(item);
            } else {
                const hay = item._hay;
                let allMatch = true;
                for (let j = 0; j < terms.length; j++) {
                    if (hay.indexOf(terms[j]) === -1) {
                        allMatch = false;
                        break;
                    }
                }
                if (allMatch)
                    keywordMatch.push(item);
            }
        }

        return exact.concat(prefix, contains, keywordMatch);
    }

    // Lazily loaded only when EmojiData.ensureLoaded() is called on first EmojiPicker open.
    FileView {
        id: datasetView

        path: root._requested ? Quickshell.shellPath("assets/emojis.json") : ""
        watchChanges: false

        onLoaded: root._parseDataset(datasetView.text())
    }

    FileView {
        id: fileView

        path: Quickshell.statePath("emoji-recent.json")
        watchChanges: false

        onAdapterUpdated: writeTimer.restart()
        onLoadFailed: writeAdapter()

        JsonAdapter {
            id: adapter

            property var recent: []
        }
    }

    Timer {
        id: writeTimer

        interval: 250
        onTriggered: fileView.writeAdapter()
    }
}
