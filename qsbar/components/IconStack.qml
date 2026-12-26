import QtQuick
import "root:/config"

// As wide as the icon in it and not a fixed size, so the gap between two icons is the same whatever they are.
Item {
    id: root

    default property alias content: holder.data

    // The widest glyph shown here, so the bar stays put when the icon changes.
    property alias glyph: metrics.text
    property alias glyphFamily: metrics.font.family
    property real glyphSize: Theme.iconSize
    property int iconWidth: Math.round(metrics.tightBoundingRect.width * root.glyphScale)

    readonly property real glyphScale: root.glyphSize / metrics.font.pixelSize

    implicitWidth: root.iconWidth + Theme.iconSlack
    implicitHeight: Theme.barHeight
    height: Theme.barHeight

    // Measured large, because at the size of the bar the bounds come rounded up to whole pixels.
    TextMetrics {
        id: metrics

        font.family: Theme.iconFamily
        font.weight: Font.Black
        font.pixelSize: 200
    }

    Item {
        id: holder

        // Fonts do not always draw a glyph in the middle of its own box.
        x: Math.round((metrics.advanceWidth / 2 - metrics.tightBoundingRect.x - metrics.tightBoundingRect.width / 2) * root.glyphScale)
        width: root.width
        height: root.height
    }
}
