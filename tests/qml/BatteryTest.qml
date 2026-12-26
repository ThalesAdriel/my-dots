import QtQuick
import Quickshell
import "root:/config"
import "root:/modules"
import "root:/services"

// Reads the power supplies like the bar does and says what the real icon draws.
ShellRoot {
    FloatingWindow {
        BatteryIndicator {
            id: icon
        }
    }

    Timer {
        interval: 100
        running: true
        repeat: true
        onTriggered: {
            if (!Battery.probed)
                return;
            Settings.showBatteryPercent = true;
            Settings.batteryPercentStyle = Quickshell.env("TEST_STYLE");
            const glyph = icon.powerGlyph === Glyphs.bolt ? "bolt" : icon.powerGlyph === Glyphs.plug ? "plug" : "none";
            console.log("STATE " + glyph + " " + (icon.glyphInside ? "inside" : icon.glyphOutside ? "outside" : "nowhere"));
            console.log("RESULT ok");
            Qt.exit(0);
        }
    }
}
