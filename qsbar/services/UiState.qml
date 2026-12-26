pragma Singleton

import Quickshell

Singleton {
    property bool controlCenterOpen: false

    property bool settingsOpen: false

    // Opens Settings on one of its pages, or on the last one with "".
    signal settingsAsked(string page)

    // The workspace overview, which covers the whole output while it is up.
    property bool overviewOpen: false

    // Whether anything on screen is waiting to be typed into.
    property bool keyboardCapture: false
}
