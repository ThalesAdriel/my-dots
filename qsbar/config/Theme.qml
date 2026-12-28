pragma Singleton

import Quickshell
import QtQuick

Singleton {
    readonly property int barHeight: Settings.barHeight
    readonly property int radius: Math.round(Settings.panelRadius / 2)
    readonly property bool squareCorners: Settings.panelRadius <= 0

    function pill(size: real): real {
        return squareCorners ? 0 : size / 2;
    }

    readonly property int hoverRadius: Settings.hoverRadius
    readonly property int moduleSpacing: Settings.moduleSpacing
    readonly property int groupMargin: 8

    readonly property color barBaseColor: Settings.barColor
    readonly property color barBackground: Qt.rgba(barBaseColor.r, barBaseColor.g, barBaseColor.b, Settings.barOpacity)

    readonly property color textPrimary: "#ffffff"
    readonly property color textSecondary: Qt.rgba(1, 1, 1, 0.55)
    readonly property color textMuted: Qt.rgba(1, 1, 1, 0.28)

    readonly property color fillHover: Qt.rgba(0.784, 0.784, 0.784, Settings.hoverOpacity)
    readonly property color fillPressed: Qt.rgba(0.784, 0.784, 0.784, Math.min(Settings.hoverOpacity + 0.15, 1))
    readonly property color fillTrack: Qt.rgba(1, 1, 1, 0.12)
    readonly property color skeletonFill: Qt.rgba(1, 1, 1, 0.09)

    readonly property color accent: Settings.accentColor
    readonly property color urgent: "#e01b24"

    readonly property color surfaceBase: Settings.surfaceColor
    readonly property color popupTint: Qt.lighter(surfaceBase, 1.35)
    readonly property color popupBackground: Qt.rgba(popupTint.r, popupTint.g, popupTint.b, Settings.panelOpacity)

    // Lifted by laying white over the surface rather than with Qt.lighter.
    readonly property color cardTint: Qt.tint(surfaceBase, Qt.rgba(1, 1, 1, 0.08))
    readonly property color cardBackground: Qt.rgba(cardTint.r, cardTint.g, cardTint.b, Math.min(Settings.panelOpacity + 0.06, 1))

    // Opaque: the settings sheet covers what is under it, and a window preview in the overview carries its own alpha.
    readonly property color solidBackground: Qt.rgba(surfaceBase.r, surfaceBase.g, surfaceBase.b, 1)
    readonly property color solidCard: Qt.rgba(cardTint.r, cardTint.g, cardTint.b, 1)
    readonly property string barLayerNamespace: {
        if (Settings.panelBlur)
            return "qsbar-blur-popups";
        return Settings.barBlur ? "qsbar-blur" : "qsbar";
    }
    readonly property string panelLayerNamespace: Settings.panelBlur ? "qsbar-blur" : "qsbar"

    // The panels welded to the bar bring their own entrance, sliding down out from under it behind their own clip.
    readonly property string popupLayerNamespace: Settings.panelBlur ? "qsbar-blur-panel" : "qsbar-panel"

    // The toasts that hang from the bar have its blur, and their own name because their surface is as wide as the screen and has to appear in place.
    readonly property string toastLayerNamespace: Settings.panelBlur || Settings.barBlur ? "qsbar-blur-toast" : "qsbar-toast"

    readonly property color cardBorder: Qt.rgba(1, 1, 1, 0.18)
    readonly property int cardRadius: Settings.panelRadius


    // Enumerating every installed font is not cheap and seven lists below ask the same question.
    readonly property var installedFamilies: Qt.fontFamilies()

    function resolveFamily(candidates: var): string {
        for (const candidate of candidates) {
            if (installedFamilies.indexOf(candidate) !== -1)
                return candidate;
        }
        return "";
    }

    readonly property string sansFamily: resolveFamily(["Segoe UI", "Ubuntu", "Cantarell", "Noto Sans", "DejaVu Sans"])
    readonly property string monoFamily: resolveFamily(["JetBrainsMono Nerd Font", "JetBrains Mono", "Ubuntu Mono", "Noto Sans Mono", "DejaVu Sans Mono"])
    readonly property string iconFamily: resolveFamily(["Font Awesome 7 Free Solid", "Font Awesome 6 Free Solid", "Font Awesome 7 Free", "Font Awesome 6 Free", "Font Awesome 5 Free", "Symbols Nerd Font", "JetBrainsMono Nerd Font"])

    // Font Awesome Free splits Brands off into its own family, and only the bluetooth glyph needs it.
    readonly property string brandFamily: resolveFamily(["Font Awesome 7 Brands Regular", "Font Awesome 7 Brands", "Font Awesome 6 Brands Regular", "Font Awesome 6 Brands", "Font Awesome 5 Brands Regular", "Font Awesome 5 Brands", "Symbols Nerd Font"])
    readonly property string glyphFamily: resolveFamily(["Noto Sans CJK JP", "Noto Sans CJK SC", "Source Han Sans", "Noto Serif CJK JP", "WenQuanYi Zen Hei"])

    readonly property int fontSize: 13
    readonly property int fontSizeSmall: 11
    readonly property int fontWeightNormal: Font.DemiBold
    readonly property int fontWeightStrong: Font.Bold
    readonly property int iconSize: Settings.iconSize

    // The breathing room around every bar icon: the padding of its button, and the slack of its slot.
    readonly property int iconPadding: Settings.iconPadding
    readonly property int iconSlack: Settings.iconPadding + 3

    // The padding that puts text as far from an icon as another icon would be, less the pixel digits bring along.
    readonly property int textPadding: iconPadding + Math.round(iconSlack / 2) - 1

    readonly property int glyphSize: Settings.iconSize + 1

    readonly property int durationFast: 120
    readonly property int durationBase: 260
    readonly property int durationSlow: 420
    readonly property int durationDrawer: 600

    readonly property var easingCurve: [0.165, 0.84, 0.44, 1.0, 1.0, 1.0]
}
