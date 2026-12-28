pragma Singleton

import Quickshell

Singleton {
    readonly property string volumeOff: ""
    readonly property string volumeLow: ""
    readonly property string volumeHigh: ""
    readonly property string microphone: ""
    readonly property string microphoneMuted: ""

    // The backlight, on the control center slider and on the XF86MonBrightness notification.
    readonly property string sun: ""
    readonly property string moon: ""

    readonly property string bell: ""
    readonly property string bellOff: ""
    readonly property string idleBlocked: ""
    readonly property string idleAllowed: ""
    readonly property string expand: ""
    readonly property string collapse: ""
    readonly property string angleLeft: ""
    readonly property string angleRight: ""
    readonly property string angleDown: ""
    readonly property string lock: ""
    readonly property string restart: ""
    readonly property string softRestart: ""
    readonly property string power: ""
    readonly property string xmark: ""
    readonly property string check: ""
    readonly property string gear: ""
    readonly property string comment: ""
    readonly property string play: ""
    readonly property string pause: ""
    readonly property string next: ""
    readonly property string previous: ""
    readonly property string shuffle: ""
    readonly property string repeat: ""

    // One wifi glyph for every strength.
    readonly property string wifi: ""
    readonly property string networkWired: ""
    readonly property string shield: ""
    readonly property string rotate: ""
    readonly property string eye: ""
    readonly property string eyeSlash: ""

    // Font Awesome Free keeps bluetooth in Brands rather than Solid.
    readonly property string bluetooth: ""

    // Battery, from empty to full, with the badge that goes over it.
    readonly property var batteryLevels: ["", "", "", "", ""]
    readonly property string bolt: ""
    readonly property string plug: ""
    readonly property string triangleExclamation: ""

    readonly property string gaugeHigh: ""
    readonly property string scaleBalanced: ""
    readonly property string leaf: ""

    readonly property string circle: ""

    // The settings sidebar, one per page.
    readonly property string palette: ""
    readonly property string windowMaximize: ""
    readonly property string sliders: ""
    readonly property string laptop: "\uf109"
    readonly property string desktop: ""
    readonly property string apps: ""
    // The file browser under a path field.
    readonly property string folder: ""
    readonly property string folderOpen: ""
    readonly property string arrowUp: ""
    // The swatch that opens the colour picker.
    readonly property string plus: ""

    readonly property string image: ""
    readonly property string paintbrush: ""
    readonly property string userLock: ""
    readonly property string language: ""
    readonly property string font: ""

    // The shelf.
    readonly property string file: ""
    readonly property string inbox: ""
    readonly property string copy: ""
    readonly property string trash: ""
    readonly property string openOutside: ""
    readonly property string angleUp: ""
    readonly property string download: "\uf019"
    readonly property string hand: "\uf256"

    readonly property var workspaceNumerals: ({
        "1": "一",
        "2": "二",
        "3": "三",
        "4": "四",
        "5": "五",
        "6": "六",
        "7": "七",
        "8": "八",
        "9": "九",
        "10": "十"
    })

    function workspaceLabel(workspaceId: int): string {
        const mapped = workspaceNumerals[String(workspaceId)];
        return mapped !== undefined ? mapped : String(workspaceId);
    }
}
