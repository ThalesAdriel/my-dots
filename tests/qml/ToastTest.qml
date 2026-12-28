import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Wayland
import "root:/modules"
import "root:/services"

// Opens a critical toast, puts a normal one under it and takes the critical one away, with a picture of each.
ShellRoot {
    id: root

    readonly property var window: popups.window
    property var outline: null
    property var held: null

    component Toast: QtObject {
        property string summary: ""
        property int urgency: NotificationUrgency.Normal
        readonly property string body: ""
        readonly property string image: ""
        readonly property string appIcon: ""
        readonly property string appName: ""
        readonly property string desktopEntry: ""
        readonly property var actions: []
        readonly property int expireTimeout: 0
    }

    Toast {
        id: critical

        summary: "critical"
        urgency: NotificationUrgency.Critical
    }

    Toast {
        id: normal

        summary: "normal"
    }

    // The test puts the property in, as the window is not in reach from outside.
    NotificationPopups {
        id: popups
    }

    // The root of a window cannot be drawn to a picture, so everything in it goes into this.
    Component {
        id: holder

        Item {
            anchors.fill: parent
        }
    }

    function picture(name: string): void {
        const said = [name, root.window.width, root.window.height, root.outline.visible, root.window.WlrLayershell.namespace, root.window.margins.top, root.window.screen.name].join(" ");
        root.held.grabToImage(result => {
            result.saveToFile(Quickshell.env("TEST_IMAGES") + "/" + name + ".ppm");
            console.log("PICTURE " + said);
        });
    }

    FrameAnimation {
        running: root.window !== null
        onTriggered: {
            if (!root.held) {
                const items = Array.from(root.window.contentItem.children);
                root.held = holder.createObject(root.window.contentItem);
                for (const item of items)
                    item.parent = root.held;
                root.outline = items.find(item => item.block !== undefined);
            }
            console.log("FRAME " + [Notifications.popups.length, root.window.height, root.outline.block.height, root.outline.visible ? root.outline.opacity : 0].join(" "));
        }
    }

    SequentialAnimation {
        running: true

        PauseAnimation {
            duration: 300
        }
        ScriptAction {
            script: Notifications.pushPopup(critical)
        }
        PauseAnimation {
            duration: 900
        }
        ScriptAction {
            script: root.picture("alone")
        }
        PauseAnimation {
            duration: 200
        }
        ScriptAction {
            script: Notifications.pushPopup(normal)
        }
        PauseAnimation {
            duration: 700
        }
        ScriptAction {
            script: root.picture("both")
        }
        PauseAnimation {
            duration: 200
        }
        ScriptAction {
            script: Notifications.removePopup(critical)
        }
        PauseAnimation {
            duration: 400
        }
        ScriptAction {
            script: root.picture("normal")
        }
        PauseAnimation {
            duration: 300
        }
        ScriptAction {
            script: {
                console.log("RESULT ok");
                Qt.exit(0);
            }
        }
    }
}
