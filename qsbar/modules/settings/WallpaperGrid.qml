pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: grid

    property var selected: []

    // Folded to one row until asked.
    property bool expanded: false

    signal picked(string path)

    readonly property int across: 4
    readonly property int tileSpacing: 8
    readonly property real tileWidth: Math.max(Math.floor((grid.width - grid.tileSpacing * (grid.across - 1)) / grid.across), 48)
    readonly property real tileHeight: Math.round(grid.tileWidth * 9 / 16)
    readonly property real maxExpandedHeight: Math.round(grid.tileHeight * 3.5 + grid.tileSpacing * 3)

    onExpandedChanged: {
        if (!grid.expanded)
            Qt.callLater(gc);
    }

    // Folded, what is chosen comes first.
    readonly property var shown: {
        if (SettingsContext.searching)
            return [];
        const images = Wallpaper.images;
        if (grid.expanded)
            return images;
        const chosen = images.filter(path => grid.selected.indexOf(path) !== -1);
        const rest = images.filter(path => grid.selected.indexOf(path) === -1);
        return chosen.concat(rest).slice(0, grid.across);
    }

    width: parent.width
    spacing: 6

    // Pictures are not settings a search can name.
    visible: !SettingsContext.searching

    // Above the grid rather than under it: expand toggle + rescan button for newly added images.
    Item {
        width: parent.width
        height: 28

        PanelButton {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            visible: Wallpaper.images.length > grid.across
            label: grid.expanded ? "Show fewer" : "Show all " + Wallpaper.images.length + " pictures"
            onActivated: grid.expanded = !grid.expanded
        }

        PanelButton {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            label: "Rescan (" + Wallpaper.images.length + ")"
            onActivated: {
                Wallpaper.rescan();
                Wallpaper.refresh();
            }
        }
    }

    // Virtualized GridView keeps RAM & GPU texture usage bounded even for folders with hundreds of wallpapers.
    GridView {
        id: tiles

        // Where the arrows are, as an index into the pictures; one Tab stop for the grid, like the swatches.
        property int cursor: 0

        function move(delta: int): void {
            if (grid.shown.length === 0)
                return;
            tiles.cursor = Math.min(Math.max(tiles.cursor + delta, 0), grid.shown.length - 1);
            tiles.positionViewAtIndex(tiles.cursor, GridView.Contain);
        }

        width: parent.width + grid.tileSpacing
        height: {
            if (grid.shown.length === 0)
                return 0;
            const rows = Math.ceil(grid.shown.length / grid.across);
            const natural = rows * (grid.tileHeight + grid.tileSpacing) - grid.tileSpacing;
            return grid.expanded ? Math.min(natural, grid.maxExpandedHeight) : natural;
        }
        cellWidth: grid.tileWidth + grid.tileSpacing
        cellHeight: grid.tileHeight + grid.tileSpacing
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: grid.expanded && contentHeight > height
        cacheBuffer: Math.max(Math.round(grid.tileHeight * 1.5), 140)
        visible: grid.shown.length > 0
        model: (SettingsContext.searching || !grid.visible) ? [] : grid.shown

        activeFocusOnTab: grid.shown.length > 0
        onActiveFocusChanged: {
            if (!tiles.activeFocus)
                return;
            const at = grid.shown.findIndex(path => grid.selected.indexOf(path) !== -1);
            tiles.cursor = Math.max(at, 0);
            tiles.positionViewAtIndex(tiles.cursor, GridView.Contain);
        }
        Keys.onLeftPressed: tiles.move(-1)
        Keys.onRightPressed: tiles.move(1)
        Keys.onUpPressed: tiles.move(-grid.across)
        Keys.onDownPressed: tiles.move(grid.across)
        Keys.onReturnPressed: {
            if (tiles.cursor >= 0 && tiles.cursor < grid.shown.length)
                grid.picked(grid.shown[tiles.cursor]);
        }
        Keys.onEnterPressed: {
            if (tiles.cursor >= 0 && tiles.cursor < grid.shown.length)
                grid.picked(grid.shown[tiles.cursor]);
        }
        Keys.onSpacePressed: {
            if (tiles.cursor >= 0 && tiles.cursor < grid.shown.length)
                grid.picked(grid.shown[tiles.cursor]);
        }

        delegate: Item {
            id: cell

            required property string modelData
            required property int index

            width: tiles.cellWidth
            height: tiles.cellHeight

            Rectangle {
                id: tile

                readonly property bool chosen: grid.selected.indexOf(cell.modelData) !== -1

                width: grid.tileWidth
                height: grid.tileHeight
                radius: Theme.radius
                color: Theme.fillTrack

                FocusRing {
                    visible: tiles.activeFocus && tiles.cursor === cell.index
                }

                Image {
                    id: picture

                    // The picture itself only until its thumbnail exists.
                    readonly property string thumbnail: Wallpaper.thumbnail(cell.modelData)
                    readonly property bool keepable: picture.status === Image.Ready && picture.thumbnail === "" && picture.width > 0 && picture.Window.window !== null

                    anchors.fill: parent
                    anchors.margins: tile.chosen ? 3 : 0

                    source: picture.thumbnail !== "" ? picture.thumbnail : Wallpaper.fileUrl(cell.modelData)
                    sourceSize.width: 256
                    sourceSize.height: 144
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    smooth: true

                    onKeepableChanged: {
                        if (picture.keepable)
                            Wallpaper.keep(cell.modelData, picture);
                    }

                    opacity: tile.chosen || tileMouse.containsMouse || (tiles.activeFocus && tiles.cursor === cell.index) ? 1 : 0.72

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.durationFast
                        }
                    }
                }

                // Over the image rather than under it.
                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    radius: Theme.radius
                    border.width: tile.chosen ? 2 : 0
                    border.color: Theme.accent
                }

                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: grid.picked(cell.modelData)
                }
            }
        }
    }

    PanelMessage {
        width: parent.width
        visible: Wallpaper.images.length === 0
        warning: Wallpaper.folderProblem !== ""
        text: Wallpaper.folderProblem !== "" ? Wallpaper.folderProblem : "No images in " + Wallpaper.folder + "."
    }
}
