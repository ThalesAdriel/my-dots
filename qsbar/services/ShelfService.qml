pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/config"

Singleton {
    id: root

    readonly property bool enabled: Settings.shelfEnabled !== undefined ? Settings.shelfEnabled : true
    readonly property string position: Settings.shelfPosition === "left" ? "left" : "right"
    readonly property bool autoOpenOnDrag: Settings.shelfAutoOpenOnDrag !== undefined ? Settings.shelfAutoOpenOnDrag : true
    readonly property bool autoHideAfterDrop: Settings.shelfAutoHideAfterDrop !== undefined ? Settings.shelfAutoHideAfterDrop : false
    readonly property bool showOnHover: Settings.shelfShowOnHover !== undefined ? Boolean(Settings.shelfShowOnHover) : false
    readonly property int panelWidth: Math.max(220, Math.min(380, Settings.shelfWidth !== undefined ? Settings.shelfWidth : 280))
    readonly property int maxItems: Math.max(5, Math.min(30, Settings.shelfMaxItems !== undefined ? Settings.shelfMaxItems : 12))

    property bool open: false
    property alias items: adapter.items
    property string statusMessage: ""
    property int _seq: 0

    onMaxItemsChanged: {
        const current = Array.isArray(adapter.items) ? adapter.items : [];
        if (current.length > root.maxItems)
            adapter.items = current.slice(0, root.maxItems);
    }

    function openShelf(): void {
        root.open = true;
    }

    function closeShelf(): void {
        root.open = false;
    }

    function toggle(): void {
        root.open = !root.open;
    }

    function flashStatus(msg: string): void {
        root.statusMessage = msg;
        statusTimer.restart();
    }

    function nextId(): string {
        root._seq += 1;
        return Date.now().toString(36) + "-" + root._seq;
    }

    function isImagePath(path: string): bool {
        return /\.(png|jpe?g|webp|gif|bmp|svg|avif|ico)$/i.test(path || "");
    }

    function decodeFileUrl(raw: string): string {
        let s = (raw || "").trim();
        if (s.startsWith("file://"))
            s = s.slice(7);
        try {
            s = decodeURIComponent(s);
        } catch (e) {
            // Keep raw path if percent-encoding is malformed.
        }
        return s;
    }

    function basename(path: string): string {
        const clean = (path || "").replace(/\/+$/, "");
        const idx = clean.lastIndexOf("/");
        return idx >= 0 ? clean.slice(idx + 1) : clean;
    }

    function addItem(kind: string, title: string, content: string, preview: string, mime: string): void {
        if (!content || content.trim() === "")
            return;
        const entry = {
            id: root.nextId(),
            kind: kind,
            title: title || content.slice(0, 48),
            content: content,
            preview: preview || "",
            mime: mime || "",
            addedAt: Date.now()
        };
        const current = Array.isArray(adapter.items) ? adapter.items : [];
        const next = [entry];
        const limit = root.maxItems;
        for (let i = 0; i < current.length && next.length < limit; i++) {
            next.push(current[i]);
        }
        adapter.items = next;
    }

    function addUrl(rawUrl: string): void {
        const trimmed = (rawUrl || "").trim();
        if (trimmed === "" || trimmed.startsWith("#"))
            return;

        if (trimmed.startsWith("file://") || trimmed.startsWith("/")) {
            const path = root.decodeFileUrl(trimmed);
            const name = root.basename(path) || path;
            if (root.isImagePath(path)) {
                root.addItem("image", name, path, "file://" + path, "image/*");
            } else {
                root.addItem("file", name, path, path, "text/uri-list");
            }
            return;
        }

        if (/^https?:\/\//i.test(trimmed)) {
            const label = trimmed.replace(/^https?:\/\//i, "").replace(/\/$/, "");
            root.addItem("url", label.slice(0, 64), trimmed, trimmed, "text/uri-list");
            return;
        }

        root.addText(trimmed);
    }

    function addText(rawText: string): void {
        const text = (rawText || "").trim();
        if (text === "")
            return;

        if (text.indexOf("\n") === -1 && (/^https?:\/\//i.test(text) || text.startsWith("file://"))) {
            root.addUrl(text);
            return;
        }

        const firstLine = text.split(/\r?\n/)[0].trim();
        const title = firstLine.length > 48 ? firstLine.slice(0, 48) + "…" : (firstLine || "Text snippet");
        const snippet = text.replace(/\s+/g, " ").slice(0, 120);
        root.addItem("text", title, text, snippet, "text/plain");
    }

    function addDrop(drop: var): bool {
        if (!drop)
            return false;

        let added = 0;
        if (drop.hasUrls && drop.urls && drop.urls.length > 0) {
            for (let i = 0; i < drop.urls.length; i++) {
                root.addUrl(String(drop.urls[i]));
                added += 1;
            }
        } else if (drop.hasText && drop.text) {
            root.addText(String(drop.text));
            added += 1;
        } else if (drop.hasHtml && drop.html) {
            const stripped = String(drop.html).replace(/<[^>]*>/g, " ").replace(/\s+/g, " ").trim();
            if (stripped !== "") {
                root.addText(stripped);
                added += 1;
            }
        }

        if (added > 0) {
            root.flashStatus(added === 1 ? "Parked 1 item" : "Parked " + added + " items");
            if (root.autoHideAfterDrop)
                autoHideTimer.restart();
            return true;
        }
        return false;
    }

    function parkClipboard(): void {
        if (clipboardProcess.running)
            return;
        clipboardProcess.running = true;
    }

    function findItem(id: string): var {
        const list = Array.isArray(adapter.items) ? adapter.items : [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].id === id)
                return list[i];
        }
        return null;
    }

    function copyItem(id: string): void {
        const item = root.findItem(id);
        if (!item)
            return;

        if (item.kind === "image" && /\.png$/i.test(item.content)) {
            Quickshell.execDetached(["sh", "-c", 'wl-copy -t image/png < "$1"', "_", item.content]);
        } else if (item.kind === "file" || item.kind === "image") {
            Quickshell.execDetached(["sh", "-c", 'printf "file://%s\r\n" "$1" | wl-copy -t text/uri-list', "_", item.content]);
        } else {
            Quickshell.execDetached(["wl-copy", "--", item.content]);
        }
        root.flashStatus("Copied to clipboard");
    }

    function openItem(id: string): void {
        const item = root.findItem(id);
        if (!item)
            return;

        if (item.kind === "text") {
            root.copyItem(id);
            return;
        }
        Quickshell.execDetached(["xdg-open", item.content]);
    }

    function removeItem(id: string): void {
        const list = Array.isArray(adapter.items) ? adapter.items : [];
        const next = [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].id !== id)
                next.push(list[i]);
        }
        adapter.items = next;
    }

    function clearAll(): void {
        adapter.items = [];
        root.flashStatus("Shelf cleared");
    }

    Timer {
        id: statusTimer

        interval: 2200
        onTriggered: root.statusMessage = ""
    }

    Timer {
        id: autoHideTimer

        interval: 600
        onTriggered: root.closeShelf()
    }

    Process {
        id: clipboardProcess

        command: [
            "sh", "-c",
            "types=$(wl-paste --list-types 2>/dev/null || true)\n" +
            "if printf '%s\\n' \"$types\" | grep -qx 'text/uri-list'; then\n" +
            "  printf 'URIS\\n'\n" +
            "  wl-paste -t text/uri-list 2>/dev/null || true\n" +
            "elif printf '%s\\n' \"$types\" | grep -qx 'image/png'; then\n" +
            "  out=\"/tmp/qsbar-shelf-$(date +%s%N).png\"\n" +
            "  if wl-paste -t image/png > \"$out\" 2>/dev/null && [ -s \"$out\" ]; then\n" +
            "    printf 'IMAGE\\n%s\\n' \"$out\"\n" +
            "  else\n" +
            "    rm -f \"$out\"\n" +
            "  fi\n" +
            "else\n" +
            "  printf 'TEXT\\n'\n" +
            "  wl-paste --no-newline 2>/dev/null || true\n" +
            "fi"
        ]

        stdout: StdioCollector {
            onStreamFinished: {
                const raw = this.text || "";
                const nl = raw.indexOf("\n");
                if (nl === -1) {
                    root.flashStatus("Clipboard is empty");
                    return;
                }
                const mode = raw.slice(0, nl).trim();
                const body = raw.slice(nl + 1);

                if (mode === "URIS") {
                    const lines = body.split(/\r?\n/).map(l => l.trim()).filter(l => l !== "" && !l.startsWith("#"));
                    if (lines.length === 0) {
                        root.flashStatus("Clipboard is empty");
                        return;
                    }
                    for (let i = 0; i < lines.length; i++)
                        root.addUrl(lines[i]);
                    root.flashStatus(lines.length === 1 ? "Parked 1 file" : "Parked " + lines.length + " files");
                } else if (mode === "IMAGE") {
                    const imgPath = body.trim();
                    if (imgPath !== "") {
                        root.addUrl(imgPath);
                        root.flashStatus("Parked clipboard image");
                    } else {
                        root.flashStatus("Clipboard is empty");
                    }
                } else if (mode === "TEXT") {
                    if (body.trim() !== "") {
                        root.addText(body);
                        root.flashStatus("Parked clipboard text");
                    } else {
                        root.flashStatus("Clipboard is empty");
                    }
                }
            }
        }
    }

    FileView {
        id: fileView

        path: Quickshell.statePath("shelf.json")
        watchChanges: false

        onAdapterUpdated: writeTimer.restart()
        onLoadFailed: writeAdapter()

        JsonAdapter {
            id: adapter

            property var items: []
        }
    }

    Timer {
        id: writeTimer

        interval: 250
        onTriggered: fileView.writeAdapter()
    }
}
