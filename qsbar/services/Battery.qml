pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "root:/config"

// Reads battery state and charge thresholds directly from /sys/class/power_supply
// (with upower CLI fallback) on a short poll so discharging percentage, status,
// and time estimates stay live instead of freezing on a stale UPower DisplayDevice cache.
Singleton {
    id: root

    // Set while BatteryPanel or the Power settings page is open so polling stays active
    // even if the bar battery indicator is hidden.
    property bool watching: false
    readonly property bool guarded: root.present && (Settings.batteryWarnings || Settings.batterySuspend)
    readonly property bool active: Settings.showBattery || root.watching || root.guarded

    // Everything below was read again, all of it from the same moment.
    signal measured

    property bool probed: false
    property bool present: false
    property int percent: 0
    readonly property real level: root.present ? Math.min(Math.max(root.percent / 100, 0), 1) : 0
    property string status: ""
    property int timeToEmpty: 0
    property int timeToFull: 0
    property int health: 0

    // Whether a charger is connected, which a full battery does not say.
    property bool online: false
    readonly property bool pluggedIn: root.present && (root.online || root.charging)

    readonly property bool charging: root.present && root.status === "Charging"
    readonly property bool full: root.present && root.status === "Full"
    readonly property bool notCharging: root.present && root.status === "Not charging"
    readonly property bool discharging: root.present && root.status === "Discharging"
    readonly property bool low: root.present && !root.charging && !root.full && root.percent <= 20

    // Charge threshold control (30% - 80%).
    property bool limitSupported: false
    property bool limitEnabled: false
    property int limitPercent: 80
    property string limitError: ""
    property bool limitBusy: false
    property string limitPath: ""
    property string limitKind: ""

    readonly property bool chargeLimited: root.present && root.limitSupported && root.limitEnabled && (root.notCharging || (root.full && root.percent <= root.limitPercent + 2))

    readonly property string stateLabel: {
        if (!root.present)
            return "No battery";
        if (root.charging)
            return "Charging";
        if (root.chargeLimited)
            return "Charge limited";
        if (root.full)
            return "Fully charged";
        if (root.notCharging || root.pluggedIn)
            return "Not charging";
        return "On battery";
    }

    function duration(seconds: int): string {
        if (seconds <= 0)
            return "";

        const hours = Math.floor(seconds / 3600);
        const minutes = Math.round((seconds % 3600) / 60);

        if (hours > 0)
            return hours + " h " + minutes + " min";
        return minutes + " min";
    }

    readonly property string timeLabel: {
        if (!root.present)
            return "";
        if (root.charging)
            return root.duration(root.timeToFull);
        if (root.full || root.notCharging)
            return "";
        return root.duration(root.timeToEmpty);
    }

    function clampLimit(value: real): int {
        return Math.min(Math.max(Math.round(value), 30), 80);
    }

    function refresh(): void {
        if (probeProcess.running)
            return;

        probeProcess.running = true;
    }

    function setChargeLimit(enabled: bool, percent: int): void {
        const clamped = root.clampLimit(percent);
        root.limitError = "";

        if (!root.limitSupported || root.limitPath === "") {
            root.limitError = "This hardware does not expose a battery charge threshold.";
            return;
        }

        if (limitProcess.running)
            return;

        const targetValue = root.limitKind === "conservation_mode"
            ? (enabled ? "1" : "0")
            : (enabled ? String(clamped) : "100");

        root.limitBusy = true;
        limitProcess.pendingEnabled = enabled;
        limitProcess.pendingPercent = clamped;
        limitProcess.command = ["sh", "-c", root.writeScript, "qsbar-battery-limit", root.limitPath, targetValue];
        limitProcess.running = true;
    }

    readonly property string probeScript: `export LC_ALL=C

bat_found=0
online=0
total_now=0
total_full=0
total_design=0
total_rate=0
cap_sum=0
cap_count=0
status=""
limit_path=""
limit_kind=""
limit_val=""

for d in /sys/class/power_supply/*; do
    [ -d "$d" ] || continue
    [ -r "$d/type" ] || continue
    t=$(cat "$d/type" 2>/dev/null)

    if [ -r "$d/scope" ]; then
        sc=$(cat "$d/scope" 2>/dev/null)
        [ "$sc" = "Device" ] && continue
    fi

    # A USB-C charger can show up as USB instead of Mains, and 2 is a programmable one.
    case $t in
        Mains|USB)
            on=$(cat "$d/online" 2>/dev/null)
            case $on in 1|2) online=1 ;; esac
            ;;
    esac
    [ "$t" = "Battery" ] || continue

    if [ -r "$d/present" ]; then
        pr=$(cat "$d/present" 2>/dev/null)
        [ "$pr" = "0" ] && continue
    fi

    bat_found=1

    st=""
    [ -r "$d/status" ] && st=$(cat "$d/status" 2>/dev/null)
    if [ -z "$status" ] || [ "$st" = "Charging" ] || [ "$st" = "Discharging" ]; then
        status="$st"
    fi

    if [ -r "$d/capacity" ]; then
        c=$(cat "$d/capacity" 2>/dev/null)
        case $c in
            ''|*[!0-9]*) ;;
            *)
                cap_sum=$((cap_sum + c))
                cap_count=$((cap_count + 1))
                ;;
        esac
    fi

    if [ -r "$d/energy_now" ] && [ -r "$d/energy_full" ]; then
        en=$(cat "$d/energy_now" 2>/dev/null)
        ef=$(cat "$d/energy_full" 2>/dev/null)
        ed=0
        [ -r "$d/energy_full_design" ] && ed=$(cat "$d/energy_full_design" 2>/dev/null)
        pw=0
        [ -r "$d/power_now" ] && pw=$(cat "$d/power_now" 2>/dev/null)
        pw=\${pw#-}
        pw=\${pw#+}
        case $en in ''|*[!0-9]*) en=0 ;; esac
        case $ef in ''|*[!0-9]*) ef=0 ;; esac
        case $ed in ''|*[!0-9]*) ed=0 ;; esac
        case $pw in ''|*[!0-9]*) pw=0 ;; esac
        total_now=$((total_now + en))
        total_full=$((total_full + ef))
        total_design=$((total_design + ed))
        total_rate=$((total_rate + pw))
    elif [ -r "$d/charge_now" ] && [ -r "$d/charge_full" ]; then
        cn=$(cat "$d/charge_now" 2>/dev/null)
        cf=$(cat "$d/charge_full" 2>/dev/null)
        cd=0
        [ -r "$d/charge_full_design" ] && cd=$(cat "$d/charge_full_design" 2>/dev/null)
        cr=0
        [ -r "$d/current_now" ] && cr=$(cat "$d/current_now" 2>/dev/null)
        cr=\${cr#-}
        cr=\${cr#+}
        case $cn in ''|*[!0-9]*) cn=0 ;; esac
        case $cf in ''|*[!0-9]*) cf=0 ;; esac
        case $cd in ''|*[!0-9]*) cd=0 ;; esac
        case $cr in ''|*[!0-9]*) cr=0 ;; esac
        total_now=$((total_now + cn))
        total_full=$((total_full + cf))
        total_design=$((total_design + cd))
        total_rate=$((total_rate + cr))
    fi

    if [ -z "$limit_path" ]; then
        if [ -e "$d/charge_control_end_threshold" ]; then
            limit_path="$d/charge_control_end_threshold"
            limit_kind="charge_control_end_threshold"
            [ -r "$limit_path" ] && limit_val=$(cat "$limit_path" 2>/dev/null)
        elif [ -e "$d/charge_stop_threshold" ]; then
            limit_path="$d/charge_stop_threshold"
            limit_kind="charge_stop_threshold"
            [ -r "$limit_path" ] && limit_val=$(cat "$limit_path" 2>/dev/null)
        elif [ -e "$d/conservation_mode" ]; then
            limit_path="$d/conservation_mode"
            limit_kind="conservation_mode"
            [ -r "$limit_path" ] && limit_val=$(cat "$limit_path" 2>/dev/null)
        fi
    fi
done

if [ -z "$limit_path" ]; then
    for cm in /sys/bus/platform/drivers/ideapad_acpi/*/conservation_mode; do
        if [ -e "$cm" ]; then
            limit_path="$cm"
            limit_kind="conservation_mode"
            [ -r "$limit_path" ] && limit_val=$(cat "$limit_path" 2>/dev/null)
            break
        fi
    done
fi

if [ "$bat_found" = "1" ]; then
    echo "source=sysfs"
    echo "present=1"
    echo "status=$status"
    echo "online=$online"
    echo "cap_sum=$cap_sum"
    echo "cap_count=$cap_count"
    echo "total_now=$total_now"
    echo "total_full=$total_full"
    echo "total_design=$total_design"
    echo "total_rate=$total_rate"
    echo "limit_path=$limit_path"
    echo "limit_kind=$limit_kind"
    echo "limit_val=$limit_val"
    exit 0
fi

if command -v upower >/dev/null 2>&1; then
    dev=$(upower -e 2>/dev/null | grep -i -E 'BAT|battery' | head -n 1)
    if [ -n "$dev" ]; then
        upower -d 2>/dev/null | grep -Eq '^ *online: +yes' && online=1
        echo "source=upower"
        echo "present=1"
        echo "online=$online"
        echo "limit_path=$limit_path"
        echo "limit_kind=$limit_kind"
        echo "limit_val=$limit_val"
        echo "#upower"
        upower -i "$dev" 2>/dev/null
        exit 0
    fi
fi

echo "source=none"
echo "present=0"
echo "limit_path=$limit_path"
echo "limit_kind=$limit_kind"
echo "limit_val=$limit_val"
exit 0`

    readonly property string writeScript: `path="$1"
val="$2"
[ -n "$path" ] && [ -e "$path" ] || { echo "Charge threshold sysfs path not found" >&2; exit 1; }
if [ -w "$path" ]; then
    printf '%s\n' "$val" > "$path"
    exit $?
fi
if command -v pkexec >/dev/null 2>&1; then
    printf '%s\n' "$val" | pkexec tee "$path" >/dev/null
    exit $?
fi
echo "pkexec is required to change the battery charge limit" >&2
exit 127`

    function parseUpowerDuration(raw: string): int {
        const match = raw.trim().match(/^([0-9]+(?:\.[0-9]+)?)\s*(seconds?|minutes?|hours?)/i);
        if (!match)
            return 0;

        const value = parseFloat(match[1]);
        const unit = match[2].toLowerCase();
        if (unit.startsWith("hour"))
            return Math.round(value * 3600);
        if (unit.startsWith("minute"))
            return Math.round(value * 60);
        return Math.round(value);
    }

    function applyLimitReadback(path: string, kind: string, valRaw: string): void {
        root.limitPath = path;
        root.limitKind = kind;
        root.limitSupported = path !== "" && kind !== "";

        if (!root.limitSupported || root.limitBusy)
            return;

        const parsed = parseInt(valRaw, 10);
        if (isNaN(parsed))
            return;

        if (kind === "conservation_mode") {
            root.limitEnabled = parsed === 1;
        } else {
            // Thresholds < 100 (and > 0) mean an active cap; 100 or 0 means unrestricted.
            if (parsed > 0 && parsed < 100) {
                root.limitEnabled = true;
                root.limitPercent = root.clampLimit(parsed);
            } else {
                root.limitEnabled = false;
            }
        }
    }

    function parseProbe(text: string): void {
        root.probed = true;
        const kv = {};
        const upowerLines = [];
        let inUpower = false;

        for (const rawLine of text.split("\n")) {
            const line = rawLine.trim();
            if (line === "")
                continue;

            if (line === "#upower") {
                inUpower = true;
                continue;
            }

            if (inUpower) {
                upowerLines.push(line);
                continue;
            }

            const eq = line.indexOf("=");
            if (eq > 0)
                kv[line.slice(0, eq)] = line.slice(eq + 1);
        }

        root.applyLimitReadback(kv["limit_path"] || "", kv["limit_kind"] || "", kv["limit_val"] || "");

        const source = kv["source"] || "none";
        root.online = kv["online"] === "1";
        if (source === "none" || kv["present"] !== "1") {
            root.present = false;
            root.percent = 0;
            root.status = "";
            root.timeToEmpty = 0;
            root.timeToFull = 0;
            root.health = 0;
            return;
        }

        if (source === "sysfs") {
            const capSum = parseInt(kv["cap_sum"] || "0", 10) || 0;
            const capCount = parseInt(kv["cap_count"] || "0", 10) || 0;
            const totalNow = parseFloat(kv["total_now"] || "0") || 0;
            const totalFull = parseFloat(kv["total_full"] || "0") || 0;
            const totalDesign = parseFloat(kv["total_design"] || "0") || 0;
            const totalRate = parseFloat(kv["total_rate"] || "0") || 0;
            const st = kv["status"] || "Unknown";

            let pct = 0;
            if (capCount > 1 && totalFull > 0) {
                pct = Math.round((totalNow / totalFull) * 100);
            } else if (capCount > 0) {
                pct = Math.round(capSum / capCount);
            } else if (totalFull > 0) {
                pct = Math.round((totalNow / totalFull) * 100);
            }
            pct = Math.min(Math.max(pct, 0), 100);

            let tte = 0;
            let ttf = 0;
            if (totalRate > 0) {
                if (st === "Discharging" && totalNow > 0) {
                    tte = Math.round((totalNow / totalRate) * 3600);
                } else if (st === "Charging" && totalFull > totalNow) {
                    ttf = Math.round(((totalFull - totalNow) / totalRate) * 3600);
                }
            }

            let hlth = 0;
            if (totalFull > 0 && totalDesign > 0)
                hlth = Math.min(Math.max(Math.round((totalFull / totalDesign) * 100), 0), 100);

            root.present = true;
            root.status = st;
            root.percent = pct;
            root.timeToEmpty = tte;
            root.timeToFull = ttf;
            root.health = hlth;
            return;
        }

        if (source === "upower") {
            let st = "Unknown";
            let pct = 0;
            let tte = 0;
            let ttf = 0;
            let hlth = 0;

            for (const line of upowerLines) {
                const colon = line.indexOf(":");
                if (colon === -1)
                    continue;
                const key = line.slice(0, colon).trim().toLowerCase();
                const val = line.slice(colon + 1).trim();

                if (key === "state") {
                    if (val === "charging" || val === "pending-charge")
                        st = "Charging";
                    else if (val === "fully-charged")
                        st = "Full";
                    else if (val === "discharging" || val === "pending-discharge")
                        st = "Discharging";
                    else
                        st = val;
                } else if (key === "percentage") {
                    const parsed = parseFloat(val);
                    if (!isNaN(parsed))
                        pct = Math.min(Math.max(Math.round(parsed), 0), 100);
                } else if (key === "time to empty") {
                    tte = root.parseUpowerDuration(val);
                } else if (key === "time to full") {
                    ttf = root.parseUpowerDuration(val);
                } else if (key === "capacity") {
                    const parsed = parseFloat(val);
                    if (!isNaN(parsed))
                        hlth = Math.min(Math.max(Math.round(parsed), 0), 100);
                }
            }

            root.present = true;
            root.status = st;
            root.percent = pct;
            root.timeToEmpty = tte;
            root.timeToFull = ttf;
            root.health = hlth;
        }
    }

    Process {
        id: probeProcess

        command: ["sh", "-c", root.probeScript, "qsbar-battery"]

        stdout: StdioCollector {
            onStreamFinished: {
                root.parseProbe(this.text);
                root.measured();
            }
        }
    }

    Process {
        id: limitProcess

        property bool pendingEnabled: false
        property int pendingPercent: 80
        property string stderrText: ""

        stderr: StdioCollector {
            onStreamFinished: limitProcess.stderrText = this.text.trim()
        }

        onExited: (exitCode, exitStatus) => {
            root.limitBusy = false;

            if (exitCode === 0) {
                root.limitEnabled = limitProcess.pendingEnabled;
                root.limitPercent = limitProcess.pendingPercent;
                root.limitError = "";
            } else if (exitCode === 126) {
                root.limitError = "Authentication cancelled.";
            } else if (limitProcess.stderrText !== "") {
                root.limitError = limitProcess.stderrText.split("\n")[0];
            } else {
                root.limitError = "Failed to set charge limit (exit " + exitCode + ").";
            }

            limitProcess.stderrText = "";
            root.refresh();
        }
    }

    Timer {
        interval: root.watching ? 3000 : (!root.probed ? 5000 : (root.present && Settings.showBattery ? 15000 : 60000))
        running: root.active
        repeat: true
        onTriggered: root.refresh()
    }

    onActiveChanged: {
        if (root.active)
            root.refresh();
    }

    Component.onCompleted: root.refresh()
}
