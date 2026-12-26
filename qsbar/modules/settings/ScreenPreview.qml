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

    // A part is being dragged and sits in the middle, from side to side or from top to bottom.
    property bool centred: false
    property bool level: false

    readonly property var screen: QsWindow.window ? QsWindow.window.screen : null
    readonly property int screenWidth: stage.screen ? stage.screen.width : 1920
    readonly property int screenHeight: stage.screen ? stage.screen.height : 1080
    readonly property real zoom: Math.min(stage.width / stage.screenWidth, stage.height / stage.screenHeight)
    readonly property alias canvas: canvas

    signal picked(string part)

    // Where something starts on one side of the screen, as both screens work it out: `fraction` is its middle, or -1 for `home`.
    function spot(fraction: real, size: real, room: real, home: real): real {
        return fraction < 0 ? home : Math.round(Math.max(0, Math.min(room - size, fraction * room - size / 2)));
    }

    // Fine enough for every pixel of an 8K screen.
    function fraction(middle: real, room: real): real {
        return Math.round(middle / room * 10000) / 10000;
    }

    // As much of the window as leaves room for the rows under it.
    width: parent.width
    height: Math.max(240, Math.round((QsWindow.window ? QsWindow.window.height : 640) * 0.47))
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
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 1
            color: Theme.accent
            visible: stage.level
        }

        Rectangle {
            anchors.fill: parent
            color: "transparent"
            border.width: 1
            border.color: stage.current === "background" ? Theme.accent : Theme.cardBorder
        }
    }
}
