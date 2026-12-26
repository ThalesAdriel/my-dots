pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import "root:/config"

// A whole screen in small. What goes in it is laid out in the pixels of the real one.
Rectangle {
    id: stage

    default property alias parts: canvas.data

    // The part whose settings are open.
    property string current: ""

    // The numbers the lock and login screens give their backdrop.
    property color backdrop: "black"
    property string wallpaper: ""
    property real dim: 0
    property int blur: 0
    property real contrast: 0
    property real vibrancy: 0

    // A part is being dragged and sits in the middle.
    property bool centred: false

    readonly property var screen: QsWindow.window ? QsWindow.window.screen : null
    readonly property int screenWidth: stage.screen ? stage.screen.width : 1920
    readonly property int screenHeight: stage.screen ? stage.screen.height : 1080
    readonly property real zoom: Math.min(stage.width / stage.screenWidth, stage.height / stage.screenHeight)
    readonly property alias canvas: canvas

    signal picked(string part)

    width: parent.width
    height: 300
    radius: Theme.radius
    color: Theme.solidCard

    Item {
        id: glass

        anchors.centerIn: parent
        width: Math.round(stage.screenWidth * stage.zoom)
        height: Math.round(stage.screenHeight * stage.zoom)
        clip: true

        Rectangle {
            anchors.fill: parent
            color: stage.backdrop
        }

        Image {
            id: picture

            anchors.fill: parent
            source: stage.wallpaper
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: glass.width
            sourceSize.height: glass.height
            asynchronous: true
            cache: false

            // Drawn by the effect below, not a second time under it.
            visible: false
        }

        MultiEffect {
            anchors.fill: parent
            source: picture
            visible: picture.status === Image.Ready
            autoPaddingEnabled: false
            blurEnabled: stage.blur > 0
            blur: 1.0
            blurMax: Math.max(2, Math.round(Math.min(stage.blur, 128) * stage.zoom))
            contrast: stage.contrast
            saturation: stage.vibrancy
        }

        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: picture.status === Image.Ready ? stage.dim : 0
        }

        MouseArea {
            anchors.fill: parent
            onClicked: stage.picked("background")
        }

        Item {
            id: canvas

            width: stage.screenWidth
            height: stage.screenHeight
            transformOrigin: Item.TopLeft
            scale: stage.zoom
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 1
            height: parent.height
            color: Theme.accent
            visible: stage.centred
        }

        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: 1
            border.color: stage.current === "background" ? Theme.accent : Theme.cardBorder
        }
    }
}
