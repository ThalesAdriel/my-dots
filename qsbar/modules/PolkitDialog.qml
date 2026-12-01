pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Polkit
import "root:/config"
import "root:/components"

// The polkit authentication agent, inside the shell rather than beside it.
Scope {
    id: scope

    readonly property var flow: agent.flow

    // A flow that has completed is one whose window should already be going away.
    readonly property bool active: agent.isActive && scope.flow !== null && !scope.flow.isCompleted
    readonly property bool awaitingResponse: scope.active && scope.flow.isResponseRequired
    readonly property bool isSecret: !(scope.flow && scope.flow.responseVisible)
    readonly property bool hasError: scope.flow !== null && Boolean(scope.flow.supplementaryIsError)
    readonly property string supplementaryText: scope.flow ? scope.flow.supplementaryMessage : ""

    readonly property string identityLabel: {
        const idObj = scope.flow ? scope.flow.selectedIdentity : null;
        if (idObj && typeof idObj === "object") {
            if (idObj.displayName)
                return String(idObj.displayName);
            if (idObj.name)
                return String(idObj.name);
        }
        if (typeof idObj === "string" && idObj !== "")
            return idObj;
        return Quickshell.env("USER") || "Administrator";
    }

    property bool passwordRevealed: false

    function clearInput(): void {
        if (windowLoader.item)
            windowLoader.item.clearInput();
        scope.passwordRevealed = false;
    }

    function focusPrompt(): void {
        if (!scope.active || !windowLoader.item)
            return;
        windowLoader.item.focusPrompt();
    }

    function submit(): void {
        if (scope.flow && scope.flow.isResponseRequired && windowLoader.item) {
            const response = windowLoader.item.currentPassword();
            scope.clearInput();
            scope.flow.submit(response);
        }
    }

    function cancel(): void {
        if (scope.flow)
            scope.flow.cancelAuthenticationRequest();
    }

    function triggerShake(): void {
        if (windowLoader.item)
            windowLoader.item.shake();
    }

    // Whatever polkit preselected in flow.selectedIdentity is who authenticates.
    PolkitAgent {
        id: agent

        // A new request reuses the same window.
        onAuthenticationRequestStarted: scope.clearInput()
    }

    // Cleared on the way out too, so a password does not outlive the prompt it was typed into.
    onActiveChanged: {
        if (scope.active) {
            Qt.callLater(scope.focusPrompt);
        } else {
            scope.clearInput();
            Qt.callLater(gc);
        }
    }

    // Restores focus when PAM re-prompts in the same flow (retry / 2FA), or keeps Esc working while waiting.
    onAwaitingResponseChanged: {
        if (scope.active)
            Qt.callLater(scope.focusPrompt);
    }

    // Trigger macOS-style horizontal shake whenever Polkit reports an authentication error.
    onHasErrorChanged: {
        if (scope.active && scope.hasError)
            scope.triggerShake();
    }

    onSupplementaryTextChanged: {
        if (scope.active && scope.hasError && scope.supplementaryText !== "")
            scope.triggerShake();
    }

    // LazyLoader wraps the PanelWindow itself so 0 full-screen EGL swapchains sit in RAM when idle.
    LazyLoader {
        id: windowLoader

        active: scope.active

        onItemChanged: {
            if (windowLoader.item)
                Qt.callLater(scope.focusPrompt);
        }

        PanelWindow {
            id: window

            visible: scope.active

            WlrLayershell.namespace: Theme.panelLayerNamespace
            WlrLayershell.layer: WlrLayer.Overlay

            // Exclusive while it is up.
            WlrLayershell.keyboardFocus: scope.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            exclusiveZone: -1
            color: "transparent"

            function clearInput(): void {
                passwordInput.text = "";
            }

            function currentPassword(): string {
                return passwordInput.text;
            }

            function focusPrompt(): void {
                if (scope.awaitingResponse)
                    passwordInput.forceActiveFocus();
                else
                    keyRoot.forceActiveFocus();
            }

            function shake(): void {
                shakeAnim.restart();
            }

            Item {
                id: keyRoot

                anchors.fill: parent
                focus: true

                Keys.onEscapePressed: scope.cancel()

            // Kept under Hyprland's ignore_alpha (0.1) so real background blur applies cleanly to the dialog card itself.
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                opacity: 0.08
            }

            // Swallows everything that misses the card.
            MouseArea {
                anchors.fill: parent
            }

            // Frosted authentication sheet following qsbar theme rounding & popup translucency.
            Rectangle {
                id: card

                anchors.centerIn: parent
                width: 344
                implicitHeight: contentCol.implicitHeight + 48

                radius: Theme.cardRadius
                color: Theme.popupBackground

                scale: 0.94
                opacity: 0.0

                Component.onCompleted: {
                    scale = 1.0;
                    opacity = 1.0;
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutBack
                        easing.overshoot: 1.1
                    }
                }

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.durationFast
                        easing.type: Easing.OutCubic
                    }
                }

                transform: Translate {
                    id: shakeOffset
                    x: 0
                }

                SequentialAnimation {
                    id: shakeAnim

                    NumberAnimation { target: shakeOffset; property: "x"; to: -10; duration: 45; easing.type: Easing.OutQuad }
                    NumberAnimation { target: shakeOffset; property: "x"; to: 10; duration: 55; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: shakeOffset; property: "x"; to: -8; duration: 50; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: shakeOffset; property: "x"; to: 7; duration: 50; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: shakeOffset; property: "x"; to: -4; duration: 45; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: shakeOffset; property: "x"; to: 3; duration: 40; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: shakeOffset; property: "x"; to: 0; duration: 40; easing.type: Easing.OutQuad }
                }

                Column {
                    id: contentCol

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 24
                    anchors.rightMargin: 24

                    spacing: 14

                    // Lock badge at top center.
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 52
                        height: 52
                        radius: Theme.pill(52)
                        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.20)
                        border.width: 1
                        border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.48)

                        Rectangle {
                            anchors.centerIn: parent
                            width: 40
                            height: 40
                            radius: Theme.pill(40)
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24)
                        }

                        IconText {
                            anchors.centerIn: parent
                            fillBarHeight: false
                            text: Glyphs.lock
                            color: Theme.textPrimary
                            font.pixelSize: 19
                        }
                    }

                    // Title + action description.
                    Column {
                        width: parent.width
                        spacing: 6

                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: "Authentication Required"
                            color: Theme.textPrimary
                            font.family: Theme.sansFamily
                            font.pixelSize: 15
                            font.weight: Theme.fontWeightStrong
                        }

                        Text {
                            width: parent.width
                            visible: text !== ""
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                            text: scope.flow ? scope.flow.message : ""
                            color: Theme.textSecondary
                            font.family: Theme.sansFamily
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            lineHeight: 1.25
                        }
                    }

                    // User identity badge.
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        height: 26
                        width: Math.min(parent.width, userRow.implicitWidth + 20)
                        radius: Theme.radius
                        color: Theme.fillTrack
                        border.width: 1
                        border.color: Theme.cardBorder

                        Row {
                            id: userRow
                            anchors.centerIn: parent
                            spacing: 6

                            IconText {
                                anchors.verticalCenter: parent.verticalCenter
                                fillBarHeight: false
                                text: Glyphs.userLock
                                color: Theme.textSecondary
                                font.pixelSize: 11
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: scope.identityLabel
                                color: Theme.textPrimary
                                font.family: Theme.sansFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: Theme.fontWeightNormal
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Password input with accent focus ring and show/hide eye toggle.
                    Column {
                        width: parent.width
                        spacing: 6
                        visible: scope.flow !== null && scope.flow.isResponseRequired

                        Item {
                            width: parent.width
                            height: 36

                            // Outer accent focus halo.
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -2
                                radius: Theme.radius > 0 ? Theme.radius + 2 : 0
                                color: "transparent"
                                border.width: 2
                                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, passwordInput.activeFocus ? 0.55 : 0)

                                Behavior on border.color {
                                    ColorAnimation {
                                        duration: Theme.durationFast
                                    }
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radius
                                color: Theme.fillTrack
                                border.width: 1
                                border.color: passwordInput.activeFocus ? Theme.accent : Theme.cardBorder

                                Behavior on border.color {
                                    ColorAnimation {
                                        duration: Theme.durationFast
                                    }
                                }

                                TextInput {
                                    id: passwordInput

                                    anchors.left: parent.left
                                    anchors.right: eyeButton.visible ? eyeButton.left : parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 6

                                    clip: true
                                    color: Theme.textPrimary
                                    font.family: Theme.sansFamily
                                    font.pixelSize: Theme.fontSize
                                    selectionColor: Theme.accent
                                    selectedTextColor: Theme.textPrimary
                                    selectByMouse: true
                                    activeFocusOnPress: true
                                    activeFocusOnTab: true

                                    echoMode: scope.isSecret && !scope.passwordRevealed ? TextInput.Password : TextInput.Normal
                                    passwordCharacter: "•"

                                    onAccepted: scope.submit()
                                    Keys.onEscapePressed: scope.cancel()

                                    Text {
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.verticalCenter: parent.verticalCenter

                                        visible: passwordInput.text === ""
                                        text: scope.flow && scope.flow.inputPrompt !== "" ? scope.flow.inputPrompt.replace(/:\s*$/, "") : "Enter password"
                                        color: Theme.textMuted
                                        font: passwordInput.font
                                        elide: Text.ElideRight
                                    }
                                }

                                Rectangle {
                                    id: eyeButton

                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.rightMargin: 5

                                    visible: scope.isSecret
                                    width: 26
                                    height: 26
                                    radius: Theme.radius
                                    color: eyeMouse.containsPress ? Theme.fillPressed : eyeMouse.containsMouse ? Theme.fillHover : "transparent"

                                    IconText {
                                        anchors.centerIn: parent
                                        fillBarHeight: false
                                        text: scope.passwordRevealed ? Glyphs.eyeSlash : Glyphs.eye
                                        color: eyeMouse.containsMouse || scope.passwordRevealed ? Theme.textPrimary : Theme.textMuted
                                        font.pixelSize: 11
                                    }

                                    MouseArea {
                                        id: eyeMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: scope.passwordRevealed = !scope.passwordRevealed
                                    }
                                }
                            }
                        }
                    }

                    // Supplementary status / error message.
                    Text {
                        width: parent.width
                        visible: text !== ""
                        horizontalAlignment: Text.AlignHCenter
                        textFormat: Text.PlainText
                        text: scope.supplementaryText
                        color: scope.hasError ? Theme.urgent : Theme.textMuted
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.Wrap
                    }

                    // Equal-width action buttons.
                    Row {
                        width: parent.width
                        spacing: 10

                        readonly property real buttonWidth: (width - spacing) / 2

                        Rectangle {
                            id: cancelBtn

                            width: parent.buttonWidth
                            height: 34
                            radius: Theme.radius
                            color: cancelMouse.containsPress ? Theme.fillPressed : cancelMouse.containsMouse ? Theme.fillHover : Theme.fillTrack
                            border.width: 1
                            border.color: Theme.cardBorder

                            activeFocusOnTab: true
                            Keys.onReturnPressed: scope.cancel()
                            Keys.onEnterPressed: scope.cancel()
                            Keys.onSpacePressed: scope.cancel()
                            Keys.onEscapePressed: scope.cancel()

                            FocusRing {}

                            Text {
                                anchors.centerIn: parent
                                text: "Cancel"
                                color: Theme.textPrimary
                                font.family: Theme.sansFamily
                                font.pixelSize: Theme.fontSize
                                font.weight: Theme.fontWeightNormal
                            }

                            MouseArea {
                                id: cancelMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: scope.cancel()
                            }
                        }

                        Rectangle {
                            id: authBtn

                            readonly property bool available: scope.awaitingResponse

                            width: parent.buttonWidth
                            height: 34
                            radius: Theme.radius
                            opacity: available ? 1.0 : 0.45
                            color: {
                                if (!available)
                                    return Theme.accent;
                                if (authMouse.containsPress)
                                    return Qt.darker(Theme.accent, 1.18);
                                if (authMouse.containsMouse)
                                    return Qt.lighter(Theme.accent, 1.12);
                                return Theme.accent;
                            }
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, 0.16)

                            activeFocusOnTab: available
                            Keys.onReturnPressed: if (available) scope.submit()
                            Keys.onEnterPressed: if (available) scope.submit()
                            Keys.onSpacePressed: if (available) scope.submit()
                            Keys.onEscapePressed: scope.cancel()

                            FocusRing {}

                            Text {
                                anchors.centerIn: parent
                                text: scope.awaitingResponse ? "Authenticate" : "Verifying…"
                                color: Theme.textPrimary
                                font.family: Theme.sansFamily
                                font.pixelSize: Theme.fontSize
                                font.weight: Theme.fontWeightStrong
                            }

                            MouseArea {
                                id: authMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: authBtn.available
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: scope.submit()
                            }
                        }
                    }
                }
            }
        }
        }
    }
}
