import QtQuick
import Quickshell
import "root:/config"
import "root:/services"

// Says when the sun sets in a few places, what the schedule says at each hour, and what it does with the night light now.
ShellRoot {
    id: root

    function minutes(delta: int): int {
        const now = new Date();
        return (now.getHours() * 60 + now.getMinutes() + delta + 1440) % 1440;
    }

    function schedule(from: int, until: int): void {
        Settings.nightLightFrom = root.minutes(from);
        Settings.nightLightUntil = root.minutes(until);
        NightLight.reschedule();
    }

    function sayLight(what: string): void {
        console.log("LIGHT " + what + "=" + Settings.nightLightEnabled);
    }

    function run(): void {
        for (const [name, where, year, month, day] of [["London", "+513030-0000731", 2026, 6, 21], ["New York", "+404251-0740023", 2026, 12, 21], ["Sydney", "-3352+15113", 2026, 12, 21], ["Tromso", "+6939+01858", 2026, 6, 21], ["Tromso dark", "+6939+01858", 2026, 12, 21]]) {
            const at = NightLight.parseCoordinates(where);
            const times = NightLight.sunTimes(new Date(year, month - 1, day, 12), at.latitude, at.longitude);
            console.log("SUN " + name + "=" + times.rise.toISOString() + " " + times.set.toISOString());
        }

        Settings.nightLightSchedule = "hours";
        for (const [from, until] of [[1200, 420], [480, 600]]) {
            Settings.nightLightFrom = from;
            Settings.nightLightUntil = until;
            for (const time of [0, 419, 420, 479, 480, 599, 600, 1199, 1200, 1439])
                console.log("HOUR " + from + "-" + until + " " + time + "=" + NightLight.lastChange(new Date(2026, 5, 10, 0, time)).on);
        }

        root.schedule(-60, 60);
        root.sayLight("picked at night");
        NightLight.toggle();
        NightLight.follow();
        root.sayLight("turned off by hand");
        Settings.nightLightDecidedAt = Date.now() - 2 * 3600000;
        NightLight.follow();
        root.sayLight("the night after");
        root.schedule(60, 120);
        root.sayLight("picked by day");
        NightLight.toggle();
        NightLight.follow();
        root.sayLight("turned on by hand");
        Settings.nightLightSchedule = "off";
        NightLight.reschedule();
        root.sayLight("schedule off");
        Settings.nightLightSchedule = "sunset";
        NightLight.reschedule();
        placeTimer.start();
    }

    Component.onCompleted: NightLight.init()

    // Time enough for hyprsunset, which is late in one of the tests.
    Timer {
        interval: 1800
        running: true
        onTriggered: root.run()
    }

    Timer {
        id: placeTimer

        interval: 700
        onTriggered: {
            console.log("PLACE " + NightLight.place + "|" + NightLight.timeLabel(NightLight.sunset) + "|" + NightLight.timeLabel(NightLight.sunrise));
            const now = root.minutes(0);
            const dark = NightLight.sunset > NightLight.sunrise ? now >= NightLight.sunset || now < NightLight.sunrise : now >= NightLight.sunset && now < NightLight.sunrise;
            console.log("DARK " + (dark === NightLight.enabled));
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
