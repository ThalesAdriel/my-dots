pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: wifiPage

    property string pendingWifi: ""
    property bool pendingEnterprise: false
    property string eapMethod: "peap"
    property string phase2Method: "mschapv2"
    property bool hiddenOpen: false

    // Deduplicated Wi-Fi list: active first, then strongest signal.
    readonly property var wifiPoints: {
        const seen = {};
        const list = [];
        for (const pt of Network.accessPoints) {
            if (!pt || !pt.ssid || seen[pt.ssid])
                continue;
            seen[pt.ssid] = true;
            list.push(pt);
        }
        list.sort((a, b) => {
            if (a.active !== b.active)
                return a.active ? -1 : 1;
            return b.signal - a.signal;
        });
        return list;
    }

    function resetWifiForm(): void {
        wifiPage.pendingWifi = "";
        wifiPage.pendingEnterprise = false;
        wifiPass.clear();
        wifiIdentity.clear();
        wifiAnonymous.clear();
        wifiCaCert.clear();
    }

    function connectWifi(point: var): void {
        if (!point || !point.ssid)
            return;
        if (Network.isSaved(point.ssid)) {
            wifiPage.resetWifiForm();
            Network.connectSaved(point.ssid);
            return;
        }
        if (point.security === "") {
            wifiPage.resetWifiForm();
            Network.connectOpen(point.ssid);
            return;
        }
        wifiPage.resetWifiForm();
        wifiPage.pendingWifi = point.ssid;
        wifiPage.pendingEnterprise = point.enterprise === true;
        Qt.callLater(wifiPage.pendingEnterprise ? wifiIdentity.focusInput : wifiPass.focusInput);
    }

    function submitWifiForm(): void {
        if (wifiPage.pendingWifi === "" || wifiPass.text === "")
            return;
        if (wifiPage.pendingEnterprise) {
            if (wifiIdentity.text.trim() === "")
                return;
            Network.connectEnterprise(wifiPage.pendingWifi, wifiIdentity.text.trim(), wifiAnonymous.text.trim(), wifiPass.text, wifiPage.eapMethod, wifiPage.phase2Method, wifiCaCert.text.trim());
        } else {
            Network.connectPersonal(wifiPage.pendingWifi, wifiPass.text);
        }
        wifiPage.resetWifiForm();
    }

    Component.onCompleted: {
        Network.pageOpen = true;
        Network.refresh();
    }

    Component.onDestruction: {
        Network.clearPassword();
        Network.pageOpen = false;
    }

    spacing: 18

    // =========================================================================
    // Wi-Fi Radio & Active Connection Info
    // =========================================================================
    Group {
        title: "Wi-Fi"

        PanelMessage {
            width: parent.width
            visible: !Network.available && !SettingsContext.searching
            warning: true
            text: "nmcli was not found. Wi-Fi controls require NetworkManager."
        }

        ToggleRow {
            label: "Wi-Fi radio"
            applies: Network.available && Network.wifiDevice !== null
            checked: Network.wifiRadio
            onToggled: Network.setWifiRadio(!Network.wifiRadio)
        }

        // Active Wi-Fi status header
        Item {
            id: wifiStatusRow

            readonly property bool hit: Network.available && Network.wifiDevice !== null && SettingsContext.shows(wifiStatusRow, "wifi status ssid connected " + Network.ssid)

            width: parent.width
            height: wifiStatusRow.hit ? 38 : 0
            visible: wifiStatusRow.hit

            Row {
                anchors.left: parent.left
                anchors.right: disconnectWifiBtn.visible ? disconnectWifiBtn.left : parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                IconText {
                    anchors.verticalCenter: parent.verticalCenter
                    fillBarHeight: false
                    text: Glyphs.wifi
                    color: Network.wifiConnected ? Theme.accent : Theme.textMuted
                    font.pixelSize: Theme.fontSizeSmall
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 26
                    spacing: 1

                    Text {
                        width: parent.width
                        textFormat: Text.PlainText
                        text: Network.wifiConnected ? Network.ssid : (Network.wifiRadio ? "Not connected" : "Wi-Fi off")
                        color: Theme.textPrimary
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Network.wifiConnected ? Theme.fontWeightStrong : Theme.fontWeightNormal
                        elide: Text.ElideRight
                    }

                    Text {
                        width: parent.width
                        visible: Network.wifiConnected
                        textFormat: Text.PlainText
                        text: "Connected" + (Network.activeAccessPoint ? " · Signal " + Network.activeAccessPoint.signal + "%" + (Network.activeAccessPoint.security ? " · " + Network.activeAccessPoint.security : " · Open") : "") + (Network.wifiDevice ? " · " + Network.wifiDevice.device : "")
                        color: Theme.accent
                        font.family: Theme.sansFamily
                        font.pixelSize: Theme.fontSizeSmall - 1
                        elide: Text.ElideRight
                    }
                }
            }

            PanelButton {
                id: disconnectWifiBtn

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: Network.wifiConnected
                label: "Disconnect"
                available: !Network.busy
                onActivated: Network.disconnect()
            }
        }

        ToggleRow {
            label: "Connect automatically"
            applies: Network.available && Network.wifiConnected && Network.activeConnection !== ""
            checked: Network.autoconnect
            onToggled: Network.setAutoconnect(!Network.autoconnect)
        }

        ChoiceRow {
            label: "Wi-Fi MAC privacy"
            applies: Network.available && Network.wifiConnected && Network.activeConnection !== ""
            options: [
                { value: "permanent", label: "Permanent" },
                { value: "random", label: "Random" },
                { value: "stable", label: "Stable" }
            ]
            current: Network.macMode
            onPicked: value => Network.setMacMode(value)
        }
    }

    // =========================================================================
    // Connection Info (SSID, Signal, IPv4/IPv6, Gateway, DNS, MAC, Password)
    // =========================================================================
    Group {
        title: "Connection info"

        PanelMessage {
            width: parent.width
            visible: Network.available && !Network.wifiConnected && !SettingsContext.searching
            text: "Connect to a Wi-Fi network to view IP, gateway, DNS, signal, and password details."
        }

        Item {
            id: wifiInfoBox

            readonly property bool hit: Network.available && Network.wifiConnected && SettingsContext.shows(wifiInfoBox, "connection info ssid signal ip ipv4 ipv6 gateway dns mac password " + Network.ssid + " " + Network.ipAddress + " " + Network.ipv6Address + " " + Network.gateway + " " + Network.dnsServers)

            width: parent.width
            height: wifiInfoBox.hit ? wifiInfoCol.implicitHeight : 0
            visible: wifiInfoBox.hit

            Column {
                id: wifiInfoCol

                width: parent.width
                spacing: 4

                Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: "SSID: " + Network.ssid + (Network.activeAccessPoint ? "   ·   Signal: " + Network.activeAccessPoint.signal + "%" : "")
                    color: Theme.textPrimary
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.fontSizeSmall - 1
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    visible: Network.wifiDevice !== null
                    textFormat: Text.PlainText
                    text: "Interface: " + (Network.wifiDevice ? Network.wifiDevice.device : "") + "   ·   MAC mode: " + Network.macMode
                    color: Theme.textSecondary
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.fontSizeSmall - 1
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    visible: Network.ipAddress !== ""
                    textFormat: Text.PlainText
                    text: "IPv4: " + Network.ipAddress + (Network.gateway !== "" ? "   ·   Gateway: " + Network.gateway : "")
                    color: Theme.textSecondary
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.fontSizeSmall - 1
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    visible: Network.dnsServers !== ""
                    textFormat: Text.PlainText
                    text: "DNS4: " + Network.dnsServers
                    color: Theme.textMuted
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.fontSizeSmall - 1
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    visible: Network.ipv6Address !== ""
                    textFormat: Text.PlainText
                    text: "IPv6: " + Network.ipv6Address + (Network.ipv6Gateway !== "" ? "   ·   GW: " + Network.ipv6Gateway : "")
                    color: Theme.textSecondary
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.fontSizeSmall - 1
                    elide: Text.ElideRight
                }

                Text {
                    width: parent.width
                    visible: Network.ipv6Dns !== ""
                    textFormat: Text.PlainText
                    text: "DNS6: " + Network.ipv6Dns
                    color: Theme.textMuted
                    font.family: Theme.monoFamily
                    font.pixelSize: Theme.fontSizeSmall - 1
                    elide: Text.ElideRight
                }

                Row {
                    spacing: 6
                    topPadding: 6

                    PanelButton {
                        visible: Network.ipAddress !== ""
                        label: "Copy IPv4"
                        onActivated: Network.copyText(Network.ipAddress.split("/")[0])
                    }

                    PanelButton {
                        visible: Network.ipv6Address !== ""
                        label: "Copy IPv6"
                        onActivated: Network.copyText(Network.ipv6Address.split("/")[0])
                    }

                    PanelButton {
                        visible: Network.wifiConnected && Network.activeConnection !== ""
                        label: Network.revealedPassword !== "" ? "Hide password" : "Show Wi-Fi password"
                        onActivated: {
                            if (Network.revealedPassword !== "")
                                Network.clearPassword();
                            else
                                Network.revealWifiPassword();
                        }
                    }
                }

                Row {
                    visible: Network.revealedPassword !== ""
                    spacing: 8
                    topPadding: 4

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: "Password: " + Network.revealedPassword
                        color: Theme.accent
                        font.family: Theme.monoFamily
                        font.pixelSize: Theme.fontSizeSmall - 1
                    }

                    PanelButton {
                        label: "Copy"
                        onActivated: Network.copyText(Network.revealedPassword)
                    }
                }
            }
        }
    }

    // =========================================================================
    // Available Wi-Fi Networks
    // =========================================================================
    Group {
        title: "Available networks"

        ButtonRow {
            label: Network.scanning ? "Scanning for Wi-Fi networks..." : "Scan for Wi-Fi networks"
            applies: Network.available && Network.wifiRadio
            enabledAction: !Network.scanning && !Network.busy
            onTriggered: Network.rescan()
        }

        // Inline password / WPA-Enterprise prompt
        Item {
            id: wifiPassBox

            readonly property bool hit: wifiPage.pendingWifi !== "" && !SettingsContext.searching

            width: parent.width
            height: wifiPassBox.hit ? wifiPassCol.implicitHeight : 0
            visible: wifiPassBox.hit

            Column {
                id: wifiPassCol

                width: parent.width
                spacing: 8

                TextField {
                    id: wifiIdentity

                    width: parent.width
                    visible: wifiPage.pendingEnterprise
                    label: "Identity (" + wifiPage.pendingWifi + ")"
                    placeholder: "you@institution.edu"
                    onAccepted: wifiPass.focusInput()
                }

                TextField {
                    id: wifiPass

                    width: parent.width
                    label: "Password for " + wifiPage.pendingWifi
                    secret: true
                    onAccepted: wifiPage.submitWifiForm()
                }

                ChoiceRow {
                    label: "EAP method"
                    applies: wifiPage.pendingEnterprise
                    options: [
                        { value: "peap", label: "PEAP" },
                        { value: "ttls", label: "TTLS" }
                    ]
                    current: wifiPage.eapMethod
                    onPicked: value => wifiPage.eapMethod = value
                }

                ChoiceRow {
                    label: "Phase 2"
                    applies: wifiPage.pendingEnterprise
                    options: [
                        { value: "mschapv2", label: "MSCHAPv2" },
                        { value: "pap", label: "PAP" },
                        { value: "gtc", label: "GTC" }
                    ]
                    current: wifiPage.phase2Method
                    onPicked: value => wifiPage.phase2Method = value
                }

                TextField {
                    id: wifiAnonymous

                    width: parent.width
                    visible: wifiPage.pendingEnterprise
                    label: "Anonymous identity (optional)"
                    placeholder: "anonymous@institution.edu"
                }

                TextField {
                    id: wifiCaCert

                    width: parent.width
                    visible: wifiPage.pendingEnterprise
                    label: "CA certificate (optional)"
                    placeholder: "/path/to/ca.pem"
                }

                Row {
                    anchors.right: parent.right
                    spacing: 6

                    PanelButton {
                        label: "Cancel"
                        onActivated: wifiPage.resetWifiForm()
                    }

                    PanelButton {
                        label: "Connect"
                        accented: true
                        available: !Network.busy && wifiPass.text !== "" && (!wifiPage.pendingEnterprise || wifiIdentity.text.trim() !== "")
                        onActivated: wifiPage.submitWifiForm()
                    }
                }
            }
        }

        Repeater {
            model: Network.available && Network.wifiRadio ? wifiPage.wifiPoints : []

            delegate: Item {
                id: apRow

                required property var modelData

                readonly property bool saved: Network.isSaved(apRow.modelData.ssid)
                readonly property bool hit: SettingsContext.shows(apRow, "wifi network " + apRow.modelData.ssid)

                width: parent.width
                height: apRow.hit ? 40 : 0
                visible: apRow.hit

                Row {
                    anchors.left: parent.left
                    anchors.right: apBtns.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    IconText {
                        anchors.verticalCenter: parent.verticalCenter
                        fillBarHeight: false
                        text: Glyphs.wifi
                        color: apRow.modelData.active ? Theme.accent : Theme.textMuted
                        font.pixelSize: Theme.fontSizeSmall
                    }

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 24
                        spacing: 1

                        Text {
                            width: parent.width
                            textFormat: Text.PlainText
                            text: apRow.modelData.ssid
                            color: Theme.textPrimary
                            font.family: Theme.sansFamily
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: apRow.modelData.active ? Theme.fontWeightStrong : Theme.fontWeightNormal
                            elide: Text.ElideRight
                        }

                        Text {
                            width: parent.width
                            textFormat: Text.PlainText
                            text: (apRow.modelData.active ? "Connected" : (apRow.saved ? "Saved" : (apRow.modelData.security || "Open"))) + " · " + apRow.modelData.signal + "%"
                            color: apRow.modelData.active ? Theme.accent : Theme.textMuted
                            font.family: Theme.sansFamily
                            font.pixelSize: Theme.fontSizeSmall - 1
                            elide: Text.ElideRight
                        }
                    }
                }

                Row {
                    id: apBtns

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    PanelButton {
                        label: apRow.modelData.active ? "Disconnect" : "Connect"
                        accented: !apRow.modelData.active
                        available: !Network.busy
                        onActivated: {
                            if (apRow.modelData.active)
                                Network.disconnect();
                            else
                                wifiPage.connectWifi(apRow.modelData);
                        }
                    }

                    PanelButton {
                        visible: apRow.saved
                        glyph: Glyphs.xmark
                        available: !Network.busy
                        onActivated: Network.forget(apRow.modelData.ssid)
                    }
                }
            }
        }

        ButtonRow {
            label: wifiPage.hiddenOpen ? "Hide hidden network form" : "Connect to a hidden Wi-Fi network"
            applies: Network.available && Network.wifiRadio
            onTriggered: wifiPage.hiddenOpen = !wifiPage.hiddenOpen
        }

        Item {
            id: hiddenBox

            readonly property bool hit: wifiPage.hiddenOpen && Network.available && Network.wifiRadio && !SettingsContext.searching

            width: parent.width
            height: hiddenBox.hit ? hiddenCol.implicitHeight : 0
            visible: hiddenBox.hit

            Column {
                id: hiddenCol

                width: parent.width
                spacing: 8

                TextField {
                    id: hiddenSsid

                    width: parent.width
                    label: "Hidden network SSID"
                    placeholder: "Network name"
                    onAccepted: hiddenPass.focusInput()
                }

                TextField {
                    id: hiddenPass

                    width: parent.width
                    label: "Password (leave empty if open)"
                    secret: true
                    onAccepted: {
                        if (hiddenSsid.text.trim() !== "") {
                            Network.connectHidden(hiddenSsid.text.trim(), hiddenPass.text);
                            hiddenSsid.clear();
                            hiddenPass.clear();
                            wifiPage.hiddenOpen = false;
                        }
                    }
                }

                Row {
                    anchors.right: parent.right
                    spacing: 6

                    PanelButton {
                        label: "Cancel"
                        onActivated: {
                            hiddenSsid.clear();
                            hiddenPass.clear();
                            wifiPage.hiddenOpen = false;
                        }
                    }

                    PanelButton {
                        label: "Connect"
                        accented: true
                        available: !Network.busy && hiddenSsid.text.trim() !== ""
                        onActivated: {
                            Network.connectHidden(hiddenSsid.text.trim(), hiddenPass.text);
                            hiddenSsid.clear();
                            hiddenPass.clear();
                            wifiPage.hiddenOpen = false;
                        }
                    }
                }
            }
        }

        PanelMessage {
            width: parent.width
            visible: Network.lastError !== "" && !SettingsContext.searching
            warning: true
            text: Network.lastError
        }
    }

    // =========================================================================
    // Saved Wi-Fi Profiles
    // =========================================================================
    Group {
        title: "Saved Wi-Fi networks"

        PanelMessage {
            width: parent.width
            visible: Network.available && Network.savedNames.length === 0 && !SettingsContext.searching
            text: "No saved Wi-Fi profiles yet."
        }

        Repeater {
            model: Network.available ? Network.savedNames : []

            delegate: Item {
                id: savedRow

                required property string modelData

                readonly property bool isCurrent: Network.wifiConnected && Network.ssid === savedRow.modelData
                readonly property bool hit: SettingsContext.shows(savedRow, "saved wifi profile " + savedRow.modelData)

                width: parent.width
                height: savedRow.hit ? 34 : 0
                visible: savedRow.hit

                Text {
                    anchors.left: parent.left
                    anchors.right: savedBtns.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: savedRow.isCurrent ? (savedRow.modelData + "  (connected)") : savedRow.modelData
                    color: savedRow.isCurrent ? Theme.accent : Theme.textPrimary
                    font.family: Theme.sansFamily
                    font.pixelSize: Theme.fontSizeSmall
                    elide: Text.ElideRight
                }

                Row {
                    id: savedBtns

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6

                    PanelButton {
                        label: savedRow.isCurrent ? "Disconnect" : "Connect"
                        available: !Network.busy && Network.wifiRadio
                        onActivated: {
                            if (savedRow.isCurrent)
                                Network.disconnect();
                            else
                                Network.connectSaved(savedRow.modelData);
                        }
                    }

                    PanelButton {
                        glyph: Glyphs.xmark
                        available: !Network.busy
                        onActivated: Network.forget(savedRow.modelData)
                    }
                }
            }
        }
    }
}
