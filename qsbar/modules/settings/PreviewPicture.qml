import QtQuick
import QtQuick.Effects

// An avatar with its corners cut.
Item {
    id: root

    property alias source: photo.source
    property alias radius: mask.radius
    readonly property bool ready: photo.status === Image.Ready

    Image {
        id: photo

        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 240
        sourceSize.height: 240
        asynchronous: true
        cache: false
        visible: false
    }

    Rectangle {
        id: mask

        anchors.fill: parent
        color: "white"
        visible: false
        layer.enabled: true
        layer.smooth: true
    }

    MultiEffect {
        anchors.fill: parent
        source: photo
        visible: root.ready
        maskEnabled: true
        maskSource: mask
    }
}
