pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/config"

// Blue-light filter driven by hyprsunset, debounced. Only a schedule needs a clock, which ticks once a minute.
Singleton {
    id: root

    readonly property int minTemperature: 2500
    readonly property int maxTemperature: 6500

    readonly property bool enabled: Settings.nightLightEnabled
    readonly property int temperature: root.clampTemperature(Settings.nightLightTemperature)

    // Settings.nightLightSchedule, from and until in minutes of the day.
    readonly property bool bySun: Settings.nightLightSchedule === "sunset"
    readonly property bool scheduled: root.bySun || Settings.nightLightSchedule === "hours"
    readonly property int from: root.bySun ? root.sunset : Settings.nightLightFrom
    readonly property int until: root.bySun ? root.sunrise : Settings.nightLightUntil

    // Today's, once the time zone says where this is.
    property int sunset: 1080
    property int sunrise: 360
    property string place: ""
    property bool located: false

    function clampTemperature(value: real): int {
        return Math.min(Math.max(Math.round(value), root.minTemperature), root.maxTemperature);
    }

    function setEnabled(value: bool): void {
        if (Settings.nightLightEnabled === value)
            return;

        Settings.nightLightEnabled = value;
        applyTimer.restart();
    }

    function toggle(): void {
        root.setEnabled(!root.enabled);
    }

    function setTemperature(value: real): void {
        const clamped = root.clampTemperature(value);
        if (Settings.nightLightTemperature === clamped)
            return;

        Settings.nightLightTemperature = clamped;
        if (root.enabled)
            applyTimer.restart();
    }

    // So that the bar builds this at the start: hyprsunset comes up on its own idea of the color each time.
    function init(): void {
    }

    function timeLabel(minutes: int): string {
        return Qt.formatTime(new Date(2000, 0, 1, 0, minutes), Settings.clockUse12Hour ? "h:mm AP" : "HH:mm");
    }

    // The last time the schedule turned it on or off, as { at, on }. Yesterday's counts early in the day.
    function lastChange(now: date): var {
        let last = {
            at: 0,
            on: false
        };
        for (const day of [-1, 0]) {
            for (const on of [true, false]) {
                const at = new Date(now.getFullYear(), now.getMonth(), now.getDate() + day, 0, on ? root.from : root.until).getTime();
                if (at <= now.getTime() && at >= last.at)
                    last = {
                        at: at,
                        on: on
                    };
            }
        }
        return last;
    }

    // Only once per change, so that turning it on or off by hand lasts until the next one, even with the computer off in between.
    function follow(): void {
        if (!Settings.loaded || !root.scheduled || (root.bySun && !root.located))
            return;

        const last = root.lastChange(new Date());
        if (last.at <= Settings.nightLightDecidedAt)
            return;
        Settings.nightLightDecidedAt = Date.now();
        root.setEnabled(last.on);
    }

    // A schedule just picked has its say right away.
    function reschedule(): void {
        Settings.nightLightDecidedAt = 0;
        root.locate();
        root.follow();
    }

    function locate(): void {
        if (Settings.loaded && root.bySun && !zoneProcess.running)
            zoneProcess.running = true;
    }

    // "-0343-03830" or "+404251-0740023", as zone.tab has them, to degrees.
    function parseCoordinates(text: string): var {
        const match = /^([+-])(\d\d)(\d\d)(\d\d)?([+-])(\d\d\d)(\d\d)(\d\d)?$/.exec(text);
        if (!match)
            return null;
        const degrees = at => (match[at] === "-" ? -1 : 1) * (Number(match[at + 1]) + Number(match[at + 2]) / 60 + Number(match[at + 3] || 0) / 3600);
        return {
            latitude: degrees(1),
            longitude: degrees(5)
        };
    }

    // The sunrise equation, within a couple of minutes. Where the sun does not set or rise, the shortest night or day it can say.
    function sunTimes(day: date, latitude: real, longitude: real): var {
        const rad = Math.PI / 180;
        const epoch = Date.UTC(2000, 0, 1, 12);
        const noon = (Date.UTC(day.getFullYear(), day.getMonth(), day.getDate(), 12) - epoch) / 86400000 - longitude / 360;
        const anomaly = (357.5291 + 0.98560028 * noon) * rad;
        const sun = (357.5291 + 0.98560028 * noon + 1.9148 * Math.sin(anomaly) + 0.02 * Math.sin(2 * anomaly) + 0.0003 * Math.sin(3 * anomaly) + 282.9372) * rad;
        const transit = noon + 0.0053 * Math.sin(anomaly) - 0.0069 * Math.sin(2 * sun);
        const tilt = Math.asin(Math.sin(sun) * Math.sin(23.44 * rad));
        const cosine = (Math.sin(-0.833 * rad) - Math.sin(latitude * rad) * Math.sin(tilt)) / (Math.cos(latitude * rad) * Math.cos(tilt));
        const half = Math.min(Math.max(Math.acos(Math.min(Math.max(cosine, -1), 1)) / rad, 1), 179) / 360;
        return {
            rise: new Date(epoch + (transit - half) * 86400000),
            set: new Date(epoch + (transit + half) * 86400000)
        };
    }

    function settle(text: string): void {
        const parts = text.trim().split(" ");
        const where = root.parseCoordinates(parts[1] || "");
        root.place = where ? parts[0] : "";
        if (where) {
            const times = root.sunTimes(new Date(), where.latitude, where.longitude);
            root.sunset = times.set.getHours() * 60 + times.set.getMinutes();
            root.sunrise = times.rise.getHours() * 60 + times.rise.getMinutes();
        } else {
            root.sunset = 1080;
            root.sunrise = 360;
        }
        root.located = true;
        root.follow();
    }

    onEnabledChanged: applyTimer.restart()

    onTemperatureChanged: {
        if (root.enabled)
            applyTimer.restart();
    }

    onScheduledChanged: root.locate()

    Component.onCompleted: {
        applyTimer.restart();
        root.locate();
    }

    Connections {
        target: Settings

        function onLoadedChanged(): void {
            applyTimer.restart();
            root.locate();
            root.follow();
        }
    }

    SystemClock {
        id: clock

        property int day: -1

        enabled: root.scheduled
        precision: SystemClock.Minutes
        onDateChanged: {
            // The sun moves a little each day.
            if (clock.date.getDate() !== clock.day) {
                clock.day = clock.date.getDate();
                root.locate();
            }
            root.follow();
        }
    }

    // The name and the coordinates of the time zone, which are on every computer, so there is nothing to ask or look up online.
    // An old name (America/Buenos_Aires) is first turned into the one in the table.
    Process {
        id: zoneProcess

        command: ["sh", "-c", `zone=$(readlink -f /etc/localtime)
cd /usr/share/zoneinfo && awk -v zone="\${zone#*/zoneinfo/}" '$1 == "L" && $3 == zone { zone = $2 } $3 == zone && $2 ~ /^[+-][0-9]+[+-][0-9]+$/ { print zone, $2; exit }' zone.tab tzdata.zi zone.tab`]

        stdout: StdioCollector {
            onStreamFinished: root.settle(this.text)
        }
    }

    Timer {
        id: applyTimer

        interval: 150
        repeat: false
        onTriggered: {
            if (!Settings.loaded)
                return;
            applyProcess.tries = 0;
            applyProcess.start();
        }
    }

    // At login the bar can be up before hyprsunset, which then does not answer yet.
    Process {
        id: applyProcess

        property int tries: 0

        function start(): void {
            applyProcess.running = false;
            applyProcess.command = ["hyprctl", "hyprsunset"].concat(root.enabled ? ["temperature", String(root.temperature)] : ["identity"]);
            applyProcess.running = true;
        }

        onExited: exitCode => {
            if (exitCode !== 0 && applyProcess.tries < 20)
                retryTimer.restart();
        }
    }

    Timer {
        id: retryTimer

        interval: 500
        onTriggered: {
            applyProcess.tries++;
            applyProcess.start();
        }
    }
}
