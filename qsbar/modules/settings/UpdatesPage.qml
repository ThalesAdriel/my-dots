pragma ComponentBehavior: Bound

import QtQuick
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: updatesPage

    // A list longer than this says nothing more.
    readonly property int most: 15

    readonly property var kinds: ({
            "feat": "New",
            "fix": "Fixed",
            "perf": "Faster"
        })

    spacing: 18

    Component.onCompleted: {
        if (Updates.version === "")
            Updates.look(false);
    }

    Group {
        title: "Version"

        Item {
            id: installedRow

            readonly property bool hit: Updates.version !== "" && SettingsContext.shows(installedRow, "installed version")

            width: parent.width
            height: 34
            visible: installedRow.hit

            RowLabel {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "Installed"
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: Updates.version + "  ·  " + Updates.date
                textFormat: Text.PlainText
                color: Theme.textPrimary
                font.family: Theme.monoFamily
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        PanelMessage {
            width: parent.width
            visible: Updates.problem !== "" && !SettingsContext.searching
            warning: true
            text: Updates.problem
        }

        PanelMessage {
            width: parent.width
            visible: Updates.problem === "" && !Updates.available && Settings.updateCheckedAt > 0 && !SettingsContext.searching
            text: "Nothing new as of " + Qt.formatDateTime(new Date(Settings.updateCheckedAt), "d MMMM, ") + Qt.formatTime(new Date(Settings.updateCheckedAt), Settings.clockUse12Hour ? "h:mm AP" : "HH:mm") + "."
        }

        ButtonRow {
            label: Updates.looking ? "Looking for a new version..." : "Look for a new version"
            enabledAction: !Updates.looking
            onTriggered: Updates.look(true)
        }

        ToggleRow {
            label: "Look for one when Settings opens, once a day"
            checked: Settings.updateCheck
            onToggled: Settings.updateCheck = !Settings.updateCheck
        }
    }

    Group {
        title: "What is new"
        shown: Updates.available

        Repeater {
            model: Updates.changes.slice(0, updatesPage.most)

            delegate: Item {
                id: change

                required property var modelData

                width: parent.width
                height: Math.max(changeText.implicitHeight + 8, 26)
                visible: !SettingsContext.searching

                Text {
                    id: changeKind

                    width: 52
                    anchors.left: parent.left
                    anchors.top: changeText.top
                    text: updatesPage.kinds[change.modelData.kind] || ""
                    color: Theme.textMuted
                    font.family: Theme.sansFamily
                    font.pixelSize: Theme.fontSizeSmall
                }

                Text {
                    id: changeText

                    anchors.left: changeKind.right
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: change.modelData.text
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Theme.textPrimary
                    font.family: Theme.sansFamily
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        PanelMessage {
            width: parent.width
            visible: Updates.changes.length > updatesPage.most && !SettingsContext.searching
            text: "And " + (Updates.changes.length - updatesPage.most) + " more."
        }

        ButtonRow {
            applies: Updates.available
            label: "Update now"
            onTriggered: Updates.install()
        }

        PanelMessage {
            width: parent.width
            visible: !SettingsContext.searching
            text: "Opens a terminal with ./install.sh --upgrade, which keeps your settings and user.lua, and a backup of what it replaces."
        }
    }

    Group {
        title: "Welcome"

        ButtonRow {
            label: "Show the first steps again"
            onTriggered: UiState.settingsAsked("welcome")
        }
    }
}
