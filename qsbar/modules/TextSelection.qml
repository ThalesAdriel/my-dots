pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "root:/config"
import "root:/components"

// The text of a picture, selected with the mouse right where it is. Opened by hypr/hyprland/scripts/screenshot_text.sh, which then
// reads the picture and sends the words.
Scope {
    id: scope

    property string picture: ""
    property string openedOn: ""

    // Where on its monitor the picture came from. Without it the picture goes in the middle.
    property var place: null

    // In reading order, with their places as fractions of the picture.
    property var words: []
    property var lines: []

    // The words a drag started and ended on, which can be in any order.
    property int from: -1
    property int to: -1
    readonly property int first: Math.min(scope.from, scope.to)
    readonly property int last: Math.max(scope.from, scope.to)
    readonly property bool selected: scope.first >= 0

    // The accent, bright enough to be seen through over a dark window.
    readonly property color tint: Qt.hsva(Math.max(0, Theme.accent.hsvHue), Theme.accent.hsvSaturation, Math.max(0.9, Theme.accent.hsvValue), 1)

    function open(region: string, picture: string): void {
        scope.close();
        const [x, y, width, height] = region.split(/[, x]/).map(Number);
        const screen = Array.from(Quickshell.screens).find(screen => x >= screen.x && y >= screen.y && x + width <= screen.x + screen.width && y + height <= screen.y + screen.height);
        scope.place = screen ? Qt.rect(x - screen.x, y - screen.y, width, height) : null;
        scope.openedOn = screen ? screen.name : (Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "");
        scope.picture = picture;
    }

    function close(): void {
        if (scope.picture === "")
            return;
        scope.picture = "";
        scope.pick(-1, -1);
        scope.words = [];
        scope.lines = [];
        Qt.callLater(gc);
    }

    function read(table: string): void {
        const words = [];
        const lines = [];
        for (const row of table.split("\n")) {
            const cells = row.split("\t");
            if (cells.length < 6)
                continue;
            const [line, x, y, width, height] = cells.map(Number);
            const word = { line: line, x: x, y: y, right: x + width, bottom: y + height, text: cells[5] };
            const current = lines[lines.length - 1];
            if (current && words[current.last].line === word.line) {
                current.last = words.length;
                current.y = Math.min(current.y, word.y);
                current.bottom = Math.max(current.bottom, word.bottom);
            } else {
                lines.push({ first: words.length, last: words.length, y: word.y, bottom: word.bottom });
            }
            words.push(word);
        }
        scope.words = words;
        scope.lines = lines;
        if (words.length === 0)
            scope.close();
    }

    function pick(from: int, to: int): void {
        scope.from = from;
        scope.to = to;
    }

    function lineOf(word: int): var {
        return scope.lines.find(line => word <= line.last);
    }

    function closest(items: var, away: var): var {
        return items.reduce((best, item) => away(item) < away(best) ? item : best);
    }

    // The word under a point, or else the closest one in the closest line.
    function wordAt(x: real, y: real): int {
        const line = scope.closest(scope.lines, line => Math.max(line.y - y, y - line.bottom, 0));
        return scope.words.indexOf(scope.closest(scope.words.slice(line.first, line.last + 1), word => Math.max(word.x - x, x - word.right, 0)));
    }

    function textOf(first: int, last: int): string {
        let text = "";
        for (let i = first; i <= last; i++) {
            const word = scope.words[i];
            const breaks = i > first ? word.line - scope.words[i - 1].line : 0;
            text += "\n".repeat(breaks) + (i === first || breaks > 0 ? word.text.trim() : word.text);
        }
        return text;
    }

    function copy(first: int, last: int): void {
        Quickshell.execDetached([Paths.home + "/.config/hypr/hyprland/scripts/screenshot_text.sh", "--copy", scope.textOf(first, last)]);
        scope.close();
    }

    function copyAll(): void {
        if (scope.words.length > 0)
            scope.copy(0, scope.words.length - 1);
    }

    function copySelected(): void {
        if (scope.selected)
            scope.copy(scope.first, scope.last);
        else
            scope.copyAll();
    }

    function describe(): string {
        if (scope.words.length === 0)
            return "Reading…";
        const text = scope.selected ? scope.textOf(scope.first, scope.last) : scope.textOf(0, scope.words.length - 1);
        const lines = text.split("\n").filter(line => line !== "").length;
        const characters = text.replace(/\n/g, "").length;
        return lines + (lines === 1 ? " line · " : " lines · ") + characters + (characters === 1 ? " character" : " characters") + (scope.selected ? " selected" : "");
    }

    IpcHandler {
        target: "text"

        // Clears the screen for a new picture, and answers with the languages to read it in.
        function begin(): string {
            scope.close();
            return Settings.ocrLanguages.join("+");
        }

        function open(region: string, picture: string): void {
            scope.open(region, picture);
        }

        // Late for a picture that was already closed.
        function words(picture: string, table: string): void {
            if (picture !== scope.picture)
                return;
            file.path = table;
            scope.read(table === "" ? "" : file.text());
        }
    }

    // The script deletes it as soon as it has its answer.
    FileView {
        id: file

        blockAllReads: true
    }

    Loader {
        active: scope.picture !== ""

        sourceComponent: PanelWindow {
            id: window

            screen: {
                for (const candidate of Quickshell.screens) {
                    if (candidate.name === scope.openedOn)
                        return candidate;
                }
                return null;
            }

            // The one without an animation, for the picture to be over the real thing from the start.
            WlrLayershell.namespace: "qsbar-panel"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            exclusiveZone: -1
            color: Qt.rgba(0, 0, 0, 0.6)

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Item {
                anchors.fill: parent
                focus: true

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape)
                        scope.close();
                    else if (event.matches(StandardKey.SelectAll))
                        scope.pick(scope.words.length > 0 ? 0 : -1, scope.words.length - 1);
                    else if (event.matches(StandardKey.Copy) || event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                        scope.copySelected();
                    else
                        return;
                    event.accepted = true;
                }

                Image {
                    id: shot

                    // Room for the buttons under it.
                    readonly property real naturalWidth: implicitWidth / window.devicePixelRatio
                    readonly property real naturalHeight: implicitHeight / window.devicePixelRatio
                    readonly property real fit: Math.min(1, (window.width - 120) / naturalWidth, (window.height - 160) / naturalHeight)

                    x: scope.place ? scope.place.x : Math.round((window.width - width) / 2)
                    y: scope.place ? scope.place.y : Math.round((window.height - height) / 2)
                    width: scope.place ? scope.place.width : naturalWidth * fit
                    height: scope.place ? scope.place.height : naturalHeight * fit
                    source: "file://" + scope.picture
                    cache: false

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -1
                        color: "transparent"
                        border.width: 1
                        border.color: scope.tint
                    }

                    // What was found.
                    Repeater {
                        model: scope.words

                        Rectangle {
                            required property var modelData

                            x: modelData.x * shot.width - 1
                            y: modelData.y * shot.height - 1
                            width: (modelData.right - modelData.x) * shot.width + 2
                            height: (modelData.bottom - modelData.y) * shot.height + 2
                            radius: 2
                            color: Qt.alpha(scope.tint, 0.16)
                        }
                    }

                    // What is selected, in one piece for each line.
                    Repeater {
                        model: scope.lines

                        Rectangle {
                            id: mark

                            required property var modelData
                            readonly property int first: Math.max(mark.modelData.first, scope.first)
                            readonly property int last: Math.min(mark.modelData.last, scope.last)
                            readonly property var ends: mark.visible ? [scope.words[mark.first], scope.words[mark.last]] : []
                            readonly property real start: Math.min(...mark.ends.map(word => word.x))

                            visible: scope.selected && mark.first <= mark.last
                            x: mark.start * shot.width - 2
                            y: mark.modelData.y * shot.height - 2
                            width: (Math.max(...mark.ends.map(word => word.right)) - mark.start) * shot.width + 4
                            height: (mark.modelData.bottom - mark.modelData.y) * shot.height + 4
                            radius: 3
                            color: Qt.alpha(scope.tint, 0.4)
                        }
                    }
                }

                MouseArea {
                    id: pointer

                    property int start: -1
                    property int clicks: 0
                    property bool dragging: false
                    property point pressedAt

                    function wordAt(mouse: var): int {
                        return scope.wordAt((mouse.x - shot.x) / shot.width, (mouse.y - shot.y) / shot.height);
                    }

                    function isOver(mouse: var, word: var): bool {
                        const x = mouse.x - shot.x;
                        const y = mouse.y - shot.y;
                        return x > word.x * shot.width - 4 && x < word.right * shot.width + 4 && y > word.y * shot.height - 4 && y < word.bottom * shot.height + 4;
                    }

                    anchors.fill: parent
                    cursorShape: scope.words.length > 0 ? Qt.IBeamCursor : Qt.ArrowCursor

                    onPressed: mouse => {
                        pointer.dragging = false;
                        pointer.pressedAt = Qt.point(mouse.x, mouse.y);
                        if (scope.words.length === 0)
                            return;
                        const word = pointer.wordAt(mouse);
                        pointer.clicks = again.running && word === pointer.start ? pointer.clicks + 1 : 1;
                        pointer.start = word;
                        again.restart();
                        if (!pointer.isOver(mouse, scope.words[word]))
                            scope.pick(-1, -1);
                        else if (pointer.clicks === 3)
                            scope.pick(scope.lineOf(word).first, scope.lineOf(word).last);
                        else
                            scope.pick(word, word);
                    }

                    onPositionChanged: mouse => {
                        pointer.dragging = pointer.dragging || Math.hypot(mouse.x - pointer.pressedAt.x, mouse.y - pointer.pressedAt.y) > 4;
                        if (pointer.dragging && scope.words.length > 0)
                            scope.pick(pointer.start, pointer.wordAt(mouse));
                    }

                    // A drag can start or end outside, but a click there closes.
                    onClicked: mouse => {
                        if (!pointer.dragging && !shot.contains(pointer.mapToItem(shot, mouse.x, mouse.y)))
                            scope.close();
                    }

                    Timer {
                        id: again

                        interval: Application.styleHints.mouseDoubleClickInterval
                    }
                }

                // Under the picture, or over it when there is no room, or inside when there is none there either.
                Rectangle {
                    id: pill

                    readonly property real under: shot.y + shot.height + 10
                    readonly property real over: shot.y - height - 10

                    x: Math.max(10, Math.min(window.width - width - 10, shot.x + shot.width - width))
                    y: pill.under + height + 10 <= window.height ? pill.under : pill.over >= 10 ? pill.over : window.height - height - 20
                    width: row.width + 16
                    height: row.height + 12
                    radius: Theme.cardRadius
                    color: Theme.solidBackground
                    border.width: 1
                    border.color: Theme.cardBorder

                    // Keeps the clicks between the buttons.
                    MouseArea {
                        anchors.fill: parent
                    }

                    Row {
                        id: row

                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            height: parent.height
                            leftPadding: 4
                            rightPadding: 6
                            verticalAlignment: Text.AlignVCenter
                            text: scope.describe()
                            color: Theme.textSecondary
                            font.family: Theme.sansFamily
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        PanelButton {
                            label: "Copy"
                            available: scope.selected
                            accented: true
                            onActivated: scope.copySelected()
                        }

                        PanelButton {
                            label: "Copy all"
                            available: scope.words.length > 0
                            onActivated: scope.copyAll()
                        }

                        PanelButton {
                            glyph: Glyphs.xmark
                            onActivated: scope.close()
                        }
                    }
                }
            }
        }
    }
}
