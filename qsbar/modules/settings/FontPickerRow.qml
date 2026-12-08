pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"

Column {
    id: fontPickerRow

    property string label: ""
    property var options: []
    property string current: ""
    property bool open: false
    property string searchQuery: ""

    property bool applies: true
    readonly property bool hit: fontPickerRow.applies && SettingsContext.shows(fontPickerRow, fontPickerRow.label)

    readonly property var filteredOptions: {
        if (!fontPickerRow.open)
            return [];
        const list = Array.isArray(fontPickerRow.options) ? fontPickerRow.options : [];
        const q = fontPickerRow.searchQuery.trim().toLowerCase();
        if (q === "")
            return list;
        return list.filter(name => String(name).toLowerCase().indexOf(q) !== -1);
    }

    signal picked(string value)

    function step(delta: int): void {
        if (fontPickerRow.options.length === 0)
            return;
        const index = fontPickerRow.options.indexOf(fontPickerRow.current);
        const next = Math.min(Math.max(index < 0 ? 0 : index + delta, 0), fontPickerRow.options.length - 1);
        if (fontPickerRow.options[next] !== fontPickerRow.current)
            fontPickerRow.picked(fontPickerRow.options[next]);
    }

    onOpenChanged: {
        if (!fontPickerRow.open)
            fontPickerRow.searchQuery = "";
        else
            Qt.callLater(() => fontSearchField.focusInput());
    }

    width: parent.width
    spacing: 6
    visible: fontPickerRow.hit

    Item {
        width: parent.width
        height: 34

        RowLabel {
            anchors.left: parent.left
            anchors.right: pickerButton.left
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: fontPickerRow.label
        }

        Rectangle {
            id: pickerButton

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            width: Math.min(300, fontPickerRow.width * 0.62)
            height: 28
            radius: Theme.radius
            color: pickerMouse.containsPress ? Theme.fillPressed : pickerMouse.containsMouse ? Theme.fillHover : Theme.fillTrack

            activeFocusOnTab: true
            Keys.onUpPressed: fontPickerRow.step(-1)
            Keys.onDownPressed: fontPickerRow.step(1)
            Keys.onSpacePressed: fontPickerRow.open = !fontPickerRow.open
            Keys.onReturnPressed: fontPickerRow.open = !fontPickerRow.open
            Keys.onEnterPressed: fontPickerRow.open = !fontPickerRow.open

            FocusRing {}

            Text {
                anchors.left: parent.left
                anchors.right: pickerChevron.left
                anchors.leftMargin: 9
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter

                textFormat: Text.PlainText
                text: fontPickerRow.current !== "" ? fontPickerRow.current : "Not set"
                color: fontPickerRow.current !== "" ? Theme.textPrimary : Theme.textMuted
                font.family: fontPickerRow.current !== "" ? fontPickerRow.current : Theme.sansFamily
                font.pixelSize: Theme.fontSizeSmall
                elide: Text.ElideRight
            }

            IconText {
                id: pickerChevron

                anchors.right: parent.right
                anchors.rightMargin: 9
                anchors.verticalCenter: parent.verticalCenter

                fillBarHeight: false
                text: fontPickerRow.open ? Glyphs.angleDown : Glyphs.angleRight
                color: Theme.textMuted
                font.pixelSize: 9
            }

            MouseArea {
                id: pickerMouse
                anchors.fill: parent
                hoverEnabled: true
                onClicked: fontPickerRow.open = !fontPickerRow.open
            }
        }
    }

    Column {
        width: parent.width
        spacing: 6
        visible: fontPickerRow.open

        Item {
            width: parent.width
            height: 30

            TextField {
                id: fontSearchField

                anchors.left: parent.left
                anchors.right: clearBtn.visible ? clearBtn.left : countLabel.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter

                placeholder: "Search fonts..."
                text: fontPickerRow.searchQuery
                onTextChanged: {
                    if (fontPickerRow.searchQuery !== fontSearchField.text)
                        fontPickerRow.searchQuery = fontSearchField.text;
                }
            }

            PanelButton {
                id: clearBtn

                anchors.right: countLabel.left
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: 26
                implicitHeight: 26
                visible: fontPickerRow.searchQuery !== ""
                glyph: Glyphs.xmark
                onActivated: {
                    fontPickerRow.searchQuery = "";
                    fontSearchField.focusInput();
                }
            }

            Text {
                id: countLabel

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter

                textFormat: Text.PlainText
                text: fontPickerRow.searchQuery.trim() !== ""
                    ? (fontPickerRow.filteredOptions.length + " / " + fontPickerRow.options.length)
                    : (fontPickerRow.options.length + " fonts")
                color: Theme.textMuted
                font.family: Theme.monoFamily
                font.pixelSize: Theme.fontSizeSmall - 1
            }
        }

        PanelMessage {
            width: parent.width
            visible: fontPickerRow.open && fontPickerRow.filteredOptions.length === 0
            text: "No fonts match \"" + fontPickerRow.searchQuery.trim() + "\"."
        }

        Item {
            width: parent.width
            height: Math.min(fontList.contentHeight, 220)
            visible: fontPickerRow.open && fontPickerRow.filteredOptions.length > 0

            WheelScroller {
                anchors.fill: parent
                target: fontList
            }

            ListView {
                id: fontList

                anchors.fill: parent
                clip: true
                spacing: 2
                interactive: false
                cacheBuffer: 120
                model: fontPickerRow.filteredOptions

                onVisibleChanged: {
                    if (fontList.visible && fontPickerRow.searchQuery.trim() === "")
                        fontList.positionViewAtIndex(Math.max(fontPickerRow.filteredOptions.indexOf(fontPickerRow.current), 0), ListView.Center);
                }

                delegate: Rectangle {
                    id: option

                    required property string modelData

                    readonly property bool chosen: option.modelData === fontPickerRow.current

                    width: fontList.width
                    height: 30
                    radius: Theme.radius
                    color: {
                        if (optionMouse.containsPress)
                            return Theme.fillPressed;
                        if (optionMouse.containsMouse)
                            return Theme.fillHover;
                        return option.chosen ? Theme.fillTrack : "transparent";
                    }

                    Text {
                        id: nameText

                        anchors.left: parent.left
                        anchors.right: sampleText.left
                        anchors.leftMargin: 9
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter

                        textFormat: Text.PlainText
                        text: option.modelData
                        color: option.chosen ? Theme.textPrimary : Theme.textSecondary
                        font.family: option.modelData
                        font.pixelSize: Theme.fontSizeSmall + 1
                        elide: Text.ElideRight
                    }

                    Text {
                        id: sampleText

                        anchors.right: optionCheck.visible ? optionCheck.left : parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter

                        textFormat: Text.PlainText
                        text: "Aa Bb 123"
                        color: option.chosen ? Theme.textSecondary : Theme.textMuted
                        font.family: option.modelData
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    IconText {
                        id: optionCheck

                        anchors.right: parent.right
                        anchors.rightMargin: 9
                        anchors.verticalCenter: parent.verticalCenter

                        fillBarHeight: false
                        visible: option.chosen
                        text: Glyphs.check
                        color: Theme.accent
                        font.pixelSize: 10
                    }

                    MouseArea {
                        id: optionMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            fontPickerRow.open = false;
                            if (!option.chosen)
                                fontPickerRow.picked(option.modelData);
                        }
                    }
                }
            }
        }
    }
}
