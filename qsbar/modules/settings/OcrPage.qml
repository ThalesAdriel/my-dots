pragma ComponentBehavior: Bound

import QtQuick
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: page

    readonly property string needle: SettingsContext.searching ? SettingsContext.needle : search.text.trim().toLowerCase()

    // Sorted by name, like the catalog is.
    readonly property var matches: {
        const found = Ocr.available.filter(code => Ocr.nameOf(code).toLowerCase().indexOf(page.needle) !== -1);
        return found.length === 0 && SettingsContext.searching ? Ocr.available : found;
    }

    spacing: 18

    Component.onCompleted: Ocr.scan()

    PanelMessage {
        width: parent.width
        visible: !Ocr.engine && !SettingsContext.searching
        warning: true
        text: "tesseract, which does the reading, is not installed. Run: sudo pacman -S tesseract tesseract-data-eng"
    }

    PanelMessage {
        width: parent.width
        visible: Ocr.error !== "" && !SettingsContext.searching
        warning: true
        text: Ocr.error
    }

    Group {
        title: "Languages"

        PanelMessage {
            width: parent.width
            visible: !SettingsContext.searching
            text: "Super + Shift + X finds the text in a region of the screen, to select and copy it. It is read in the languages that are on. The fewer, the faster."
        }

        Repeater {
            model: Ocr.installed

            delegate: Item {
                id: language

                required property var modelData

                readonly property bool hit: toggle.hit

                width: parent.width
                height: toggle.height
                visible: language.hit

                ToggleRow {
                    id: toggle

                    label: Ocr.nameOf(language.modelData.code)
                    checked: Ocr.isOn(language.modelData.code)
                    onToggled: Ocr.setOn(language.modelData.code, !toggle.checked)
                }

                PanelButton {
                    anchors.right: parent.right
                    anchors.rightMargin: 56
                    anchors.verticalCenter: parent.verticalCenter
                    visible: language.modelData.own
                    glyph: Glyphs.trash
                    onActivated: Ocr.remove(language.modelData.code)
                }
            }
        }
    }

    Group {
        title: "More languages"

        Item {
            id: store

            readonly property bool hit: SettingsContext.shows(store, SettingsContext.searching ? "Download " + Ocr.available.map(Ocr.nameOf).join(" ") : "")

            width: parent.width
            height: storeColumn.implicitHeight
            visible: store.hit

            Column {
                id: storeColumn

                width: parent.width
                spacing: 8

                TextField {
                    id: search

                    width: parent.width
                    visible: !SettingsContext.searching
                    placeholder: "Search " + Ocr.available.length + " languages"
                }

                PanelMessage {
                    width: parent.width
                    visible: page.matches.length === 0
                    text: "No languages match “" + search.text.trim() + "”."
                }

                Item {
                    width: parent.width
                    height: Math.min(list.contentHeight, 360)
                    visible: page.matches.length > 0

                    WheelScroller {
                        anchors.fill: parent
                        target: list
                    }

                    ListView {
                        id: list

                        anchors.fill: parent
                        clip: true
                        interactive: false
                        model: page.matches

                        delegate: Item {
                            id: row

                            required property string modelData

                            readonly property int place: Ocr.queue.indexOf(row.modelData)

                            width: list.width
                            height: 34

                            RowLabel {
                                anchors.left: parent.left
                                anchors.right: size.left
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: Ocr.nameOf(row.modelData)
                            }

                            Text {
                                id: size

                                anchors.right: button.left
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: Ocr.catalog[row.modelData][1].toFixed(1) + " MB"
                                color: Theme.textMuted
                                font.family: Theme.monoFamily
                                font.pixelSize: Theme.fontSizeSmall - 1
                            }

                            PanelButton {
                                id: button

                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                implicitWidth: 84
                                label: row.place === -1 ? "Download" : row.place === 0 ? Math.round(Ocr.progress * 100) + "%" : "Waiting"
                                available: row.place === -1
                                onActivated: Ocr.download(row.modelData)
                            }

                            Rectangle {
                                anchors.left: button.left
                                anchors.bottom: button.bottom
                                visible: row.place === 0
                                width: button.width * Ocr.progress
                                height: 2
                                color: Theme.accent
                            }
                        }
                    }
                }
            }
        }
    }
}
