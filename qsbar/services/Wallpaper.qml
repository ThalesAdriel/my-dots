pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/config"

// The desktop wallpaper, through awww.
Singleton {
    id: root

    readonly property string folder: Paths.expand(Settings.wallpaperFolder)

    // Why the folder cannot be listed, empty while it can.
    property string folderProblem: ""

    // Every image directly in the folder, as absolute paths.
    property var images: []

    // A small copy of each picture, saved the first time a grid decodes it.
    readonly property string thumbDir: Quickshell.cachePath("thumbnails")

    // Picture path to the name its thumbnail has or will have, and the names already on disk.
    property var thumbNames: ({})
    property var thumbsOnDisk: ({})
    property var pendingThumbs: ({})
    property var thumbQueue: []
    property bool thumbGrabbing: false

    // Cooldown state so opening multiple Settings pages doesn't re-run `find` + md5 repeatedly.
    property double lastScanMs: 0
    property string lastScannedFolder: ""

    // The listing of what is already in the cache, then the pictures with what their thumbnails are named after.
    readonly property string scanScript: `mkdir -p "$2" && find "$2" -maxdepth 1 -name "*.jpg" -printf "t %f\\n"
if [ ! -d "$1" ]; then echo "e does not exist"; exit; fi
if [ ! -r "$1" ] || [ ! -x "$1" ]; then echo "e cannot be opened"; exit; fi
find -L "$1" -maxdepth 1 -type f \\( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" -o -iname "*.gif" \\) -printf "i %T@ %s %p\\n"`

    function thumbnail(path: string): string {
        const name = root.thumbNames[path];
        return name !== undefined && root.thumbsOnDisk[name] ? root.fileUrl(root.thumbDir + "/" + name) : "";
    }

    // A tile hands over the picture it has just decoded, and what it drew is saved as the thumbnail.
    // Serialized through a queue (1 GPU FBO readback at a time) to avoid VRAM/RAM spikes on uncached folders.
    function keep(path: string, item: Item): void {
        const name = root.thumbNames[path];
        if (name === undefined || root.thumbsOnDisk[name] || root.pendingThumbs[name])
            return;

        root.pendingThumbs[name] = true;
        root.thumbQueue.push({
            name: name,
            item: item
        });
        root.pumpThumbQueue();
    }

    function pumpThumbQueue(): void {
        if (root.thumbGrabbing)
            return;

        while (root.thumbQueue.length > 0) {
            const entry = root.thumbQueue.shift();
            if (!entry || root.thumbsOnDisk[entry.name]) {
                if (entry)
                    delete root.pendingThumbs[entry.name];
                continue;
            }

            const target = entry.item;
            if (!target || target.width <= 0 || target.height <= 0 || (target.Window && target.Window.window === null)) {
                delete root.pendingThumbs[entry.name];
                continue;
            }

            root.thumbGrabbing = true;
            const ok = target.grabToImage(result => {
                if (result && result.saveToFile(root.thumbDir + "/" + entry.name))
                    root.thumbsOnDisk[entry.name] = true;
                delete root.pendingThumbs[entry.name];
                root.thumbGrabbing = false;
                Qt.callLater(root.pumpThumbQueue);
            }, Qt.size(256, Math.max(1, Math.round(256 * target.height / target.width))));

            if (!ok) {
                delete root.pendingThumbs[entry.name];
                root.thumbGrabbing = false;
                continue;
            }
            return;
        }
    }

    // Output name to the image it is showing, as awww reports it.
    property var current: ({})

    // Every output awww is drawing on, whether or not it has an image yet.
    property var outputs: []

    // What the first output is showing.
    readonly property string shown: (root.outputs.length > 0 && root.current[root.outputs[0]]) || ""

    property bool available: true
    property string lastError: ""

    readonly property var transitions: [
        {
            value: "none",
            label: "None"
        },
        {
            value: "fade",
            label: "Fade"
        },
        {
            value: "wipe",
            label: "Wipe"
        },
        {
            value: "grow",
            label: "Grow"
        },
        {
            value: "outer",
            label: "Outer"
        },
        {
            value: "wave",
            label: "Wave"
        },
        {
            value: "random",
            label: "Random"
        }
    ]

    // Each segment escaped on its own.
    function fileUrl(path: string): string {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    function refuseFolder(): void {
        scanProcess.running = false;
        root.images = [];
        root.folderProblem = root.folder === "" ? "No folder set." : root.folder + " is not a full path. Start it with / or ~.";
    }

    // Only an absolute folder reaches find.
    function scan(): void {
        if (!root.folder.startsWith("/")) {
            root.refuseFolder();
            return;
        }

        // Three pages ask as they are built, and a search builds all three at once.
        if (scanProcess.running && scanProcess.folder === root.folder)
            return;

        // Skip redundant scans within 30s for the same folder when we already have results.
        if (root.images.length > 0 && root.lastScannedFolder === root.folder && (Date.now() - root.lastScanMs) < 30000)
            return;

        root.runScan();
    }

    // Explicit user-triggered rescan that bypasses the cooldown.
    function rescan(): void {
        if (!root.folder.startsWith("/")) {
            root.refuseFolder();
            return;
        }
        root.runScan();
    }

    function runScan(): void {
        scanProcess.running = false;
        scanProcess.folder = root.folder;
        scanProcess.command = ["sh", "-c", root.scanScript, "qsbar-wallpapers", root.folder, root.thumbDir];
        scanProcess.running = true;
    }

    function refresh(): void {
        if (!queryProcess.running)
            queryProcess.running = true;
    }

    // "DP-1: 1920x1080, scale: 1, currently displaying: image: /path/to/w.jpg", one line per output.
    function parse(text: string): void {
        const shown = {};
        const names = [];
        for (const line of text.split("\n")) {
            const output = line.match(/(?:^|\s)([^\s:]+): \d+x\d+/);
            if (!output)
                continue;
            names.push(output[1]);

            const image = line.match(/currently displaying: image: (.+)$/);
            if (image)
                shown[output[1]] = image[1].trim();
        }

        root.outputs = names.sort();
        root.current = shown;
        root.available = true;
    }

    // Only so that the bar builds this at the start, for the screens without a picture and the change by itself.
    function init(): void {
    }

    // The names of the screens that were here the last time one came or went.
    property var known: []

    // A screen that awww has nothing for stays black, on the first login or when a new one is plugged in.
    function fill(): void {
        if (!Settings.loaded)
            return;
        const names = Quickshell.screens.map(screen => screen.name);
        const fresh = names.filter(name => root.known.indexOf(name) === -1);
        root.known = names;
        if (fresh.length > 0)
            Quickshell.execDetached(["sh", "-c", root.fillScript, "qsbar-fill-wallpaper", root.folder, Settings.wallpaperResize].concat(fresh));
    }

    // What another screen is showing, or else the first picture of the folder. awww brings back by itself what a screen
    // had before, which takes it a moment, and may not be up yet at login.
    readonly property string fillScript: `folder=$1 resize=$2
shift 2
for try in 1 2 3 4 5 6 7 8 9 10; do
    shown=$(awww query 2>/dev/null) || shown=""
    black="" waiting=no
    for output; do
        case $(printf "%s\n" "$shown" | grep -E "(^|[[:space:]])$output: [0-9]+x") in
            *"color: 000000"*)
                black="$black,$output"
                [ -z "$(find "\${XDG_CACHE_HOME:-$HOME/.cache}/awww" -type f -name "$output" 2>/dev/null)" ] || waiting=yes
                ;;
            "") waiting=yes ;;
        esac
    done
    [ "$waiting" = yes ] || break
    sleep 0.5
done
[ -n "$black" ] || exit 0
picture=$(printf "%s\n" "$shown" | sed -n "s/.*displaying: image: //p" | head -n 1)
[ -n "$picture" ] || picture=$(find -L "$folder" -maxdepth 1 -type f \\( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \\) | sort -f | head -n 1)
[ -z "$picture" ] || exec awww img "$picture" --outputs "\${black#,}" --resize "$resize" --transition-type none`

    // Waiting for the listing of the folder and for what is on each screen, to go on to the next picture.
    property bool advancing: false

    function setEvery(minutes: int): void {
        Settings.wallpaperChangedAt = Date.now();
        Settings.wallpaperEvery = minutes;
    }

    // The clock ticks a moment after the minute, which would add one to each wait.
    function isDue(now: date): bool {
        const since = now.getTime() - Settings.wallpaperChangedAt;
        if (Settings.wallpaperEvery === 1440)
            return now.toDateString() !== new Date(Settings.wallpaperChangedAt).toDateString();
        return since < 0 || since >= Settings.wallpaperEvery * 60000 - 30000;
    }

    function advance(): void {
        Settings.wallpaperChangedAt = Date.now();
        root.advancing = root.folder.startsWith("/");
        root.rescan();
    }

    // The one after it in the folder, or any other one. The first one after a picture from somewhere else.
    function after(path: string, images: var): string {
        if (!Settings.wallpaperShuffle)
            return images[(images.indexOf(path) + 1) % images.length];
        const others = images.filter(image => image !== path);
        return others.length > 0 ? others[Math.floor(Math.random() * others.length)] : path;
    }

    // Screens with the same picture stay with the same one. A GIF never comes up by itself, as it draws all the time.
    function step(): void {
        root.advancing = false;
        const images = root.images.filter(path => !path.toLowerCase().endsWith(".gif"));
        if (images.length === 0)
            return;
        const byPath = {};
        for (const name of root.outputs) {
            const path = root.current[name] || "";
            byPath[path] = (byPath[path] || []).concat([name]);
        }
        for (const path of Object.keys(byPath))
            root.apply(root.after(path, images), byPath[path].join(","));
    }

    Component.onCompleted: root.fill()

    Connections {
        target: Settings

        function onLoadedChanged(): void {
            root.fill();
        }
    }

    Connections {
        target: Quickshell

        function onScreensChanged(): void {
            root.fill();
        }
    }

    SystemClock {
        id: clock

        enabled: Settings.loaded && Settings.wallpaperEvery > 0
        precision: SystemClock.Minutes
        onDateChanged: {
            if (clock.enabled && root.isDue(clock.date))
                root.advance();
        }
    }

    // awww calls waiting their turn.
    property var queue: []

    // An empty output means every one of them; several can be named with commas.
    function apply(path: string, output: string): void {
        // awww animates at 30 fps unless told otherwise, which steps visibly on a high refresh panel.
        const command = ["awww", "img", path, "--resize", Settings.wallpaperResize, "--transition-type", Settings.wallpaperTransition, "--transition-duration", Settings.wallpaperTransitionSeconds.toFixed(1), "--transition-fps", "60"];
        if (output !== "")
            command.push("--outputs", output);

        // Drawn as chosen straight away rather than after the transition and a query.
        const next = Object.assign({}, root.current);
        for (const name of (output !== "" ? output.split(",") : root.outputs))
            next[name] = path;
        root.current = next;

        root.lastError = "";
        root.queue = root.queue.concat([command]);
        root.pump();
    }

    // Everything on screen drawn again, for a setting like the scaling that only shows once awww redraws.
    function reapply(): void {
        const byPath = {};
        for (const name of root.outputs) {
            const path = root.current[name];
            if (path !== undefined)
                byPath[path] = (byPath[path] || []).concat([name]);
        }
        for (const path of Object.keys(byPath))
            root.apply(path, byPath[path].join(","));
    }

    function pump(): void {
        if (applyProcess.running || root.queue.length === 0)
            return;
        applyProcess.command = root.queue[0];
        root.queue = root.queue.slice(1);
        applyProcess.running = true;
    }

    onFolderChanged: {
        root.thumbQueue = [];
        root.pendingThumbs = ({});
        root.lastScanMs = 0;
        root.scan();
    }

    // One level deep; WallpaperGrid virtualizes the list with a GridView so large folders stay low-RAM.
    Process {
        id: scanProcess

        // The folder this run is listing.
        property string folder: ""

        stdout: StdioCollector {
            onStreamFinished: {
                const images = [];
                const names = {};
                const rawOnDisk = {};
                let problem = "";
                for (const line of this.text.split("\n")) {
                    if (line.startsWith("t ")) {
                        rawOnDisk[line.slice(2)] = true;
                    } else if (line.startsWith("e ")) {
                        problem = scanProcess.folder + " " + line.slice(2) + ".";
                    } else if (line.startsWith("i ")) {
                        // "i <mtime> <size> <path>", and the path may have spaces of its own.
                        const path = line.split(" ").slice(3).join(" ");
                        images.push(path);
                        names[path] = Qt.md5(line) + ".jpg";
                    }
                }

                // Retain only thumbnail entries belonging to current images in memory.
                const onDisk = {};
                for (let i = 0; i < images.length; i++) {
                    const thumb = names[images[i]];
                    if (rawOnDisk[thumb])
                        onDisk[thumb] = true;
                }

                root.thumbNames = names;
                root.thumbsOnDisk = onDisk;
                root.lastScanMs = Date.now();
                root.lastScannedFolder = scanProcess.folder;
                root.folderProblem = problem;

                // Every page that shows a grid scans as it opens.
                images.sort();
                if (images.join("\n") !== root.images.join("\n"))
                    root.images = images;

                if (root.advancing)
                    root.refresh();
            }
        }
    }

    Process {
        id: queryProcess

        command: ["awww", "query"]

        stdout: StdioCollector {
            onStreamFinished: {
                root.parse(this.text);
                if (root.advancing)
                    root.step();
            }
        }

        onExited: exitCode => {
            if (exitCode !== 0) {
                root.available = false;
                root.current = ({});
                root.outputs = [];
            }
        }
    }

    Process {
        id: applyProcess

        stderr: StdioCollector {
            onStreamFinished: {
                const message = this.text.trim();
                if (message !== "")
                    root.lastError = message.split("\n")[0];
            }
        }

        // The next in line, or once the line is empty a read back of what awww actually took.
        onExited: Qt.callLater(() => root.queue.length > 0 ? root.pump() : root.refresh())
    }
}
