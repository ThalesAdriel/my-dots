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

        ToggleRow {
            label: "Open when something is dragged to the bar"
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
            label: ShelfService.open ? "Hide Shelf" : "Show Shelf"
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
