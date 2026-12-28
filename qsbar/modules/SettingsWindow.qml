pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "root:/config"
import "root:/components"
import "root:/services"
import "root:/modules/settings"

// Settings as a window like any other, which moves, resizes and goes to another workspace.
Scope {
    id: scope

    // Exact 5 grouped sections + Advanced at the bottom, separated by horizontal dividers.
    readonly property var allPages: [
        // Only listed after it was asked for
        {
            key: "welcome",
            title: "Welcome",
            glyph: Glyphs.hand,
            dividerBefore: false
        },
        // Group 1: Connectivity
        {
            key: "wifi",
            title: "Wi-Fi",
            glyph: Glyphs.wifi,
            dividerBefore: false
        },
        {
            key: "bluetooth",
            title: "Bluetooth",
            glyph: Glyphs.bluetooth,
            dividerBefore: false
        },
        {
            key: "network",
            title: "Network",
            glyph: Glyphs.networkWired,
            dividerBefore: false
        },
        // Group 2: Notifications, Shell & Bar
        {
            key: "notifications",
            title: "Notifications",
            glyph: Glyphs.bell,
            dividerBefore: true
        },
        {
            key: "notificationCenter",
            title: "Notification Center",
            glyph: Glyphs.sliders,
            dividerBefore: false
        },
        {
            key: "appearance",
            title: "Appearance",
            glyph: Glyphs.palette,
            dividerBefore: false
        },
        {
            key: "bar",
            title: "Bar & Plank",
            glyph: Glyphs.windowMaximize,
            dividerBefore: false
        },
        {
            key: "tray",
            title: "Tray",
            glyph: "\uf01c",
            dividerBefore: false
        },
        {
            key: "shelf",
            title: "Shelf",
            glyph: "\uf5fd",
            dividerBefore: false
        },
        // Group 3: Display, Wallpaper & Power
        {
            key: "displays",
            title: "Displays",
            glyph: Glyphs.desktop,
            dividerBefore: true
        },
        {
            key: "wallpaper",
            title: "Wallpaper",
            glyph: Glyphs.image,
            dividerBefore: false
        },
        {
            key: "power",
            title: "Power",
            glyph: Glyphs.bolt,
            dividerBefore: false
        },
        // Group 4: Session Security
        {
            key: "lock",
            title: "Lock Screen",
            glyph: Glyphs.lock,
            dividerBefore: true
        },
        {
            key: "login",
            title: "Login Screen",
            glyph: Glyphs.userLock,
            dividerBefore: false
        },
        // Group 5: Input & Startup
        {
            key: "keyboard",
            title: "Keyboard",
            glyph: "\uf11c",
            dividerBefore: true
        },
        {
            key: "mouse",
            title: "Mouse",
            glyph: "\uf8cc",
            dividerBefore: false
        },
        {
            key: "ocr",
            title: "Text Recognition",
            glyph: Glyphs.language,
            dividerBefore: false
        },
        {
            key: "startup",
            title: "Startup",
            glyph: Glyphs.apps,
            dividerBefore: false
        },
        // Updates & Advanced
        {
            key: "updates",
            title: "Updates",
            glyph: Glyphs.download,
            dividerBefore: true
        },
        {
            key: "advanced",
            title: "Advanced",
            glyph: Glyphs.gear,
            dividerBefore: false
        }
    ]

    property bool hwProbed: false
    property bool hwWifiDetected: true
    property bool hwBluetoothDetected: true

    readonly property bool showWifiPage: Settings.showAllHardwarePages || (Network.devices.length > 0 ? Network.wifiDevice !== null : scope.hwWifiDetected)
    readonly property bool showBluetoothPage: Settings.showAllHardwarePages || (Bluetooth.available && scope.hwBluetoothDetected)

    // Until the window closes, so that the list does not move under the mouse on the way to another page.
    property bool showWelcomePage: false

    readonly property var pages: {
        const list = [];
        for (const entry of scope.allPages) {
            if (entry.key === "welcome" && !scope.showWelcomePage)
                continue;
            if (entry.key === "wifi" && !scope.showWifiPage)
                continue;
            if (entry.key === "bluetooth" && !scope.showBluetoothPage)
                continue;
            list.push(entry);
        }
        return list;
    }

    onPagesChanged: {
        if (scope.pages.length > 0 && scope.pages.findIndex(entry => entry.key === scope.page) === -1)
            scope.page = scope.pages.findIndex(entry => entry.key === "appearance") !== -1 ? "appearance" : scope.pages[0].key;
    }

    // One-shot lightweight sysfs probe so Wi-Fi & Bluetooth tabs auto-hide on desktops without those radios.
    Process {
        id: hwProbe

        command: ["sh", "-c", "wifi=0; for d in /sys/class/net/*/wireless /sys/class/ieee80211/*; do [ -e \"$d\" ] && wifi=1 && break; done; bt=0; for d in /sys/class/bluetooth/*; do [ -e \"$d\" ] && bt=1 && break; done; echo \"wifi=$wifi bt=$bt\""]

        stdout: StdioCollector {
            onStreamFinished: {
                const out = this.text.trim();
                scope.hwWifiDetected = out.indexOf("wifi=1") !== -1;
                scope.hwBluetoothDetected = out.indexOf("bt=1") !== -1;
                scope.hwProbed = true;
            }
        }
    }

    // Kept across closing and opening again, so the window comes back on the page it was left on.
    property string page: "appearance"

    // Follows UiState, but only once the output is known.
    property bool open: false

    // The output it was opened on, fixed at that moment.
    property string openedOn: ""

    // What the search field at the top of the sidebar holds.
    property string query: ""

    function close(): void {
        UiState.settingsOpen = false;
    }

    // Already open somewhere behind, it comes to the front instead of opening again.
    function show(): void {
        if (scope.open)
            windowLoader.item.raise();
        else
            UiState.settingsOpen = true;
    }

    // Any way of picking a page leaves the search.
    function showPage(key: string): void {
        if (windowLoader.item)
            windowLoader.item.focusRoot();
        scope.query = "";
        if (key === "welcome")
            scope.showWelcomePage = true;
        scope.page = key;
    }

    function stepPage(delta: int): void {
        const count = scope.pages.length;
        const index = Math.max(scope.pages.findIndex(entry => entry.key === scope.page), 0);
        scope.showPage(scope.pages[(index + delta + count) % count].key);
    }

    onQueryChanged: {
        if (windowLoader.item)
            windowLoader.item.resetScroll();
    }

    onPageChanged: {
        if (windowLoader.item)
            windowLoader.item.onPageSwitched();
    }

    Connections {
        target: UiState

        function onSettingsOpenChanged(): void {
            if (UiState.settingsOpen) {
                scope.openedOn = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
                scope.query = "";
                if (!scope.hwProbed && !hwProbe.running)
                    hwProbe.running = true;
                Updates.opened();
            }

            // Whichever way it is closed, a text field still holding the focus gets to save before the window is torn down.
            if (windowLoader.item)
                windowLoader.item.focusRoot();
            scope.open = UiState.settingsOpen;
            if (!scope.open) {
                scope.showWelcomePage = false;
                Qt.callLater(gc);
            }
        }

        function onSettingsAsked(page: string): void {
            if (page !== "")
                scope.showPage(page);
            scope.show();
        }
    }

    // Lazy window: 0 QQuickWindow / Wayland EGL swapchain RAM when Settings is closed.
    Loader {
        id: windowLoader

        active: scope.open
        sourceComponent: settingsWindowComponent
    }

    Component {
        id: settingsWindowComponent

        FloatingWindow {
            id: window

            readonly property bool active: focusSink.Window.active

            function focusRoot(): void {
                focusSink.forceActiveFocus();
            }

            function resetScroll(): void {
                pageArea.resetScroll();
            }

            function onPageSwitched(): void {
                pageArea.resetScroll();
                pageEntrance.restart();
            }

            // By the class shell.qml gives it, which no other window of the bar shows.
            function raise(): void {
                Hypr.dispatch("hl.dsp.focus({ window = 'class:preferences-system' })", "focuswindow class:preferences-system");
            }

            // The output it opens on, which the window only knows once it is there.
            readonly property var room: Quickshell.screens.find(candidate => candidate.name === scope.openedOn) || window.screen

            title: "Settings"
            color: Theme.solidBackground
            minimumSize: Qt.size(Math.min(680, window.implicitWidth), Math.min(460, window.implicitHeight))
            implicitWidth: Math.min(1160, window.room.width - 80)
            implicitHeight: Math.min(800, window.room.height - 120)
            visible: scope.open
            onClosed: scope.close()

        Item {
            id: focusSink

            anchors.fill: parent
            focus: true

            // Escape backs out one layer at a time.
            Keys.onEscapePressed: {
                if (!focusSink.activeFocus)
                    focusSink.forceActiveFocus();
                else if (scope.query !== "")
                    scope.query = "";
                else
                    scope.close();
            }

            // Ctrl+1 to Ctrl+9 and Ctrl+PgUp/PgDn change page from anywhere, Ctrl+F goes to the search.
            Keys.onPressed: event => {
                const control = (event.modifiers & Qt.ControlModifier) !== 0;
                if (control && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                    const index = event.key - Qt.Key_1;
                    if (index < scope.pages.length)
                        scope.showPage(scope.pages[index].key);
                    event.accepted = true;
                } else if (control && (event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp)) {
                    scope.stepPage(event.key === Qt.Key_PageDown ? 1 : -1);
                    event.accepted = true;
                } else if (control && event.key === Qt.Key_F) {
                    search.focusInput();
                    event.accepted = true;
                } else if (!focusSink.activeFocus) {
                    return;
                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                    scope.stepPage(event.key === Qt.Key_Down ? 1 : -1);
                    event.accepted = true;
                } else if (event.text.length === 1 && event.text >= " " && event.text !== "\u007f" && (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) === 0) {
                    search.focusInput();
                    search.text += event.text;
                    event.accepted = true;
                }
            }

            Rectangle {
                id: card

                readonly property int padding: 16
                readonly property int sidebarWidth: 196

                anchors.fill: parent
                color: Theme.solidBackground

                // Taking the focus on a click that lands on nothing is what ends an edit in a text field when you click away from it.
                MouseArea {
                    anchors.fill: parent
                    onPressed: focusSink.forceActiveFocus()
                }

                Item {
                    id: header

                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.margins: card.padding
                    height: 30

                    // The title bar, which the window is also moved by.
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -card.padding
                        anchors.bottomMargin: 0
                        onPressed: {
                            focusSink.forceActiveFocus();
                            window.startSystemMove();
                        }
                    }

                    IconText {
                        id: headerIcon

                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter

                        fillBarHeight: false
                        width: 32
                        text: Glyphs.gear
                        color: Theme.textSecondary
                        font.pixelSize: 15
                    }

                    Text {
                        anchors.left: headerIcon.right
                        anchors.leftMargin: 6
                        anchors.verticalCenter: parent.verticalCenter

                        text: "Settings"
                        color: Theme.textPrimary
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSize + 2
                        font.weight: Theme.fontWeightStrong
                    }

                    // Left out of the Tab order: Escape already does this, and Tab should land on the search first.
                    PanelButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter

                        glyph: Glyphs.xmark
                        implicitWidth: 32
                        implicitHeight: 28
                        activeFocusOnTab: false
                        onActivated: scope.close()
                    }
                }

                Item {
                    id: sidebar

                    anchors.top: header.bottom
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.topMargin: 14
                    anchors.bottomMargin: card.padding
                    anchors.leftMargin: card.padding

                    width: card.sidebarWidth

                    readonly property int rowHeight: 29
                    readonly property int rowSpacing: 2
                    readonly property int dividerHeight: 12
                    readonly property int currentIndex: Math.max(scope.pages.findIndex(entry => entry.key === scope.page), 0)

                    function rowY(index: int): real {
                        let yPos = 0;
                        for (let i = 0; i <= index && i < scope.pages.length; i++) {
                            if (scope.pages[i].dividerBefore === true)
                                yPos += sidebar.dividerHeight;
                            if (i < index)
                                yPos += sidebar.rowHeight + sidebar.rowSpacing;
                        }
                        return yPos;
                    }

                    function revealCurrent(): void {
                        const maxY = Math.max(sidebarFlick.contentHeight - sidebarFlick.height, 0);
                        if (maxY <= 0)
                            return;
                        const top = sidebar.rowY(sidebar.currentIndex);
                        const bottom = top + sidebar.rowHeight;
                        if (top < sidebarFlick.contentY + 6) {
                            sidebarScrollAnim.stop();
                            sidebarFlick.contentY = Math.max(top - 8, 0);
                            sidebarFlick.smoothTargetY = sidebarFlick.contentY;
                        } else if (bottom > sidebarFlick.contentY + sidebarFlick.height - 6) {
                            sidebarScrollAnim.stop();
                            sidebarFlick.contentY = Math.min(bottom - sidebarFlick.height + 8, maxY);
                            sidebarFlick.smoothTargetY = sidebarFlick.contentY;
                        }
                    }

                    onCurrentIndexChanged: sidebar.revealCurrent()

                    // First in the Tab order, and where typing anywhere in the window lands.
                    TextField {
                        id: search

                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right

                        placeholder: "Search"
                        text: scope.query
                        onTextChanged: {
                            if (scope.query !== search.text)
                                scope.query = search.text;
                        }
                    }

                    // Scrollable grouped sidebar (16 items + 4 horizontal dividers).
                    Flickable {
                        id: sidebarFlick

                        anchors.top: search.bottom
                        anchors.bottom: restoreDefaultsBtn.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.topMargin: 10
                        anchors.bottomMargin: 10

                        clip: true
                        contentWidth: width
                        contentHeight: pageList.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds
                        flickableDirection: Flickable.VerticalFlick
                        interactive: true

                        property real smoothTargetY: 0

                        onDraggingChanged: {
                            if (sidebarFlick.dragging)
                                sidebarScrollAnim.stop();
                        }

                        NumberAnimation {
                            id: sidebarScrollAnim

                            target: sidebarFlick
                            property: "contentY"
                            duration: 160
                            easing.type: Easing.OutCubic
                        }

                        WheelHandler {
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            orientation: Qt.Vertical

                            onWheel: event => {
                                const maxY = Math.max(sidebarFlick.contentHeight - sidebarFlick.height, 0);
                                if (maxY <= 0) {
                                    event.accepted = false;
                                    return;
                                }

                                const speed = Math.min(Math.max(Settings.settingsScrollSpeed, 0.4), 2.5);
                                const rawDelta = event.pixelDelta.y !== 0 ? event.pixelDelta.y : (event.angleDelta.y / 120) * 72;
                                const delta = rawDelta * speed;
                                const base = sidebarScrollAnim.running ? sidebarFlick.smoothTargetY : sidebarFlick.contentY;
                                const next = Math.min(Math.max(base - delta, 0), maxY);

                                if (next === base && !sidebarScrollAnim.running) {
                                    event.accepted = false;
                                    return;
                                }

                                sidebarFlick.smoothTargetY = next;
                                sidebarScrollAnim.stop();
                                if (Settings.smoothScrolling) {
                                    sidebarScrollAnim.from = sidebarFlick.contentY;
                                    sidebarScrollAnim.to = next;
                                    sidebarScrollAnim.start();
                                } else {
                                    sidebarFlick.contentY = next;
                                }
                                event.accepted = true;
                            }
                        }

                        Item {
                            width: sidebarFlick.width - (sidebarScrollIndicator.visible ? 6 : 0)
                            height: pageList.implicitHeight

                            // One highlight that slides between rows rather than one per row that blinks on and off.
                            Rectangle {
                                width: parent.width
                                height: sidebar.rowHeight
                                y: sidebar.rowY(sidebar.currentIndex)
                                radius: Theme.radius
                                color: Theme.accent
                                opacity: scope.query !== "" ? 0.3 : 1

                                Behavior on y {
                                    NumberAnimation {
                                        duration: Theme.durationBase
                                        easing.type: Easing.Bezier
                                        easing.bezierCurve: Theme.easingCurve
                                    }
                                }

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.durationFast
                                    }
                                }
                            }

                            Column {
                                id: pageList

                                width: parent.width
                                spacing: sidebar.rowSpacing

                                Repeater {
                                    model: scope.pages

                                    delegate: Column {
                                        id: entryCol

                                        required property var modelData
                                        required property int index

                                        readonly property bool current: sidebar.currentIndex === entryCol.index

                                        width: parent.width
                                        spacing: 0

                                        // Clean vertical spacing between category groups (no visible line)
                                        Item {
                                            width: parent.width
                                            height: sidebar.dividerHeight
                                            visible: entryCol.modelData.dividerBefore === true
                                        }

                                        Rectangle {
                                            id: entry

                                            width: parent.width
                                            height: sidebar.rowHeight
                                            radius: Theme.radius
                                            color: !entryCol.current && entryMouse.containsMouse ? Theme.fillHover : "transparent"

                                            IconText {
                                                id: entryIcon

                                                anchors.left: parent.left
                                                anchors.leftMargin: 6
                                                anchors.verticalCenter: parent.verticalCenter

                                                fillBarHeight: false
                                                width: 22
                                                text: entryCol.modelData.glyph
                                                color: entryCol.current ? Theme.textPrimary : Theme.textSecondary
                                                font.pixelSize: Theme.fontSizeSmall
                                            }

                                            Text {
                                                anchors.left: entryIcon.right
                                                anchors.right: parent.right
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 8
                                                anchors.verticalCenter: parent.verticalCenter

                                                text: entryCol.modelData.title
                                                color: entryCol.current ? Theme.textPrimary : Theme.textSecondary
                                                font.family: Theme.sansFamily
                                                font.pixelSize: Theme.fontSizeSmall
                                                font.weight: entryCol.current ? Theme.fontWeightStrong : Theme.fontWeightNormal
                                                elide: Text.ElideRight
                                            }

                                            // Something new to install.
                                            Rectangle {
                                                anchors.right: parent.right
                                                anchors.rightMargin: 10
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 6
                                                height: 6
                                                radius: Theme.pill(6)
                                                color: entryCol.current ? Theme.textPrimary : Theme.accent
                                                visible: entryCol.modelData.key === "updates" && Updates.available
                                            }

                                            MouseArea {
                                                id: entryMouse

                                                anchors.fill: parent
                                                hoverEnabled: true
                                                onClicked: scope.showPage(entryCol.modelData.key)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Thin indicator for the scrollable sidebar (sibling of Flickable so it stays in viewport coordinates).
                    Rectangle {
                        id: sidebarScrollIndicator

                        readonly property real maxY: Math.max(sidebarFlick.contentHeight - sidebarFlick.height, 0)
                        readonly property real thumbH: Math.max(Math.min(sidebarFlick.visibleArea.heightRatio * sidebarFlick.height, sidebarFlick.height), 24)
                        readonly property real travel: Math.max(sidebarFlick.height - thumbH, 1)

                        anchors.right: sidebarFlick.right
                        y: sidebarFlick.y + (maxY > 0 ? Math.min(Math.max(sidebarFlick.contentY / maxY, 0), 1) * travel : 0)
                        width: 3
                        height: thumbH
                        radius: Theme.pill(width)
                        color: Theme.textMuted
                        visible: sidebarFlick.visibleArea.heightRatio < 1
                        opacity: sidebarFlick.moving || sidebarScrollAnim.running ? 0.9 : 0.4

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.durationBase
                            }
                        }
                    }

                    // Only the shell's own look.
                    PanelButton {
                        id: restoreDefaultsBtn

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 28
                        label: "Restore defaults"
                        onActivated: Settings.restoreDefaults()
                    }
                }

                Flickable {
                    id: pageArea

                    anchors.top: header.bottom
                    anchors.bottom: parent.bottom
                    anchors.left: sidebar.right
                    anchors.right: parent.right
                    anchors.topMargin: 14
                    anchors.bottomMargin: card.padding
                    anchors.leftMargin: card.padding

                    // The scroll bar sits in the right margin.
                    anchors.rightMargin: card.padding

                    clip: true
                    contentWidth: width
                    contentHeight: pageLoader.item ? pageLoader.item.implicitHeight : 0
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.VerticalFlick
                    interactive: true

                    property real smoothTargetY: 0

                    // Whatever Tab lands on is scrolled into view, with a little air.
                    readonly property Item focusedItem: Window.activeFocusItem

                    onFocusedItemChanged: pageArea.reveal(pageArea.focusedItem)
                    onDraggingChanged: {
                        if (pageArea.dragging)
                            smoothScrollAnim.stop();
                    }

                    function resetScroll(): void {
                        smoothScrollAnim.stop();
                        pageArea.contentY = 0;
                        pageArea.smoothTargetY = 0;
                    }

                    function reveal(item: Item): void {
                        let inside = false;
                        for (let node = item; node; node = node.parent) {
                            // Already in view, wherever the page is.
                            if (node.pinned === true)
                                return;
                            if (node === pageArea.contentItem) {
                                inside = true;
                                break;
                            }
                        }
                        if (!inside)
                            return;

                        const top = item.mapToItem(pageArea.contentItem, 0, 0).y;
                        const bottomLimit = Math.max(pageArea.contentHeight - pageArea.height, 0);
                        if (top < pageArea.contentY + SettingsContext.pinnedHeight + 8) {
                            smoothScrollAnim.stop();
                            pageArea.contentY = Math.max(top - SettingsContext.pinnedHeight - 16, 0);
                            pageArea.smoothTargetY = pageArea.contentY;
                        } else if (top + item.height > pageArea.contentY + pageArea.height - 8) {
                            smoothScrollAnim.stop();
                            pageArea.contentY = Math.min(top + item.height - pageArea.height + 16, bottomLimit);
                            pageArea.smoothTargetY = pageArea.contentY;
                        }
                    }

                    NumberAnimation {
                        id: smoothScrollAnim

                        target: pageArea
                        property: "contentY"
                        duration: 180
                        easing.type: Easing.OutCubic
                    }

                    WheelHandler {
                        id: smoothWheel

                        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                        orientation: Qt.Vertical

                        onWheel: event => {
                            const maxY = Math.max(pageArea.contentHeight - pageArea.height, 0);
                            if (maxY <= 0) {
                                event.accepted = false;
                                return;
                            }

                            const speed = Math.min(Math.max(Settings.settingsScrollSpeed, 0.4), 2.5);
                            const rawDelta = event.pixelDelta.y !== 0 ? event.pixelDelta.y : (event.angleDelta.y / 120) * 90;
                            const delta = rawDelta * speed;
                            const base = smoothScrollAnim.running ? pageArea.smoothTargetY : pageArea.contentY;
                            const next = Math.min(Math.max(base - delta, 0), maxY);

                            if (next === base && !smoothScrollAnim.running) {
                                event.accepted = false;
                                return;
                            }

                            pageArea.smoothTargetY = next;
                            smoothScrollAnim.stop();
                            if (Settings.smoothScrolling) {
                                smoothScrollAnim.from = pageArea.contentY;
                                smoothScrollAnim.to = next;
                                smoothScrollAnim.start();
                            } else {
                                pageArea.contentY = next;
                            }
                            event.accepted = true;
                        }
                    }

                    Loader {
                        id: pageLoader

                        width: pageArea.width

                        // Nothing on a page is built until the window is first opened.
                        active: window.visible

                        sourceComponent: SettingsPanel {
                            page: scope.page
                            query: scope.query
                            pages: scope.pages
                            onPageRequested: key => scope.showPage(key)
                        }
                    }
                }

                // Interactive thin scrollbar: hover widens it slightly, click or drag moves the scroll position directly.
                Item {
                    id: scrollTrack

                    readonly property real maxY: Math.max(pageArea.contentHeight - pageArea.height, 0)
                    readonly property real thumbHeight: Math.max(Math.min(pageArea.visibleArea.heightRatio * scrollTrack.height, scrollTrack.height), 28)
                    readonly property real travel: Math.max(scrollTrack.height - scrollTrack.thumbHeight, 1)
                    readonly property real thumbY: scrollTrack.maxY > 0 ? Math.min(Math.max(pageArea.contentY / scrollTrack.maxY, 0), 1) * scrollTrack.travel : 0
                    readonly property bool active: scrollMouse.containsMouse || scrollMouse.pressed

                    anchors.right: parent.right
                    anchors.rightMargin: 2

                    y: pageArea.y
                    width: 12
                    height: pageArea.height
                    visible: pageArea.visibleArea.heightRatio < 1

                    Rectangle {
                        anchors.right: parent.right
                        anchors.rightMargin: 3

                        y: scrollTrack.thumbY
                        width: scrollTrack.active ? 6 : 3
                        height: scrollTrack.thumbHeight
                        radius: Theme.pill(width)

                        color: scrollMouse.pressed ? Theme.accent : (scrollMouse.containsMouse ? Theme.textSecondary : Theme.textMuted)
                        opacity: scrollTrack.active || pageArea.moving || smoothScrollAnim.running ? 1 : 0.5

                        Behavior on width {
                            NumberAnimation {
                                duration: Theme.durationFast
                            }
                        }

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.durationBase
                            }
                        }

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.durationFast
                            }
                        }
                    }

                    MouseArea {
                        id: scrollMouse

                        property real dragOffset: 0

                        anchors.fill: parent
                        hoverEnabled: true
                        preventStealing: true
                        cursorShape: Qt.PointingHandCursor

                        function jumpTo(pointerY: real): void {
                            if (scrollTrack.maxY <= 0)
                                return;
                            const ratio = Math.min(Math.max((pointerY - scrollMouse.dragOffset) / scrollTrack.travel, 0), 1);
                            const nextY = ratio * scrollTrack.maxY;
                            smoothScrollAnim.stop();
                            pageArea.contentY = nextY;
                            pageArea.smoothTargetY = nextY;
                        }

                        onPressed: mouse => {
                            if (mouse.y >= scrollTrack.thumbY && mouse.y <= scrollTrack.thumbY + scrollTrack.thumbHeight) {
                                scrollMouse.dragOffset = mouse.y - scrollTrack.thumbY;
                            } else {
                                scrollMouse.dragOffset = scrollTrack.thumbHeight / 2;
                                scrollMouse.jumpTo(mouse.y);
                            }
                        }

                        onPositionChanged: mouse => {
                            if (scrollMouse.pressed)
                                scrollMouse.jumpTo(mouse.y);
                        }
                    }
                }
            }

            // Each page arrives from a few pixels down while it fades in.
            ParallelAnimation {
                id: pageEntrance

                NumberAnimation {
                    target: pageLoader
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Theme.durationBase
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.easingCurve
                }

                NumberAnimation {
                    target: pageLoader
                    property: "y"
                    from: 10
                    to: 0
                    duration: Theme.durationBase
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Theme.easingCurve
                }
            }
        }
        }
    }

    function toggle(): void {
        if (scope.open && windowLoader.item.active)
            scope.close();
        else
            scope.show();
    }

    // What the Hyprland keybind talks to.
    GlobalShortcut {
        appid: "qsbar"
        name: "settings"
        onPressed: scope.toggle()
    }

    IpcHandler {
        target: "settings"

        function toggle(): void {
            scope.toggle();
        }

        function open(): void {
            scope.show();
        }

        function close(): void {
            scope.close();
        }
    }
}
