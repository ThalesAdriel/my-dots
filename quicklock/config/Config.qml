pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME") || "/home"
    readonly property string user: Quickshell.env("USER") || Quickshell.env("LOGNAME") || "user"
    readonly property string dir: (Quickshell.env("XDG_CONFIG_HOME") || (root.home + "/.config")) + "/quicklock"

    function expand(value) {
        if (!value || value.length === 0)
            return "";
        const path = value.startsWith("file://") ? value.slice(7) : value;
        const full = path.startsWith("~/") ? root.home + path.slice(1) : path;
        return full.startsWith("/") ? full : "";
    }

    function push(list, value) {
        const url = root.expand(value);
        if (url.length > 0 && list.indexOf(url) === -1)
            list.push(url);
    }

    readonly property var wallpaperPaths: {
        const list = [];
        root.push(list, Quickshell.env("QUICKLOCK_WALLPAPER"));
        root.push(list, settings.wallpaper);
        root.push(list, root.dir + "/wallpaper");
        return list;
    }

    readonly property var avatarPaths: {
        const list = [];
        root.push(list, Quickshell.env("QUICKLOCK_AVATAR"));
        root.push(list, settings.avatar);
        root.push(list, root.dir + "/avatar");
        root.push(list, root.dir + "/avatar.png");
        root.push(list, root.dir + "/avatar.jpg");
        root.push(list, root.home + "/.face");
        root.push(list, root.home + "/.face.icon");
        root.push(list, "/var/lib/AccountsService/icons/" + root.user);
        return list;
    }

    readonly property string wallpaper: wallpaperPick.result.length > 0 ? "file://" + wallpaperPick.result : ""
    readonly property string avatar: avatarPick.result.length > 0 ? "file://" + avatarPick.result : ""

    readonly property string pamConfig: Quickshell.env("QUICKLOCK_PAM") || settings.pam || "login"

    readonly property color background: "#181818"
    readonly property color text: "#d7e4ef"
    readonly property color entryBackground: "#11111d25"
    readonly property color entryBorder: "#55919091"
    readonly property color entryText: "#d7e4ef"
    readonly property color capsColor: "#f2b8b5"
    readonly property color failColor: "#cc2222"
    readonly property color checkColor: "#cc8822"

    readonly property string fontFamily: "Rubik"
    readonly property string fontFamilyClock: "Space Grotesk"
    readonly property string fontFamilySymbols: "Material Symbols Rounded"
    readonly property string fontFamilyIcons: settings.iconFont

    readonly property int clockSize: Math.max(24, Math.min(200, settings.clockSize))
    readonly property int dateSize: 17
    readonly property int userSize: 20
    readonly property int statusSize: 14
    readonly property int caffeineSize: 18

    readonly property string timeFormat: settings.timeFormat
    readonly property string dateFormat: settings.dateFormat

    // Qt reads anything between single quotes as literal text.
    function showsSeconds(format) {
        return format.replace(/'[^']*'/g, "").indexOf("s") !== -1;
    }

    // What the clock has to tick at.
    readonly property bool secondsVisible: root.showsSeconds(root.timeFormat) || root.showsSeconds(root.dateFormat)

    // Right of the centre of the screen and up from it, the user from the bottom edge.
    readonly property int clockX: settings.clockX
    readonly property int clockOffset: settings.clockOffset
    readonly property int dateGap: Math.round(root.clockSize * 12 / 13)
    readonly property int avatarX: settings.avatarX
    readonly property int avatarOffset: settings.avatarOffset
    readonly property int fieldX: settings.fieldX
    readonly property int fieldOffset: settings.fieldOffset
    readonly property int userX: settings.userX
    readonly property int userOffset: settings.userOffset
    readonly property int userGap: 14

    // The middle of the battery and of the coffee as a fraction of the screen, or -1 for their own corner.
    readonly property real batteryX: settings.batteryX
    readonly property real batteryY: settings.batteryY
    readonly property real caffeineX: settings.caffeineX
    readonly property real caffeineY: settings.caffeineY
    readonly property int statusMarginX: 30
    readonly property int statusMarginY: 30

    readonly property int fieldWidth: 250
    readonly property int fieldHeight: 50
    readonly property int outlineThickness: 2
    readonly property int dotSize: Math.round(root.fieldHeight * 0.2 / 2) * 2
    readonly property int dotSpacing: Math.floor(root.dotSize * 0.3)
    readonly property int hintSize: Math.round(root.fieldHeight * 0.3)

    readonly property int rounding: settings.rounding
    readonly property int dotRounding: settings.dotRounding
    readonly property int avatarRounding: settings.avatarRounding

    function radius(value, size) {
        if (value < 0)
            return size / 2;
        return Math.min(value, size / 2);
    }

    // Placed on one screen and shown on all of them, so nothing ends up past the edge of a smaller one.
    function inside(offset, size, room) {
        const most = Math.max(0, (room - size) / 2);
        return Math.round(Math.max(-most, Math.min(most, offset)));
    }

    function place(fraction, size, room, home) {
        return fraction < 0 ? home : Math.round(Math.max(0, Math.min(room - size, fraction * room - size / 2)));
    }

    readonly property string placeholderText: "<i>Input Password...</i>"
    readonly property string failPrefix: "Authentication failed"

    readonly property string caffeineIcon: settings.caffeineIcon
    readonly property bool caffeineDefault: settings.caffeine

    readonly property int fadeTimeout: 2000
    readonly property int fadeDuration: 180

    readonly property int avatarSize: settings.avatarSize
    readonly property int avatarRing: 2

    readonly property real dim: settings.dim
    readonly property int blurRadius: settings.blur
    readonly property real contrast: settings.contrast
    readonly property real vibrancy: settings.vibrancy

    readonly property int animFast: 100
    readonly property int animNormal: 200

    PathPicker {
        id: wallpaperPick
        candidates: root.wallpaperPaths
        // The one of the desktop.
        otherwise: "awww query 2>/dev/null | sed -n 's/.*currently displaying: image: //p' | head -n 1 | tr -d '\\n'"
    }

    PathPicker {
        id: avatarPick
        candidates: root.avatarPaths
    }

    FileView {
        id: file

        path: root.dir + "/quicklock.json"
        blockLoading: true
        printErrors: false
        watchChanges: true

        onFileChanged: file.reload()

        // Mirrored in qsbar/services/LockConfig.qml, which writes this file; a key added here goes there too.
        adapter: JsonAdapter {
            id: settings

            property string wallpaper: ""
            property string avatar: ""
            property string pam: "login"
            property string timeFormat: "HH:mm"
            property string dateFormat: "dddd, MMMM dd"
            property real dim: 0.34
            property int blur: 56
            property real contrast: -0.11
            property real vibrancy: 0.17
            property int clockSize: 65
            property int clockX: 0
            property int clockOffset: 300
            property int avatarSize: 82
            property int avatarX: 0
            property int avatarOffset: 130
            property int fieldX: 0
            property int fieldOffset: 20
            property int userX: 0
            property int userOffset: 50
            property real batteryX: -1
            property real batteryY: -1
            property real caffeineX: -1
            property real caffeineY: -1
            property int rounding: 0
            property int dotRounding: 0
            property int avatarRounding: 0
            property string iconFont: "Font Awesome 7 Free"
            property string caffeineIcon: "\uf0f4"
            property bool caffeine: true
        }
    }
}
