pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: shelfPage

    spacing: 18

    Group {
        title: "Shelf"

        ToggleRow {
            label: "Enable Shelf"
            checked: Settings.shelfEnabled
            onToggled: Settings.shelfEnabled = !Settings.shelfEnabled
        }

        ChoiceRow {
            label: "Position"
            applies: Settings.shelfEnabled
            options: [
                { value: "right", label: "Right edge" },
                { value: "left", label: "Left edge" }
            ]
            current: Settings.shelfPosition
            onPicked: value => Settings.shelfPosition = String(value)
        }

        ToggleRow {
            label: "Open automatically on drag"
            applies: Settings.shelfEnabled
            checked: Settings.shelfAutoOpenOnDrag
            onToggled: Settings.shelfAutoOpenOnDrag = !Settings.shelfAutoOpenOnDrag
        }

        ToggleRow {
            label: "Auto-hide after drop"
            applies: Settings.shelfEnabled
            checked: Settings.shelfAutoHideAfterDrop
            onToggled: Settings.shelfAutoHideAfterDrop = !Settings.shelfAutoHideAfterDrop
        }

        ToggleRow {
            label: "Show on hover when Shelf has items"
            applies: Settings.shelfEnabled
            checked: Settings.shelfShowOnHover
            onToggled: Settings.shelfShowOnHover = !Settings.shelfShowOnHover
        }

        PanelMessage {
            width: parent.width
            visible: Settings.shelfEnabled && Settings.shelfShowOnHover && Settings.plankEnabled && Settings.plankPosition === Settings.shelfPosition && !SettingsContext.searching
            text: "Plank is on the same edge — Shelf hover is shifted to the upper screen edge to avoid conflicts."
        }

        SliderRow {
            label: "Width"
            applies: Settings.shelfEnabled
            value: Settings.shelfWidth
            minimum: 220
            maximum: 380
            suffix: "px"
            onAdjusted: newValue => Settings.shelfWidth = Math.round(newValue / 4) * 4
        }

        SliderRow {
            label: "Max parked items"
            applies: Settings.shelfEnabled
            value: Settings.shelfMaxItems
            minimum: 5
            maximum: 30
            onAdjusted: newValue => Settings.shelfMaxItems = Math.round(newValue)
        }
    }

    Group {
        title: "Actions"

        ButtonRow {
            label: ShelfService.open ? "Hide Shelf" : "Toggle Shelf"
            applies: Settings.shelfEnabled
            onTriggered: ShelfService.toggle()
        }

        ButtonRow {
            label: ShelfService.items.length > 0 ? ("Clear parked items (" + ShelfService.items.length + ")") : "No parked items"
            enabledAction: ShelfService.items.length > 0
            onTriggered: ShelfService.clearAll()
        }
    }
}
