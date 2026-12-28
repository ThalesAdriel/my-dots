pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/config"

// Which version of the dots this is, as install.sh left it written, and what came out after it. Nothing runs by itself:
// it looks when Settings opens, and asks the network once a day at most.
Singleton {
    id: root

    // The commit installed, its date, and the folder it was installed from.
    property string version: ""
    property string date: ""
    property string clone: ""

    // What is new since then, as { kind, text }, and why it cannot be told, "" while it can.
    property var changes: []
    property string problem: ""

    readonly property bool available: root.changes.length > 0
    readonly property bool looking: lookProcess.running

    // These are only about the repo itself, so nobody has to install them.
    readonly property var hiddenKinds: ["build", "chore", "ci", "docs", "refactor", "style", "test"]

    readonly property var problems: ({
            "none": "There is no record of what is installed. Run ./install.sh --update once from the my-dots folder.",
            "gone": "The folder it was installed from is not there anymore, or was not cloned with git.",
            "offline": "Could not reach the repository. The list may be missing the latest.",
            "branch": "The folder it was installed from is not on a branch that follows the repository.",
            "unknown": "The version installed is not in the repository anymore."
        })

    // Settings was opened.
    function opened(): void {
        if (Settings.updateCheck)
            root.look(Math.abs(Date.now() - Settings.updateCheckedAt) > 20 * 3600000);
    }

    function look(online: bool): void {
        if (lookProcess.running)
            return;
        lookProcess.command = ["sh", "-c", root.script, "qsbar-updates", online ? "yes" : "no"];
        lookProcess.running = true;
    }

    // In a terminal, as it may ask for the password and show what git or pacman have to say.
    function install(): void {
        Quickshell.execDetached(["kitty", "sh", "-c", `cd "$1" && ./install.sh --upgrade
printf "\nPress Enter to close. "
read -r _`, "qsbar-upgrade", root.clone]);
    }

    // One letter and what it is about in each line. Without a terminal, git must not stop to ask for a password.
    readonly property string script: `{ read -r commit && read -r clone; } 2>/dev/null < "\${XDG_STATE_HOME:-$HOME/.local/state}/my-dots/installed" || { echo "p none"; exit; }
echo "d $clone"
[ -n "$commit" ] && [ -e "$clone/.git" ] && cd "$clone" || { echo "p gone"; exit; }
echo "v $(git log -1 --format="%h %cs" "$commit" 2>/dev/null)"
if [ "$1" = yes ]; then
    if GIT_TERMINAL_PROMPT=0 GIT_ASKPASS=true GIT_SSH_COMMAND="\${GIT_SSH_COMMAND:-ssh} -o BatchMode=yes" timeout 30 git fetch -q 2>/dev/null; then
        echo f
    else
        echo "p offline"
    fi
fi
git rev-parse -q --verify "@{upstream}" >/dev/null 2>&1 || { echo "p branch"; exit; }
git cat-file -e "$commit" 2>/dev/null || { echo "p unknown"; exit; }
git log --no-merges --format="n %s" "$commit..@{upstream}"`

    // "feat(bar): move the clock" to { kind: "feat", text: "Move the clock" }.
    function parseChange(title: string): var {
        const match = /^([a-z]+)(?:\([^)]*\))?!?: *(.+)$/.exec(title);
        const text = match ? match[2] : title;
        return {
            kind: match ? match[1] : "",
            text: text.charAt(0).toUpperCase() + text.slice(1)
        };
    }

    function parse(output: string): void {
        const changes = [];
        let problem = "";
        for (const line of output.split("\n")) {
            const rest = line.slice(2);
            if (line.startsWith("d ")) {
                root.clone = rest;
            } else if (line.startsWith("v ")) {
                root.version = rest.split(" ")[0];
                root.date = rest.split(" ")[1] || "";
            } else if (line === "f") {
                Settings.updateCheckedAt = Date.now();
            } else if (line.startsWith("p ")) {
                problem = root.problems[rest];
            } else if (line.startsWith("n ")) {
                const change = root.parseChange(rest);
                if (root.hiddenKinds.indexOf(change.kind) === -1)
                    changes.push(change);
            }
        }
        root.problem = problem;
        root.changes = changes;
    }

    Process {
        id: lookProcess

        stdout: StdioCollector {
            onStreamFinished: root.parse(this.text)
        }
    }
}
