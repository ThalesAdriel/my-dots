pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "root:/config"
import "root:/components"

// macOS-style floating screenshot thumbnail stack in the bottom-right corner.
Scope {
    id: scope

    property var items: []
    property int _seq: 0
    property string openedOn: ""

    readonly property string style: Settings.screenshotStyle ? String(Settings.screenshotStyle) : "thumbnail"
    readonly property bool soundEnabled: Settings.screenshotSound !== undefined ? Boolean(Settings.screenshotSound) : true
    readonly property int durationSeconds: Math.max(3, Math.min(15, Settings.screenshotThumbnailSeconds !== undefined ? Settings.screenshotThumbnailSeconds : 5))
    readonly property int maxVisible: 4

    function playShutter(): void {
        if (!scope.soundEnabled)
            return;
        const shutterPath = Quickshell.shellPath("assets/sounds/screenshot-shutter.wav");
        Quickshell.execDetached([
            "sh", "-c",
            'f="$1"; [ -f "$f" ] || exit 0; if command -v pw-play >/dev/null 2>&1; then exec pw-play --volume 0.65 "$f"; elif command -v paplay >/dev/null 2>&1; then exec paplay "$f"; fi',
            "qsbar-shutter",
            shutterPath
        ]);
    }

    function normalizePath(raw: string): string {
        let s = (raw || "").trim();
        if (s.startsWith("file://"))
            s = s.slice(7);
        return s;
    }

    function basename(path: string): string {
        const idx = path.lastIndexOf("/");
        return idx >= 0 ? path.slice(idx + 1) : path;
    }

    function showPath(rawPath: string): void {
        const path = scope.normalizePath(rawPath);
        if (path === "")
            return;

        scope.playShutter();

        const filename = scope.basename(path);
        if (scope.style === "notification") {
            Quickshell.execDetached(["notify-send", "-a", "Screenshot", "-i", path, "Screenshot saved", filename]);
            return;
        }

        scope.openedOn = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        scope._seq += 1;
        const entry = {
            id: Date.now().toString(36) + "-" + scope._seq,
            path: path,
            url: "file://" + path,
            filename: filename
        };
        const next = scope.items.slice();
        next.push(entry);
        scope.items = next.length > scope.maxVisible ? next.slice(next.length - scope.maxVisible) : next;
    }

    function dismiss(id: string): void {
        const next = [];
        for (let i = 0; i < scope.items.length; i++) {
            if (scope.items[i] && scope.items[i].id !== id)
                next.push(scope.items[i]);
        }
        scope.items = next;
        if (next.length === 0)
            Qt.callLater(gc);
    }

    function dismissAll(): void {
        if (scope.items.length === 0)
            return;
        scope.items = [];
        Qt.callLater(gc);
    }

    function editInSatty(entry: var): void {
        if (!entry || !entry.path)
            return;
        Quickshell.execDetached([
            "satty",
            "--filename", entry.path,
            "--output-filename", entry.path,
            "--actions-on-enter", "save-to-clipboard",
            "--save-after-copy",
            "--copy-command", "wl-copy"
        ]);
        scope.dismiss(entry.id);
    }

    function copyText(entry: var): void {
        Quickshell.execDetached([Paths.home + "/.config/hypr/hyprland/scripts/screenshot_text.sh", entry.path]);
    }

    // Tiny pill in a corner of the picture, fading in on hover only.
    component CornerButton: Rectangle {
        id: corner

        required property string glyph
        property color hoverColor: Theme.accent
        property bool shown: false
        readonly property bool hovered: cornerMouse.containsMouse

        signal activated

        anchors.top: parent.top
        anchors.margins: 6
        width: 20
        height: 20
        radius: 10
        color: cornerMouse.containsPress ? Theme.fillPressed : (corner.hovered ? corner.hoverColor : Qt.rgba(0, 0, 0, 0.62))
        opacity: corner.shown ? 1.0 : 0.0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.durationFast
            }
        }

        IconText {
            anchors.centerIn: parent
            fillBarHeight: false
            text: corner.glyph
            color: Theme.textPrimary
            font.pixelSize: 9
        }

        MouseArea {
            id: cornerMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: corner.activated()
        }
    }

    IpcHandler {
        target: "screenshot"

        // Asked by hypr/hyprland/scripts/screenshot_text.sh.
        function languages(): string {
            return Settings.ocrLanguages.join("+");
        }

        function preview(path: string): void {
            scope.showPath(path);
        }

        function dismissAll(): void {
            scope.dismissAll();
        }
    }

    Loader {
        id: windowLoader

        active: scope.items.length > 0

        sourceComponent: Component {
            PanelWindow {
                id: window

                screen: {
                    for (const candidate of Quickshell.screens) {
                        if (candidate.name === scope.openedOn)
                            return candidate;
                    }
                    return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null;
                }

                anchors {
                    right: true
                    bottom: true
                }

                margins {
                    right: 18
                    bottom: 18
                }

                WlrLayershell.namespace: "qsbar"
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

                implicitWidth: 180
                implicitHeight: Math.max(116, scope.items.length * 104 + Math.max(0, scope.items.length - 1) * 10 + 12)
                exclusiveZone: -1
                color: "transparent"
                visible: true

                Column {
                    id: stackCol

                    width: 180
                    spacing: 10
                    padding: 6

                    move: Transition {
                        NumberAnimation {
                            properties: "y"
                            duration: Theme.durationBase
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.easingCurve
                        }
                    }

                    Repeater {
                        model: scope.items

                        delegate: Item {
                            id: card

                            required property var modelData
                            required property int index

                            property bool entered: false
                            property bool dismissing: false
                            property real swipeX: 0
                            property string gesture: "none"
                            property real startX: 0
                            property real startY: 0
                            readonly property bool hovered: cardMouse.containsMouse || readButton.hovered || closeButton.hovered

                            width: 168
                            height: 104

                            Component.onCompleted: enterTimer.restart()

                            function dismissAnimated(): void {
                                if (card.dismissing)
                                    return;
                                card.dismissing = true;
                                dismissTimer.restart();
                            }

                            Timer {
                                id: enterTimer

                                interval: 16
                                onTriggered: card.entered = true
                            }

                            Timer {
                                id: autoDismissTimer

                                interval: scope.durationSeconds * 1000
                                running: card.entered && !card.hovered && card.gesture === "none" && !card.dismissing
                                onTriggered: card.dismissAnimated()
                            }

                            Timer {
                                id: dismissTimer

                                interval: Theme.durationBase
                                onTriggered: scope.dismiss(card.modelData.id)
                            }

                            // Native Qt automatic drag-out to external apps (Mail, browsers, Nautilus, Shelf).
                            Item {
                                id: dragProxy

                                width: 1
                                height: 1
                                Drag.dragType: Drag.Automatic
                                Drag.supportedActions: Qt.CopyAction
                                Drag.active: false
                                Drag.mimeData: ({
                                    "text/uri-list": card.modelData.url + "\r\n",
                                    "text/plain": card.modelData.path
                                })
                            }

                            Item {
                                id: slideWrap

                                width: parent.width
                                height: parent.height
                                opacity: card.dismissing ? 0.0 : (card.entered ? Math.max(0.25, 1.0 - card.swipeX / 150) : 0.0)
                                scale: card.dismissing ? 0.92 : (card.entered ? 1.0 : 0.92)
                                x: card.dismissing ? 200 : (card.entered ? card.swipeX : 28)

                                Behavior on x {
                                    enabled: card.gesture !== "swipe"
                                    NumberAnimation {
                                        duration: Theme.durationBase
                                        easing.type: Easing.Bezier
                                        easing.bezierCurve: Theme.easingCurve
                                    }
                                }

                                Behavior on opacity {
                                    enabled: card.gesture !== "swipe"
                                    NumberAnimation {
                                        duration: Theme.durationBase
                                        easing.type: Easing.Bezier
                                        easing.bezierCurve: Theme.easingCurve
                                    }
                                }

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: Theme.durationBase
                                        easing.type: Easing.Bezier
                                        easing.bezierCurve: Theme.easingCurve
                                    }
                                }

                                // Soft outer shadow beneath the crisp macOS white photo frame.
                                Rectangle {
                                    x: -2
                                    y: 2
                                    width: parent.width + 4
                                    height: parent.height + 4
                                    radius: 8
                                    color: Qt.rgba(0, 0, 0, 0.34)
                                }

                                // Clean macOS-style white/off-white photo frame (3px border, 6px radius, pure image at rest).
                                Rectangle {
                                    id: frame

                                    anchors.fill: parent
                                    radius: 6
                                    color: "#f5f5f7"
                                    border.width: 1
                                    border.color: Qt.rgba(0, 0, 0, 0.14)
                                    clip: true

                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.margins: 3
                                        radius: 3
                                        color: "#111111"
                                        clip: true

                                        Image {
                                            anchors.fill: parent
                                            source: card.modelData.url
                                            fillMode: Image.PreserveAspectCrop
                                            asynchronous: true
                                            cache: false
                                            sourceSize: Qt.size(336, 208)
                                        }
                                    }

                                    MouseArea {
                                        id: cardMouse

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: card.gesture === "swipe" ? Qt.ClosedHandCursor : Qt.PointingHandCursor

                                        onPressed: mouse => {
                                            card.startX = mouse.x;
                                            card.startY = mouse.y;
                                            card.gesture = "none";
                                            card.swipeX = 0;
                                        }

                                        onPositionChanged: mouse => {
                                            if (!(mouse.buttons & Qt.LeftButton))
                                                return;
                                            const dx = mouse.x - card.startX;
                                            const dy = mouse.y - card.startY;
                                            if (card.gesture === "none" && Math.hypot(dx, dy) > 8) {
                                                if (dx > 0 && Math.abs(dx) >= Math.abs(dy) * 1.1) {
                                                    card.gesture = "swipe";
                                                } else {
                                                    card.gesture = "dragout";
                                                    dragProxy.Drag.active = true;
                                                    return;
                                                }
                                            }
                                            if (card.gesture === "swipe")
                                                card.swipeX = Math.max(0, dx);
                                        }

                                        onReleased: {
                                            const g = card.gesture;
                                            card.gesture = "none";
                                            dragProxy.Drag.active = false;
                                            if (g === "swipe") {
                                                if (card.swipeX > 55)
                                                    card.dismissAnimated();
                                                else
                                                    card.swipeX = 0;
                                            } else if (g === "none") {
                                                scope.editInSatty(card.modelData);
                                            }
                                        }

                                        onCanceled: {
                                            card.gesture = "none";
                                            dragProxy.Drag.active = false;
                                            card.swipeX = 0;
                                        }
                                    }

                                    CornerButton {
                                        id: readButton

                                        anchors.left: parent.left
                                        glyph: Glyphs.font
                                        shown: card.hovered
                                        onActivated: scope.copyText(card.modelData)
                                    }

                                    CornerButton {
                                        id: closeButton

                                        anchors.right: parent.right
                                        glyph: Glyphs.xmark
                                        hoverColor: Theme.urgent
                                        shown: card.hovered
                                        onActivated: card.dismissAnimated()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
