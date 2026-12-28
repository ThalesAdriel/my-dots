import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import "root:/config"
import "root:/services"

// What the media, volume and brightness keys talk to.
// One scope at the root rather than inside Bar, which Variants builds once per screen.
Scope {
    id: root

    // Five percent a press, and a ceiling of one. The panel goes past it, and up there a press only does not go further.
    readonly property real step: 0.05
    readonly property real maximum: 1.0

    // A held key repeats up to 35 times a second, which would go from silent to the ceiling in half a second.
    readonly property int stepInterval: 50

    // The brightness goes ten at a time.
    readonly property int dimInterval: 100
    property double steppedAt: 0

    // Looked for before the first press.
    readonly property var screens: Brightness.screens

    // Some laptops report the two brightness keys swapped, which Settings -> Keyboard undoes.
    property bool brightnessInverted: false

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property PwNode source: Pipewire.defaultAudioSource

    function audioOf(node: var): var {
        return node !== null && node.ready && node.audio !== null ? node.audio : null;
    }

    function showSink(audio: var): void {
        const level = Math.round(audio.volume * 100);
        if (audio.muted) {
            Notifications.showKey("audio-volume-muted", "Volume: Muted");
            return;
        }

        Notifications.showKey(level === 0 ? "audio-volume-muted" : level < 50 ? "audio-volume-low" : "audio-volume-high", "Volume: " + level + "%");
        // One at a time, so a held key does not play over itself.
        sound.running = true;
    }

    // Changing the volume also unmutes.
    function nudge(node: var, steps: int): void {
        const audio = root.audioOf(node);
        if (audio === null || Date.now() - root.steppedAt < root.stepInterval)
            return;

        root.steppedAt = Date.now();
        audio.muted = false;
        audio.volume = Math.min(Math.max(audio.volume + steps * root.step, 0), Math.max(root.maximum, audio.volume));
        root.showSink(audio);
    }

    function toggleMute(node: var): void {
        const audio = root.audioOf(node);
        if (audio === null)
            return;

        audio.muted = !audio.muted;
        root.showSink(audio);
    }

    function toggleMicrophone(node: var): void {
        const audio = root.audioOf(node);
        if (audio === null)
            return;

        audio.muted = !audio.muted;
        if (audio.muted)
            Notifications.showKey("microphone-sensitivity-muted", "Microphone: Muted");
        else
            Notifications.showKey("audio-input-microphone", "Microphone: " + Math.round(audio.volume * 100) + "%");
    }

    function dim(direction: int): void {
        if (root.screens.length === 0 || Date.now() - root.steppedAt < root.dimInterval)
            return;

        root.steppedAt = Date.now();
        Brightness.step(root.brightnessInverted ? -direction : direction);
        Notifications.showKey("display-brightness", "Brightness: " + root.screens[0].level + "%");
    }

    // canTogglePlaying and friends are the player saying whether it will listen.
    function playPause(): void {
        if (root.player && root.player.canTogglePlaying)
            root.player.togglePlaying();
    }

    function next(): void {
        if (root.player && root.player.canGoNext)
            root.player.next();
    }

    function previous(): void {
        if (root.player && root.player.canGoPrevious)
            root.player.previous();
    }

    // The player the bar itself would be showing: whatever is playing, else the first one there is.
    readonly property MprisPlayer player: {
        const players = Mpris.players ? Mpris.players.values : [];
        for (const candidate of players) {
            if (candidate && candidate.playbackState === MprisPlaybackState.Playing)
                return candidate;
        }
        return players.length > 0 ? players[0] : null;
    }

    // The one line of it that matters here. All of InputConfig would have to be ready before the bar opens.
    FileView {
        id: inputFile

        path: (Quickshell.env("XDG_CONFIG_HOME") || Paths.home + "/.config") + "/hypr/hyprland/input.lua"
        watchChanges: true
        printErrors: false

        onFileChanged: inputFile.reload()
        onLoaded: root.brightnessInverted = /^-- qsbar-input:.*"invert_brightness_keys":true/m.test(inputFile.text())
    }

    PwObjectTracker {
        objects: [root.sink, root.source]
    }

    Process {
        id: sound

        command: ["sh", Paths.home + "/.config/hypr/hyprland/scripts/sounds.sh", "--volume"]
    }

    component Key: GlobalShortcut {
        appid: "qsbar"
    }

    Key {
        name: "volume-up"
        onPressed: root.nudge(root.sink, 1)
    }

    Key {
        name: "volume-down"
        onPressed: root.nudge(root.sink, -1)
    }

    Key {
        name: "volume-mute"
        onPressed: root.toggleMute(root.sink)
    }

    Key {
        name: "microphone-mute"
        onPressed: root.toggleMicrophone(root.source)
    }

    Key {
        name: "brightness-up"
        onPressed: root.dim(1)
    }

    Key {
        name: "brightness-down"
        onPressed: root.dim(-1)
    }

    Key {
        name: "media-play-pause"
        onPressed: root.playPause()
    }

    Key {
        name: "media-next"
        onPressed: root.next()
    }

    Key {
        name: "media-previous"
        onPressed: root.previous()
    }

    IpcHandler {
        target: "media"

        function playPause(): void {
            root.playPause();
        }

        function next(): void {
            root.next();
        }

        function previous(): void {
            root.previous();
        }

        // Every player the bar can see, what each will accept, and which one a key goes to (marked *).
        function status(): string {
            const players = Mpris.players ? Mpris.players.values : [];
            if (players.length === 0)
                return "no players";

            return players.map(player => {
                const accepts = [player.canTogglePlaying ? "toggle" : "", player.canGoNext ? "next" : "", player.canGoPrevious ? "previous" : ""].filter(flag => flag !== "").join(" ");
                const mark = player === root.player ? "*" : " ";
                return mark + " " + player.identity + " (" + player.dbusName + ") " + (player.isPlaying ? "playing" : "not playing") + " | accepts: " + (accepts || "nothing");
            }).join("\n");
        }
    }
}
