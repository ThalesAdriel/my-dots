pragma Singleton

import Quickshell

// Paths the way they are typed in the settings fields.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME") || "/home"

    // ~, $HOME and ${HOME} at the start become the home folder, alone or followed by a path.
    function expand(path: string): string {
        return path.trim().replace(/^(~|\$HOME|\$\{HOME\})(?=\/|$)/, () => root.home);
    }
}
