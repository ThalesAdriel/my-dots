// Draws once, in a window of one pixel, with every shader the bar has, and leaves.
// The NVIDIA driver never gives back the ~55 MB its compiler takes: this way it takes them here, and
// the bar finds the shaders ready on disk.

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland

ShellRoot {
    PanelWindow {
        id: root

        anchors.top: true
        implicitWidth: 1
        implicitHeight: 1
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        mask: Region {
        }
        WlrLayershell.layer: WlrLayer.Background
        WlrLayershell.namespace: "qsbar-shaders"

        // Upright they are drawn in one go, turned one by one, and each way has its own shader.
        Repeater {
            model: [0, 10]

            Item {
                required property int modelData

                rotation: modelData

                Rectangle {
                    width: 20
                    height: 20
                    radius: 5
                }

                Text {
                    text: "a"
                }

                Text {
                    text: "a"
                    renderType: Text.NativeRendering
                }
            }
        }

        // An emoji brings its own colours.
        Text {
            text: "😀"
            renderType: Text.NativeRendering
        }

        // Square and opaque needs no smooth edge.
        Rectangle {
            width: 20
            height: 20
        }

        Shape {
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: "red"
                fillColor: "red"

                PathSvg {
                    path: "M 0 0 H 20 A 9 9 0 0 1 9 20 Z"
                }
            }
        }

        Rectangle {
            id: picture

            width: 20
            height: 20
            layer.enabled: true
        }

        ShaderEffectSource {
            width: 20
            height: 20
            sourceItem: picture
            opacity: 0.5
        }

        MultiEffect {
            anchors.fill: picture
            source: picture
            maskEnabled: true
            maskSource: picture
        }

        // The wider the blur, the more pictures its shader mixes.
        Repeater {
            model: [2, 8, 16, 32, 64]

            MultiEffect {
                required property int modelData

                anchors.fill: picture
                source: picture
                blurEnabled: true
                blur: 1
                blurMax: modelData
            }
        }

        FrameAnimation {
            running: true
            onTriggered: {
                if (currentFrame > 5)
                    Qt.quit();
            }
        }
    }
}
