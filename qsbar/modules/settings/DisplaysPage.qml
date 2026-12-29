pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"
import "root:/modules"

Column {
    id: displaysPage

    property string tab: "monitors"

    spacing: 18

    SubTabs {
        tabs: [
            {
                value: "monitors",
                label: "Displays"
            },
            {
                value: "night",
                label: "Night light"
            },
            {
                value: "gaming",
                label: "Gaming"
            }
        ]
        current: displaysPage.tab
        onPicked: value => displaysPage.tab = value
    }

    PanelMessage {
        readonly property var reasons: ({
                missing: "Without ddcutil the brightness of a monitor only darkens its picture. Run: sudo pacman -S ddcutil, and restart the computer.",
                restart: "Until the computer is restarted, the brightness of a monitor only darkens its picture.",
                picture: "A monitor does not let its light be changed from here, so its brightness darkens the picture instead. Some have an option for it in their own menu, called DDC/CI.",
                silent: "The brightness of a monitor cannot be changed from here. Some have an option for it in their own menu, called DDC/CI."
            })

        width: parent.width
        visible: Brightness.problem !== "" && !SettingsContext.searching && displaysPage.tab === "monitors"
        text: reasons[Brightness.problem] || ""
    }

    Loader {
        width: parent.width
        active: !SettingsContext.searching && displaysPage.tab === "monitors"
        visible: active

        sourceComponent: DisplayManager {
            Component.onCompleted: Displays.watching = true
            Component.onDestruction: Displays.watching = false
        }
    }

    Group {
        title: "Night light"
        shown: displaysPage.tab === "night"

        ToggleRow {
            label: "Night light"
            checked: NightLight.enabled
            onToggled: NightLight.toggle()
        }

        SliderRow {
            label: "Color temperature"
            value: NightLight.temperature
            minimum: NightLight.minTemperature
            maximum: NightLight.maxTemperature
            suffix: "K"
            onAdjusted: newValue => NightLight.setTemperature(newValue)
        }

        ChoiceRow {
            label: "Turn on by itself"
            options: [
                {
                    value: "off",
                    label: "Never"
                },
                {
                    value: "sunset",
                    label: "At sunset"
                },
                {
                    value: "hours",
                    label: "At a set time"
                }
            ]
            current: Settings.nightLightSchedule
            onPicked: value => {
                Settings.nightLightSchedule = value;
                NightLight.reschedule();
            }
        }

        SliderRow {
            applies: Settings.nightLightSchedule === "hours"
            label: "From"
            value: Settings.nightLightFrom
            minimum: 0
            maximum: 1425
            valueText: NightLight.timeLabel(Settings.nightLightFrom)
            onAdjusted: newValue => {
                Settings.nightLightFrom = Math.round(newValue / 15) * 15;
                NightLight.reschedule();
            }
        }

        SliderRow {
            applies: Settings.nightLightSchedule === "hours"
            label: "Until"
            value: Settings.nightLightUntil
            minimum: 0
            maximum: 1425
            valueText: NightLight.timeLabel(Settings.nightLightUntil)
            onAdjusted: newValue => {
                Settings.nightLightUntil = Math.round(newValue / 15) * 15;
                NightLight.reschedule();
            }
        }

        PanelMessage {
            width: parent.width
            visible: NightLight.bySun && NightLight.located && !SettingsContext.searching
            warning: NightLight.place === ""
            text: (NightLight.place !== "" ? "Today from " : "The time zone of this computer does not say where it is, so from ") + NightLight.timeLabel(NightLight.sunset) + " until " + NightLight.timeLabel(NightLight.sunrise) + (NightLight.place !== "" ? ", by the sun in " + NightLight.place.replace(/_/g, " ") + "." : ".")
        }
    }

    Column {
        id: gamingTab

        readonly property string searchTitle: "Gaming games vrr variable refresh rate direct scanout"
        readonly property bool hit: SettingsContext.searching && SettingsContext.anyHit(gamingTab.children)

        width: parent.width
        spacing: 18
        visible: SettingsContext.searching ? gamingTab.hit : displaysPage.tab === "gaming"

        Group {
            title: "Gaming"

            ChoiceRow {
                label: "Variable refresh rate"
                options: [
                    {
                        value: 0,
                        label: "Off"
                    },
                    {
                        value: 2,
                        label: "Fullscreen"
                    },
                    {
                        value: 1,
                        label: "Always"
                    }
                ]
                current: Settings.vrr
                onPicked: value => Settings.vrr = value
            }

            // Games is Hyprland's 2, only for a window that says it is a game.
            ChoiceRow {
                label: "Direct scanout"
                options: [
                    {
                        value: 0,
                        label: "Off"
                    },
                    {
                        value: 2,
                        label: "Games"
                    },
                    {
                        value: 1,
                        label: "Fullscreen"
                    }
                ]
                current: Settings.directScanout
                onPicked: value => Settings.directScanout = value
            }
        }
    }
}
