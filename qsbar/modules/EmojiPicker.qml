pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "root:/config"
import "root:/components"
import "root:/services"

Scope {
    id: scope

    property bool open: false
    property string openedOn: ""
    property string searchText: ""
    property string activeCategory: "Smileys"
    property int selectedIndex: 0
    property int hoveredIndex: -1

    readonly property var filteredItems: (scope.open && EmojiData.loaded) ? EmojiData.search(scope.searchText, scope.activeCategory) : []
    readonly property int columns: 8

    readonly property var activeEntry: {
        const list = scope.filteredItems;
        if (list.length === 0)
            return null;
        if (scope.hoveredIndex >= 0 && scope.hoveredIndex < list.length)
            return list[scope.hoveredIndex];
        if (scope.selectedIndex >= 0 && scope.selectedIndex < list.length)
            return list[scope.selectedIndex];
        return list[0];
    }

    function openPicker(): void {
        unloadTimer.stop();
        EmojiData.ensureLoaded();
        scope.openedOn = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
        scope.searchText = "";
        scope.activeCategory = EmojiData.recent && EmojiData.recent.length > 0 ? "Recent" : "Smileys";
        scope.selectedIndex = 0;
        scope.hoveredIndex = -1;
        scope.open = true;
        UiState.keyboardCapture = true;
        focusTimer.restart();
    }

    function closePicker(): void {
        if (!scope.open)
            return;
        scope.open = false;
        UiState.keyboardCapture = false;
        scope.searchText = "";
        scope.hoveredIndex = -1;
        unloadTimer.restart();
        Qt.callLater(gc);
    }

    function togglePicker(): void {
        if (scope.open)
            scope.closePicker();
        else
            scope.openPicker();
    }

    function selectCategory(name: string): void {
        scope.activeCategory = name;
        scope.selectedIndex = 0;
        scope.hoveredIndex = -1;
        if (windowLoader.item)
            windowLoader.item.resetScroll();
    }

    function stepCategory(delta: int): void {
        const cats = EmojiData.categories;
        const idx = Math.max(cats.indexOf(scope.activeCategory), 0);
        scope.selectCategory(cats[(idx + delta + cats.length) % cats.length]);
    }

    function moveSelection(delta: int): void {
        const count = scope.filteredItems.length;
        if (count === 0)
            return;
        const next = Math.max(0, Math.min(count - 1, scope.selectedIndex + delta));
        scope.selectedIndex = next;
        scope.hoveredIndex = -1;
        if (windowLoader.item)
            windowLoader.item.scrollToIndex(next);
    }

    function pickEntry(entry: var): void {
        if (!entry || !entry.emoji)
            return;
        Quickshell.execDetached(["wl-copy", "--", entry.emoji]);
        EmojiData.recordRecent(entry.emoji);
        scope.closePicker();
    }

    function pickSelected(): void {
        const list = scope.filteredItems;
        if (list.length === 0)
            return;
        const idx = Math.max(0, Math.min(list.length - 1, scope.selectedIndex));
        scope.pickEntry(list[idx]);
    }

    onFilteredItemsChanged: {
        scope.selectedIndex = 0;
        scope.hoveredIndex = -1;
    }

    Timer {
        id: focusTimer

        interval: 20
        onTriggered: {
            if (scope.open && windowLoader.item)
                windowLoader.item.focusSearch();
        }
    }

    Timer {
        id: unloadTimer

        interval: 30000
        onTriggered: {
            if (!scope.open)
                EmojiData.unload();
        }
    }

    GlobalShortcut {
        appid: "qsbar"
        name: "emoji"
        onPressed: scope.togglePicker()
    }

    IpcHandler {
        target: "emoji"

        function toggle(): void {
            scope.togglePicker();
        }

        function open(): void {
            scope.openPicker();
        }

        function close(): void {
            scope.closePicker();
        }
    }

    Loader {
        id: windowLoader

        active: scope.open

        onLoaded: {
            if (scope.open && item)
                item.focusSearch();
        }

        sourceComponent: Component {
            PanelWindow {
                id: window

                function focusSearch(): void {
                    searchInput.forceActiveFocus();
                }

                function resetScroll(): void {
                    emojiGrid.contentY = 0;
                }

                function scrollToIndex(idx: int): void {
                    emojiGrid.positionViewAtIndex(idx, GridView.Contain);
                }

                screen: {
                    for (const candidate of Quickshell.screens) {
                        if (candidate.name === scope.openedOn)
                            return candidate;
                    }
                    return null;
                }

                WlrLayershell.namespace: Theme.panelLayerNamespace
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

                implicitWidth: 444
                implicitHeight: 452
                exclusiveZone: 0
                color: "transparent"
                visible: true

                HyprlandFocusGrab {
                    windows: [window]
                    active: window.visible
                    onCleared: scope.closePicker()
                }

                Rectangle {
                    id: card

                    anchors.fill: parent
                    radius: Theme.cardRadius
                    color: Theme.popupBackground
                    border.width: 1
                    border.color: Theme.cardBorder
                    clip: true

                    scale: scope.open ? 1.0 : 0.96
                    opacity: scope.open ? 1.0 : 0.0

                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.durationFast
                            easing.type: Easing.Bezier
                            easing.bezierCurve: Theme.easingCurve
                        }
                    }

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.durationFast
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 10

                        // Search bar
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            radius: Theme.radius
                            color: Theme.fillTrack
                            border.width: 1
                            border.color: searchInput.activeFocus ? Theme.accent : Theme.cardBorder

                            Behavior on border.color {
                                ColorAnimation {
                                    duration: Theme.durationFast
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 6

                                Text {
                                    text: ":"
                                    color: scope.searchText.startsWith(":") ? Theme.accent : Theme.textMuted
                                    font.family: Theme.monoFamily
                                    font.pixelSize: Theme.fontSize
                                    font.weight: Theme.fontWeightStrong
                                }

                                TextInput {
                                    id: searchInput

                                    Layout.fillWidth: true
                                    clip: true
                                    text: scope.searchText
                                    onTextEdited: scope.searchText = text
                                    color: Theme.textPrimary
                                    font.family: Theme.sansFamily
                                    font.pixelSize: Theme.fontSize
                                    selectionColor: Theme.accent
                                    selectedTextColor: Theme.textPrimary
                                    selectByMouse: true
                                    activeFocusOnPress: true

                                    Text {
                                        anchors.left: parent.left
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: searchInput.text === ""
                                        text: "Search emoji or :shortcode:..."
                                        color: Theme.textMuted
                                        font: searchInput.font
                                    }

                                    Keys.onEscapePressed: event => {
                                        if (scope.searchText !== "")
                                            scope.searchText = "";
                                        else
                                            scope.closePicker();
                                        event.accepted = true;
                                    }

                                    Keys.onReturnPressed: event => {
                                        scope.pickSelected();
                                        event.accepted = true;
                                    }

                                    Keys.onEnterPressed: event => {
                                        scope.pickSelected();
                                        event.accepted = true;
                                    }

                                    Keys.onLeftPressed: event => {
                                        if (searchInput.text === "" || searchInput.cursorPosition === 0) {
                                            scope.moveSelection(-1);
                                            event.accepted = true;
                                        }
                                    }

                                    Keys.onRightPressed: event => {
                                        if (searchInput.text === "" || searchInput.cursorPosition === searchInput.text.length) {
                                            scope.moveSelection(1);
                                            event.accepted = true;
                                        }
                                    }

                                    Keys.onUpPressed: event => {
                                        scope.moveSelection(-scope.columns);
                                        event.accepted = true;
                                    }

                                    Keys.onDownPressed: event => {
                                        scope.moveSelection(scope.columns);
                                        event.accepted = true;
                                    }

                                    Keys.onTabPressed: event => {
                                        scope.stepCategory(1);
                                        event.accepted = true;
                                    }

                                    Keys.onBacktabPressed: event => {
                                        scope.stepCategory(-1);
                                        event.accepted = true;
                                    }
                                }

                                Rectangle {
                                    visible: scope.searchText !== ""
                                    Layout.preferredWidth: 22
                                    Layout.preferredHeight: 22
                                    radius: Theme.radius
                                    color: clearMouse.containsPress ? Theme.fillPressed : clearMouse.containsMouse ? Theme.fillHover : "transparent"

                                    IconText {
                                        anchors.centerIn: parent
                                        fillBarHeight: false
                                        text: Glyphs.xmark
                                        color: Theme.textSecondary
                                        font.pixelSize: 10
                                    }

                                    MouseArea {
                                        id: clearMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: {
                                            scope.searchText = "";
                                            searchInput.forceActiveFocus();
                                        }
                                    }
                                }
                            }
                        }

                        // Category tabs
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            opacity: EmojiData.normalizeQuery(scope.searchText) === "" ? 1.0 : 0.4

                            Repeater {
                                model: EmojiData.categories

                                delegate: Rectangle {
                                    id: catTab

                                    required property string modelData
                                    readonly property bool isActive: scope.activeCategory === catTab.modelData && EmojiData.normalizeQuery(scope.searchText) === ""

                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 30
                                    radius: Math.max(Theme.radius, 6)
                                    color: catTab.isActive ? Theme.accent : (catMouse.containsMouse ? Theme.fillHover : "transparent")

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: Theme.durationFast
                                        }
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: EmojiData.categoryIcons[catTab.modelData] || catTab.modelData[0]
                                        font.pixelSize: 15
                                    }

                                    MouseArea {
                                        id: catMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onClicked: {
                                            scope.searchText = "";
                                            scope.selectCategory(catTab.modelData);
                                            searchInput.forceActiveFocus();
                                        }
                                    }
                                }
                            }
                        }

                        // Category header label
                        RowLayout {
                            Layout.fillWidth: true

                            Text {
                                text: EmojiData.normalizeQuery(scope.searchText) !== "" ? "Search results" : scope.activeCategory
                                color: Theme.textSecondary
                                font.family: Theme.sansFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Theme.fontWeightStrong
                            }

                            Item {
                                Layout.fillWidth: true
                            }

                            Text {
                                text: scope.filteredItems.length + (scope.filteredItems.length === 1 ? " match" : " matches")
                                color: Theme.textMuted
                                font.family: Theme.sansFamily
                                font.pixelSize: Theme.fontSizeSmall
                            }
                        }

                        // Emoji grid
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            GridView {
                                id: emojiGrid

                                anchors.fill: parent
                                clip: true
                                cacheBuffer: 192
                                cellWidth: Math.floor(width / scope.columns)
                                cellHeight: 48
                                model: scope.filteredItems

                                delegate: Item {
                                    id: cell

                                    required property var modelData
                                    required property int index

                                    readonly property bool selected: cell.index === scope.selectedIndex
                                    readonly property bool hovered: cellMouse.containsMouse

                                    width: emojiGrid.cellWidth
                                    height: emojiGrid.cellHeight

                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.margins: 3
                                        radius: Math.max(Theme.radius, 8)
                                        color: cell.selected ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28) : (cell.hovered ? Theme.fillHover : "transparent")
                                        border.width: cell.selected ? 1 : 0
                                        border.color: Theme.accent

                                        scale: cellMouse.containsPress ? 0.9 : (cell.hovered ? 1.08 : 1.0)

                                        Behavior on scale {
                                            NumberAnimation {
                                                duration: Theme.durationFast
                                                easing.type: Easing.Bezier
                                                easing.bezierCurve: Theme.easingCurve
                                            }
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: cell.modelData.emoji
                                            font.pixelSize: 24
                                        }
                                    }

                                    MouseArea {
                                        id: cellMouse

                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onEntered: scope.hoveredIndex = cell.index
                                        onExited: {
                                            if (scope.hoveredIndex === cell.index)
                                                scope.hoveredIndex = -1;
                                        }
                                        onClicked: scope.pickEntry(cell.modelData)
                                    }
                                }
                            }

                            // Empty state
                            Column {
                                anchors.centerIn: parent
                                spacing: 6
                                visible: scope.filteredItems.length === 0

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: EmojiData.normalizeQuery(scope.searchText) === "" && scope.activeCategory === "Recent" ? "No recent emojis yet" : "No matching emojis"
                                    color: Theme.textSecondary
                                    font.family: Theme.sansFamily
                                    font.pixelSize: Theme.fontSize
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: EmojiData.normalizeQuery(scope.searchText) === "" && scope.activeCategory === "Recent" ? "Pick an emoji or type :fire to search" : "Try a different :shortcode: or keyword"
                                    color: Theme.textMuted
                                    font.family: Theme.sansFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }
                        }

                        // Footer preview
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 36
                            radius: Theme.radius
                            color: Theme.cardBackground
                            border.width: 1
                            border.color: Theme.cardBorder

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Text {
                                    text: scope.activeEntry ? scope.activeEntry.emoji : ""
                                    font.pixelSize: 20
                                }

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: scope.activeEntry ? (":" + scope.activeEntry.shortcode + ":") : "Type to filter"
                                    color: Theme.textPrimary
                                    font.family: Theme.monoFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }

                                Text {
                                    text: "Enter to copy"
                                    color: Theme.textMuted
                                    font.family: Theme.sansFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
