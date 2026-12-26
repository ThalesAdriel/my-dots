pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "root:/config"

Singleton {
    id: root

    readonly property bool enabled: Settings.shelfEnabled !== undefined ? Settings.shelfEnabled : true
    readonly property bool autoOpenOnDrag: Settings.shelfAutoOpenOnDrag !== undefined ? Settings.shelfAutoOpenOnDrag : true
    readonly property bool autoHideAfterDrop: Settings.shelfAutoHideAfterDrop !== undefined ? Settings.shelfAutoHideAfterDrop : false
    readonly property bool showOnHover: Settings.shelfShowOnHover !== undefined ? Boolean(Settings.shelfShowOnHover) : false
    readonly property int maxItems: Math.max(5, Math.min(30, Settings.shelfMaxItems !== undefined ? Settings.shelfMaxItems : 12))

    property bool open: false

    // Brought down by the pointer or by a drag, so it leaves with them.
    property bool brief: false

    // Something is on its way from the shelf to another window.
    property bool carrying: false

    // The bar it hangs from: the one asked for, or any other when that monitor has none.
    property string asked: ""
    readonly property string monitor: {
        const names = Monitors.bar.map(screen => screen.name);
        return names.indexOf(root.asked) !== -1 ? root.asked : names[0] || "";
    }

    property alias items: adapter.items
    property string statusMessage: ""
    property int _seq: 0

    onMaxItemsChanged: {
        const current = Array.isArray(adapter.items) ? adapter.items : [];
        if (current.length > root.maxItems)
            adapter.items = current.slice(0, root.maxItems);
    }

    // Under the bar of a monitor, or of the one in use with "", until it is closed.
    function openShelf(monitor: string): void {
        root.asked = monitor || (Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "");
        root.brief = false;
        root.open = true;
    }

    // Only for as long as the pointer or a drag stays there.
    function peek(monitor: string): void {
        if (root.open)
            return;
        root.asked = monitor;
        root.brief = true;
        root.open = true;
    }

    function closeShelf(): void {
        root.open = false;
    }

    function toggle(): void {
        if (root.open)
            root.closeShelf();
        else
            root.openShelf("");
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
        if (drop.hasUrls) {
            // The list comes empty with no desktop portal running, and the text has the same paths.
            const urls = drop.urls.length > 0 ? drop.urls.map(String) : (drop.text || "").split(/\r?\n/);
            for (const url of urls.filter(line => line !== "" && !line.startsWith("#"))) {
                root.addUrl(url);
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
            root.brief = false;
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
        if (next.length === 0)
            root.closeShelf();
    }

    function clearAll(): void {
        adapter.items = [];
        root.closeShelf();
    }

    IpcHandler {
        target: "shelf"

        function toggle(): void {
            root.toggle();
        }

        function open(): void {
            root.openShelf("");
        }

        function close(): void {
            root.closeShelf();
        }

        function parkClipboard(): void {
            root.openShelf("");
            root.parkClipboard();
        }

        function clear(): void {
            root.clearAll();
        }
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
