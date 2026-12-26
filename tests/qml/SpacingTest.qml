import QtQuick
import Quickshell
import "root:/config"
import "root:/modules"
import "root:/services"

// Draws the right side of the bar and says where each module is, for the test to measure the gaps between the icons.
ShellRoot {
    FloatingWindow {
        Rectangle {
            id: bar

            // The picture has whole pixels, and would be stretched to them.
            width: Math.ceil(row.width)
            height: row.height
            color: "black"

            Row {
                id: row

                spacing: Theme.moduleSpacing

                TrayDrawer {
                }
                IdleToggle {
                }
                KeyboardLockIndicator {
                }
                Volume {
                }
                VpnIndicator {
                }
                NetworkIndicator {
                }
                BluetoothIndicator {
                }
                BatteryIndicator {
                }
                NotificationBell {
                }
                DateField {
                }
            }
        }
    }

    // Only once the settings file was read, which would undo them.
    Timer {
        interval: 300
        running: true
        onTriggered: {
            Settings.iconSize = Number(Quickshell.env("TEST_SIZE"));
            Settings.iconPadding = Number(Quickshell.env("TEST_PADDING"));
            Settings.showBatteryPercent = false;
            Battery.present = true;
            Battery.status = "Discharging";
        }
    }

    Timer {
        interval: 1200
        running: true
        onTriggered: bar.grabToImage(result => {
            console.log("ICONS " + Theme.iconSize + " " + Theme.iconPadding);
            for (const module of row.children)
                console.log("MODULE " + module.x + " " + module.width);
            result.saveToFile(Quickshell.env("TEST_IMAGE"));
            console.log("RESULT ok");
            Qt.exit(0);
        })
    }
}
