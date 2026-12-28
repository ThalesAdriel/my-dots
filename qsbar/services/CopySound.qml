pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/config"

// Watches Wayland clipboard updates via `wl-paste --watch` and plays a real CC0 graphite pencil stroke (or custom audio file).
Singleton {
    id: root

    readonly property bool enabled: Settings.copySoundEnabled !== undefined ? Boolean(Settings.copySoundEnabled) : false

    readonly property real volume: {
        const raw = Settings.copySoundVolume;
        if (typeof raw === "number" && !isNaN(raw)) {
            const normalized = raw > 1 ? raw / 100.0 : raw;
            return Math.max(0, Math.min(1, normalized));
        }
        return 0.45;
    }

    readonly property var presets: ["pencil", "custom"]

    readonly property string preset: {
        const raw = Settings.copySoundPreset;
        if (typeof raw === "string" && (raw === "pencil" || raw === "custom"))
            return raw;
        return "pencil";
    }

    readonly property bool varyPitch: Settings.copySoundVaryPitch !== undefined ? Boolean(Settings.copySoundVaryPitch) : false

    readonly property string customPath: {
        const raw = Settings.copySoundCustomPath;
        if (typeof raw !== "string")
            return "";
        const trimmed = raw.trim();
        if (trimmed === "")
            return "";
        const home = Quickshell.env("HOME") || "";
        if (trimmed === "~")
            return home;
        if (trimmed.startsWith("~/"))
            return home + trimmed.slice(1);
        return trimmed;
    }

    // Bundled CC0 1.0 graphite pencil writing stroke (OpenGameArt: AntumDeluge "Pencil Sounds").
    readonly property string pencilSoundPath: Quickshell.shellPath("assets/sounds/copy-pencil.wav")

    // Pre-rendered pitch variants for zero-latency variable pitch playback (0.90x, 0.95x, 1.00x, 1.06x, 1.12x).
    readonly property var pitchRatios: [0.90, 0.95, 1.00, 1.06, 1.12]
    readonly property var pencilPitchPaths: [
        Quickshell.cachePath("copy-pencil-p090.wav"),
        Quickshell.cachePath("copy-pencil-p095.wav"),
        root.pencilSoundPath,
        Quickshell.cachePath("copy-pencil-p106.wav"),
        Quickshell.cachePath("copy-pencil-p112.wav")
    ]

    readonly property bool active: watcher.running

    property bool primed: false
    property bool legacyCleaned: false
    property bool pitchVariantsReady: false
    property int lastPitchIndex: -1

    // Called from shell.qml Component.onCompleted so the singleton is instantiated at startup.
    function init(): void {
        root.cleanupLegacyCache();
        root.syncWatcher();
        if (root.varyPitch)
            root.ensurePitchVariants();
    }

    // Plays the currently selected copy sound immediately (works even if copySoundEnabled is off).
    function playPreview(): void {
        if (root.volume <= 0)
            return;
        if (root.varyPitch)
            root.ensurePitchVariants();
        root.play();
    }

    function nextPitchIndex(): int {
        const count = root.pitchRatios.length;
        let idx = Math.floor(Math.random() * count);
        if (count > 1 && idx === root.lastPitchIndex)
            idx = (idx + 1 + Math.floor(Math.random() * (count - 1))) % count;
        root.lastPitchIndex = idx;
        return idx;
    }

    function resolvedSoundPath(pitchIdx: int): string {
        if (root.preset === "custom" && root.customPath !== "")
            return root.customPath;
        if (root.varyPitch && root.pitchVariantsReady && pitchIdx >= 0 && pitchIdx < root.pencilPitchPaths.length)
            return root.pencilPitchPaths[pitchIdx];
        return root.pencilSoundPath;
    }

    function cleanupLegacyCache(): void {
        if (root.legacyCleaned)
            return;
        root.legacyCleaned = true;
        Quickshell.execDetached([
            "rm", "-f",
            Quickshell.cachePath("copy-sound.wav"),
            Quickshell.cachePath("copy-pencil.wav"),
            Quickshell.cachePath("copy-click.wav"),
            Quickshell.cachePath("copy-pop.wav"),
            Quickshell.cachePath("copy-v2-tink.wav"),
            Quickshell.cachePath("copy-v2-glass.wav"),
            Quickshell.cachePath("copy-v2-morse.wav"),
            Quickshell.cachePath("copy-v2-bottle.wav")
        ]);
    }

    function ensurePitchVariants(): void {
        if (!root.pitchVariantsReady && !pitchGenerator.running)
            pitchGenerator.running = true;
    }

    function syncWatcher(): void {
        if (root.enabled) {
            if (root.varyPitch)
                root.ensurePitchVariants();
            if (!watcher.running) {
                root.primed = false;
                primeTimer.restart();
                watcher.running = true;
            }
        } else {
            debounceTimer.stop();
            primeTimer.stop();
            restartTimer.stop();
            root.primed = false;
            if (watcher.running)
                watcher.running = false;
        }
    }

    function play(): void {
        if (root.volume <= 0)
            return;
        if (player.running)
            return;

        const vol = root.volume.toFixed(3);
        const paVol = String(Math.round(root.volume * 65536));
        const pitchIdx = root.varyPitch ? root.nextPitchIndex() : 2;
        const target = root.resolvedSoundPath(pitchIdx);

        // For custom files with variable pitch, use ffmpeg if available (falling back cleanly to normal playback).
        if (root.varyPitch && root.preset === "custom" && root.customPath !== "" && pitchIdx !== 2) {
            const ratio = root.pitchRatios[pitchIdx].toFixed(2);
            player.command = [
                "sh", "-c",
                "snd=\"$2\"; fallback=\"$4\"; ratio=\"$5\"; " +
                "if [ ! -r \"$snd\" ] || [ ! -s \"$snd\" ]; then snd=\"$fallback\"; fi; " +
                "[ -r \"$snd\" ] || exit 0; " +
                "if command -v ffmpeg >/dev/null 2>&1 && command -v pw-play >/dev/null 2>&1; then " +
                "  ffmpeg -v error -i \"$snd\" -af \"asetrate=44100*$ratio,aresample=44100\" -ac 1 -f wav - 2>/dev/null | pw-play --volume \"$1\" - && exit 0; " +
                "fi; " +
                "if command -v pw-play >/dev/null 2>&1; then " +
                "  exec pw-play --volume \"$1\" \"$snd\"; " +
                "elif command -v paplay >/dev/null 2>&1; then " +
                "  exec paplay --volume \"$3\" \"$snd\"; " +
                "fi",
                "qsbar-copy-sound",
                vol,
                target,
                paVol,
                root.pencilSoundPath,
                ratio
            ];
            player.running = true;
            return;
        }

        player.command = [
            "sh", "-c",
            "snd=\"$2\"; fallback=\"$4\"; " +
            "if [ ! -r \"$snd\" ] || [ ! -s \"$snd\" ]; then snd=\"$fallback\"; fi; " +
            "[ -r \"$snd\" ] || exit 0; " +
            "if command -v pw-play >/dev/null 2>&1; then " +
            "  exec pw-play --volume \"$1\" \"$snd\"; " +
            "elif command -v paplay >/dev/null 2>&1; then " +
            "  exec paplay --volume \"$3\" \"$snd\"; " +
            "fi",
            "qsbar-copy-sound",
            vol,
            target,
            paVol,
            root.pencilSoundPath
        ];
        player.running = true;
    }

    // Pure Python stdlib linear resampling of copy-pencil.wav into 4 cached pitch variants (0.90x, 0.95x, 1.06x, 1.12x).
    readonly property string pitchScript:
        "import os, struct, sys, wave\n" +
        "src = sys.argv[1]\n" +
        "targets = [(0.90, sys.argv[2]), (0.95, sys.argv[3]), (1.06, sys.argv[4]), (1.12, sys.argv[5])]\n" +
        "if not os.path.isfile(src):\n" +
        "    sys.exit(0)\n" +
        "if all(os.path.isfile(p) and os.path.getsize(p) > 44 for _, p in targets):\n" +
        "    sys.exit(0)\n" +
        "with wave.open(src, 'rb') as wf:\n" +
        "    ch, sw, sr, nf = wf.getnchannels(), wf.getsampwidth(), wf.getframerate(), wf.getnframes()\n" +
        "    raw = wf.readframes(nf)\n" +
        "if ch != 1 or sw != 2 or nf < 2:\n" +
        "    sys.exit(0)\n" +
        "samples = struct.unpack('<' + str(nf) + 'h', raw)\n" +
        "for ratio, dst in targets:\n" +
        "    if os.path.isfile(dst) and os.path.getsize(dst) > 44:\n" +
        "        continue\n" +
        "    os.makedirs(os.path.dirname(dst), exist_ok=True)\n" +
        "    out_n = max(1, int(nf / ratio))\n" +
        "    frames = bytearray()\n" +
        "    for i in range(out_n):\n" +
        "        pos = i * ratio\n" +
        "        idx = int(pos)\n" +
        "        frac = pos - idx\n" +
        "        s0 = samples[idx] if idx < nf else 0\n" +
        "        s1 = samples[idx + 1] if (idx + 1) < nf else s0\n" +
        "        v = max(-32767, min(32767, int(s0 + (s1 - s0) * frac)))\n" +
        "        frames.extend(struct.pack('<h', v))\n" +
        "    tmp = dst + '.tmp'\n" +
        "    with wave.open(tmp, 'wb') as out:\n" +
        "        out.setnchannels(1)\n" +
        "        out.setsampwidth(2)\n" +
        "        out.setframerate(sr)\n" +
        "        out.writeframes(frames)\n" +
        "    os.replace(tmp, dst)\n"

    Process {
        id: pitchGenerator

        command: [
            "python3", "-c", root.pitchScript,
            root.pencilSoundPath,
            root.pencilPitchPaths[0],
            root.pencilPitchPaths[1],
            root.pencilPitchPaths[3],
            root.pencilPitchPaths[4]
        ]
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0)
                root.pitchVariantsReady = true;
        }
    }

    Process {
        id: watcher

        // It would go on watching after the bar is gone.
        command: ["setpriv", "--pdeathsig", "TERM", "wl-paste", "--watch", "printf", "clip\\n"]

        stdout: SplitParser {
            onRead: {
                if (root.enabled && root.primed)
                    debounceTimer.restart();
            }
        }

        onExited: (exitCode, exitStatus) => {
            root.primed = false;
            if (root.enabled)
                restartTimer.restart();
        }
    }

    Process {
        id: player
    }

    // wl-paste --watch emits once immediately on startup for existing clipboard contents; ignore that initial event.
    Timer {
        id: primeTimer

        interval: 400
        onTriggered: {
            if (root.enabled && watcher.running)
                root.primed = true;
        }
    }

    // Debounce rapid clipboard updates (e.g. apps writing multiple MIME formats sequentially).
    Timer {
        id: debounceTimer

        interval: 180
        onTriggered: {
            if (root.enabled)
                root.play();
        }
    }

    // Gentle backoff if wl-paste exits unexpectedly while still enabled.
    Timer {
        id: restartTimer

        interval: 5000
        onTriggered: root.syncWatcher()
    }

    onEnabledChanged: root.syncWatcher()
    onVaryPitchChanged: {
        if (root.varyPitch)
            root.ensurePitchVariants();
    }

    Component.onCompleted: {
        root.cleanupLegacyCache();
        root.syncWatcher();
        if (root.varyPitch)
            root.ensurePitchVariants();
    }
}
