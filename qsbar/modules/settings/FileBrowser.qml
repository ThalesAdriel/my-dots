pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import "root:/config"
import "root:/components"

Rectangle {
    id: browser

    // Picking a folder rather than a file.
    property bool folders: false
    property var nameFilters: []
    property string fileGlyph: Glyphs.image
    property string emptyFilesText: "No matching files or folders in here."

    // Where the browser opens: the field's value.
    property string start: ""

    readonly property string home: Paths.home

    // Clean built-in file browser layout.
    readonly property bool simplified: true

    // The folder on show, kept here and handed to the model rather than read back out of it.
    property string current: ""
    property string filterQuery: ""
    property bool gridView: false
    property bool hiddenShown: false

    readonly property string wallpapersDir: Paths.expand(Settings.wallpaperFolder)

    readonly property var quickPlaces: [
        { label: "Home", path: browser.home },
        { label: "Pictures", path: browser.home + "/Pictures" },
        { label: "Downloads", path: browser.home + "/Downloads" },
        { label: "Wallpapers", path: browser.wallpapersDir }
    ]

    readonly property var breadcrumbs: {
        const path = browser.current;
        if (!path || path === "/")
            return [{ label: "/", path: "/" }];

        const crumbs = [];
        if (path === browser.home || path.startsWith(browser.home + "/")) {
            crumbs.push({ label: "~", path: browser.home });
            const rel = path.slice(browser.home.length).replace(/^\/+/, "");
            if (rel !== "") {
                const parts = rel.split("/");
                let acc = browser.home;
                for (let i = 0; i < parts.length; i++) {
                    if (parts[i] === "")
                        continue;
                    acc += "/" + parts[i];
                    crumbs.push({ label: parts[i], path: acc });
                }
            }
            return crumbs;
        }

        crumbs.push({ label: "/", path: "/" });
        const parts = path.replace(/^\/+/, "").split("/");
        let acc = "";
        for (let i = 0; i < parts.length; i++) {
            if (parts[i] === "")
                continue;
            acc += "/" + parts[i];
            crumbs.push({ label: parts[i], path: acc });
        }
        return crumbs;
    }

    readonly property var effectiveNameFilters: {
        const q = browser.simplified ? browser.filterQuery.trim() : "";
        const base = browser.nameFilters || [];
        if (q === "")
            return base;
        if (base.length === 0)
            return ["*" + q + "*"];
        const combined = [];
        for (let i = 0; i < base.length; i++) {
            const pat = String(base[i]);
            if (pat.startsWith("*."))
                combined.push("*" + q + "*" + pat.slice(1));
            else
                combined.push("*" + q + "*");
        }
        return combined;
    }

    signal chosen(string path)

    // Home written as ~, the way the fields are filled in by hand.
    function tilde(path: string): string {
        return path === browser.home || path.startsWith(browser.home + "/") ? "~" + path.slice(browser.home.length) : path;
    }

    function open(path: string): void {
        const normalized = path.length > 1 && path.endsWith("/") ? path.slice(0, -1) : path;
        browser.filterQuery = "";
        browser.current = normalized;
    }

    function parentOf(path: string): string {
        const normalized = path.length > 1 && path.endsWith("/") ? path.slice(0, -1) : path;
        return normalized.slice(0, Math.max(normalized.lastIndexOf("/"), 1));
    }

    function activateEntry(filePath: string, fileIsDir: bool): void {
        if (fileIsDir)
            browser.open(filePath);
        else
            browser.chosen(browser.tilde(filePath));
    }

    implicitHeight: mainCol.implicitHeight + 20
    radius: Theme.radius
    color: Theme.fillTrack
    border.width: browser.simplified ? 1 : 0
    border.color: Theme.cardBorder

    Component.onCompleted: {
        const path = Paths.expand(browser.start);
        if (!path.startsWith("/")) {
            browser.open(browser.home);
            return;
        }
        startProcess.command = ["sh", "-c", 'd=$1; while [ ! -d "$d" ]; do d=$(dirname -- "$d"); done; printf %s "$d"', "qsbar-browse", browser.folders ? path : browser.parentOf(path)];
        startProcess.running = true;
    }

    // A folder that is not there opens at the closest one that is.
    Process {
        id: startProcess

        stdout: StdioCollector {
            onStreamFinished: browser.open(this.text)
        }
    }

    FolderListModel {
        id: folderModel

        folder: browser.current !== "" ? "file://" + browser.current.split("/").map(encodeURIComponent).join("/") : ""
        showDirsFirst: true
        showDotAndDotDot: false
        showHidden: browser.hiddenShown
        showFiles: !browser.folders
        nameFilters: browser.effectiveNameFilters
        caseSensitive: false
        sortCaseSensitive: false
    }

    Column {
        id: mainCol

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 10
        spacing: 8

        // Quick places strip (simplified mode).
        Flickable {
            id: placesStrip

            visible: browser.simplified
            width: parent.width
            height: 24
            contentWidth: placesRow.implicitWidth
            contentHeight: height
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Row {
                id: placesRow
                spacing: 6

                Repeater {
                    model: browser.quickPlaces

                    delegate: Rectangle {
                        id: placeChip

                        required property var modelData
                        readonly property bool active: browser.current === placeChip.modelData.path

                        height: 24
                        width: placeLabel.implicitWidth + 20
                        radius: Theme.radius
                        color: {
                            if (placeMouse.containsPress)
                                return Theme.fillPressed;
                            if (placeMouse.containsMouse)
                                return Theme.fillHover;
                            return placeChip.active ? Theme.accent : Theme.fillTrack;
                        }

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.durationFast
                            }
                        }

                        Text {
                            id: placeLabel
                            anchors.centerIn: parent
                            text: placeChip.modelData.label
                            color: placeChip.active ? Theme.textPrimary : Theme.textSecondary
                            font.family: Theme.sansFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: Theme.fontWeightNormal
                        }

                        MouseArea {
                            id: placeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: browser.open(placeChip.modelData.path)
                        }
                    }
                }
            }
        }

        // Header: up button, breadcrumb (simplified) or monospace path (classic), view toggle, and "Use this folder".
        Item {
            id: browserHeader

            width: parent.width
            height: 28

            PanelButton {
                id: upButton

                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter

                glyph: Glyphs.arrowUp
                available: browser.current !== "/"
                onActivated: browser.open(browser.parentOf(browser.current))
            }

            // Simplified clickable breadcrumbs.
            Flickable {
                id: crumbFlick

                visible: browser.simplified
                anchors.left: upButton.right
                anchors.right: rightControls.left
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                height: 26
                contentWidth: crumbRow.implicitWidth
                contentHeight: height
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                onContentWidthChanged: {
                    if (contentWidth > width)
                        contentX = contentWidth - width;
                    else
                        contentX = 0;
                }

                Row {
                    id: crumbRow
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Repeater {
                        model: browser.breadcrumbs

                        delegate: Row {
                            id: crumbDelegate

                            required property var modelData
                            required property int index
                            readonly property bool isLast: crumbDelegate.index === browser.breadcrumbs.length - 1

                            spacing: 2

                            IconText {
                                visible: crumbDelegate.index > 0
                                anchors.verticalCenter: parent.verticalCenter
                                fillBarHeight: false
                                text: Glyphs.angleRight
                                color: Theme.textMuted
                                font.pixelSize: 9
                            }

                            Rectangle {
                                height: 22
                                width: crumbText.implicitWidth + 10
                                radius: Theme.radius
                                anchors.verticalCenter: parent.verticalCenter
                                color: crumbMouse.containsPress ? Theme.fillPressed : crumbMouse.containsMouse ? Theme.fillHover : "transparent"

                                Text {
                                    id: crumbText
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: crumbDelegate.modelData.label
                                    color: crumbDelegate.isLast ? Theme.textPrimary : Theme.textSecondary
                                    font.family: Theme.sansFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: crumbDelegate.isLast ? Theme.fontWeightStrong : Theme.fontWeightNormal
                                }

                                MouseArea {
                                    id: crumbMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: browser.open(crumbDelegate.modelData.path)
                                }
                            }
                        }
                    }
                }
            }

            // Classic monospace path display.
            Text {
                visible: !browser.simplified
                anchors.left: upButton.right
                anchors.right: rightControls.left
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter

                textFormat: Text.PlainText
                text: browser.tilde(browser.current)
                color: Theme.textSecondary
                font.family: Theme.monoFamily
                font.pixelSize: Theme.fontSizeSmall
                elide: Text.ElideMiddle
            }

            Row {
                id: rightControls

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                PanelButton {
                    glyph: browser.hiddenShown ? Glyphs.eye : Glyphs.eyeSlash
                    onActivated: browser.hiddenShown = !browser.hiddenShown
                }

                // Optional list/grid presentation toggle in simplified mode.
                PanelButton {
                    visible: browser.simplified
                    glyph: browser.gridView ? Glyphs.sliders : Glyphs.apps
                    onActivated: browser.gridView = !browser.gridView
                }

                PanelButton {
                    id: chooseButton

                    visible: browser.folders
                    label: "Use this folder"
                    accented: true
                    available: browser.current !== ""
                    onActivated: browser.chosen(browser.tilde(browser.current))
                }
            }
        }

        // Instant filename filter bar (simplified mode).
        Rectangle {
            id: filterBar

            visible: browser.simplified
            width: parent.width
            height: 30
            radius: Theme.radius
            color: Theme.fillTrack
            border.width: 1
            border.color: filterInput.activeFocus ? Theme.accent : Theme.cardBorder

            Behavior on border.color {
                ColorAnimation {
                    duration: Theme.durationFast
                }
            }

            TextInput {
                id: filterInput

                anchors.left: parent.left
                anchors.right: clearFilterBtn.visible ? clearFilterBtn.left : parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 10
                anchors.rightMargin: 6

                clip: true
                text: browser.filterQuery
                onTextEdited: browser.filterQuery = text
                color: Theme.textPrimary
                font.family: Theme.sansFamily
                font.pixelSize: Theme.fontSizeSmall
                selectionColor: Theme.accent
                selectedTextColor: Theme.textPrimary
                selectByMouse: true

                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    visible: filterInput.text === ""
                    text: browser.folders ? "Filter folders..." : "Filter by name..."
                    color: Theme.textMuted
                    font: filterInput.font
                }
            }

            Rectangle {
                id: clearFilterBtn

                visible: browser.filterQuery !== ""
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: 4
                width: 20
                height: 20
                radius: Theme.radius
                color: clearMouse.containsPress ? Theme.fillPressed : clearMouse.containsMouse ? Theme.fillHover : "transparent"

                IconText {
                    anchors.centerIn: parent
                    fillBarHeight: false
                    text: Glyphs.xmark
                    color: Theme.textMuted
                    font.pixelSize: 9
                }

                MouseArea {
                    id: clearMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: browser.filterQuery = ""
                }
            }
        }

        // List presentation (default, and always used in classic mode).
        Item {
            visible: folderModel.count > 0 && (!browser.simplified || !browser.gridView)
            width: parent.width
            height: Math.min(folderModel.count, 8) * 30

            WheelScroller {
                anchors.fill: browserList
                target: browserList
            }

            ListView {
                id: browserList

                anchors.fill: parent
                clip: true
                spacing: 2
                interactive: false
                model: folderModel

                function take(item: var): void {
                    if (!item)
                        return;
                    browser.activateEntry(item.filePath, item.fileIsDir);
                }

                activeFocusOnTab: browserList.count > 0
                onActiveFocusChanged: {
                    if (browserList.activeFocus && browserList.currentIndex < 0)
                        browserList.currentIndex = 0;
                }
                Keys.onReturnPressed: browserList.take(browserList.currentItem)
                Keys.onEnterPressed: browserList.take(browserList.currentItem)
                Keys.onSpacePressed: browserList.take(browserList.currentItem)
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Backspace && browser.current !== "/") {
                        browser.open(browser.parentOf(browser.current));
                        event.accepted = true;
                    }
                }

                delegate: Rectangle {
                    id: entry

                    required property string fileName
                    required property string filePath
                    required property bool fileIsDir

                    readonly property bool cursorHere: browserList.activeFocus && entry.ListView.isCurrentItem

                    width: browserList.width
                    height: 28
                    radius: Theme.radius
                    color: entryMouse.containsPress ? Theme.fillPressed : entryMouse.containsMouse || entry.cursorHere ? Theme.fillHover : "transparent"
                    border.width: entry.cursorHere ? 1 : 0
                    border.color: Theme.accent

                    IconText {
                        id: entryIcon

                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter

                        fillBarHeight: false
                        width: 18
                        text: entry.fileIsDir ? Glyphs.folder : browser.fileGlyph
                        color: entry.fileIsDir ? Theme.accent : Theme.textMuted
                        font.pixelSize: 11
                    }

                    Text {
                        anchors.left: entryIcon.right
                        anchors.right: dirChevron.visible ? dirChevron.left : parent.right
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter

                        textFormat: Text.PlainText
                        text: entry.fileName
                        color: Theme.textPrimary
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSizeSmall
                        elide: Text.ElideRight
                    }

                    IconText {
                        id: dirChevron

                        visible: browser.simplified && entry.fileIsDir
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        fillBarHeight: false
                        text: Glyphs.angleRight
                        color: Theme.textMuted
                        font.pixelSize: 9
                    }

                    MouseArea {
                        id: entryMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: browserList.take(entry)
                    }
                }
            }
        }

        // Compact 2-column grid presentation (simplified mode when gridView is toggled on).
        Item {
            visible: browser.simplified && browser.gridView && folderModel.count > 0
            width: parent.width
            height: Math.min(Math.ceil(folderModel.count / 2), 5) * 36

            WheelScroller {
                anchors.fill: browserGrid
                target: browserGrid
            }

            GridView {
                id: browserGrid

                anchors.fill: parent
                clip: true
                interactive: false
                cellWidth: Math.floor(width / 2)
                cellHeight: 36
                model: folderModel

                delegate: Item {
                    id: gridCell

                    required property string fileName
                    required property string filePath
                    required property bool fileIsDir

                    width: browserGrid.cellWidth
                    height: browserGrid.cellHeight

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: Theme.radius
                        color: gridMouse.containsPress ? Theme.fillPressed : gridMouse.containsMouse ? Theme.fillHover : Theme.fillTrack

                        IconText {
                            id: gridIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            fillBarHeight: false
                            width: 16
                            text: gridCell.fileIsDir ? Glyphs.folder : browser.fileGlyph
                            color: gridCell.fileIsDir ? Theme.accent : Theme.textMuted
                            font.pixelSize: 11
                        }

                        Text {
                            anchors.left: gridIcon.right
                            anchors.right: parent.right
                            anchors.leftMargin: 6
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            textFormat: Text.PlainText
                            text: gridCell.fileName
                            color: Theme.textPrimary
                            font.family: Theme.sansFamily
                            font.pixelSize: Theme.fontSizeSmall
                            elide: Text.ElideRight
                        }

                        MouseArea {
                            id: gridMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: browser.activateEntry(gridCell.filePath, gridCell.fileIsDir)
                        }
                    }
                }
            }
        }

        // Empty state note.
        PanelMessage {
            id: emptyNote

            width: parent.width
            visible: folderModel.count === 0
            text: {
                if (browser.simplified && browser.filterQuery.trim() !== "")
                    return "No items match \"" + browser.filterQuery.trim() + "\".";
                return browser.folders ? "No folders in here." : browser.emptyFilesText;
            }
        }
    }
}
