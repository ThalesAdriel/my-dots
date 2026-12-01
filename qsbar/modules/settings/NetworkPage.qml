pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "root:/config"
import "root:/components"
import "root:/services"

Column {
    id: networkPage

    property string tab: "wired"
    property bool customDnsOpen: false
    property bool manualIpv4Open: false
    property bool hotspotOpen: false
    property string wgImportPath: ""

    Component.onCompleted: {
        Network.pageOpen = true;
        Network.refresh();
    }

    Component.onDestruction: {
        Network.pageOpen = false;
    }

    spacing: 18

    SubTabs {
        tabs: [
            {
                value: "wired",
                label: "Wired & IP"
            },
            {
                value: "vpn",
                label: "VPN & WireGuard"
            }
        ]
        current: networkPage.tab
        onPicked: value => networkPage.tab = value
    }

    Column {
        id: wiredTab

        readonly property string searchTitle: "Network ethernet wired lan dns ipv4 ipv6 hotspot"
        readonly property bool hit: SettingsContext.searching && SettingsContext.anyHit(wiredTab.children)

        width: parent.width
        spacing: 18
        visible: SettingsContext.searching ? wiredTab.hit : networkPage.tab === "wired"

        Group {
            title: "Wired & Ethernet"

            PanelMessage {
                width: parent.width
                visible: !Network.available && !SettingsContext.searching
                warning: true
                text: "nmcli was not found. Network controls require NetworkManager."
            }

            PanelMessage {
                width: parent.width
                visible: Network.available && Network.ethernetDevices.length === 0 && !SettingsContext.searching
                text: "No Ethernet interfaces detected."
            }

            Repeater {
                model: Network.available ? Network.ethernetDevices : []

                delegate: Item {
                    id: ethDevRow

                    required property var modelData

                    readonly property bool isConnected: ethDevRow.modelData.state === "connected"
                    readonly property bool isUnavailable: ethDevRow.modelData.state === "unavailable" || ethDevRow.modelData.state === "unmanaged"
                    readonly property bool hit: SettingsContext.shows(ethDevRow, "ethernet wired cable lan " + ethDevRow.modelData.device + " " + ethDevRow.modelData.connection + " " + ethDevRow.modelData.state)

                    width: parent.width
                    height: ethDevRow.hit ? 40 : 0
                    visible: ethDevRow.hit

                    Row {
                        anchors.left: parent.left
                        anchors.right: ethDevBtn.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        IconText {
                            anchors.verticalCenter: parent.verticalCenter
                            fillBarHeight: false
                            text: Glyphs.networkWired
                            color: ethDevRow.isConnected ? Theme.accent : Theme.textMuted
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 26
                            spacing: 1

                            Text {
                                width: parent.width
                                textFormat: Text.PlainText
                                text: "Wired (" + ethDevRow.modelData.device + ")" + (ethDevRow.modelData.connection && ethDevRow.modelData.connection !== "--" ? " · " + ethDevRow.modelData.connection : "")
                                color: Theme.textPrimary
                                font.family: Theme.sansFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: ethDevRow.isConnected ? Theme.fontWeightStrong : Theme.fontWeightNormal
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                textFormat: Text.PlainText
                                text: ethDevRow.isConnected ? "Connected" : (ethDevRow.isUnavailable ? "Cable unplugged (" + ethDevRow.modelData.state + ")" : "Disconnected")
                                color: ethDevRow.isConnected ? Theme.accent : Theme.textMuted
                                font.family: Theme.sansFamily
                                font.pixelSize: Theme.fontSizeSmall - 1
                                elide: Text.ElideRight
                            }
                        }
                    }

                    PanelButton {
                        id: ethDevBtn

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        label: ethDevRow.isConnected ? "Disconnect" : "Connect"
                        accented: !ethDevRow.isConnected && !ethDevRow.isUnavailable
                        available: !Network.busy && !ethDevRow.isUnavailable
                        onActivated: Network.toggleEthernet(ethDevRow.modelData.device, ethDevRow.isConnected)
                    }
                }
            }

            // Active connection IPv4 / IPv6 summary
            Item {
                id: ipInfoRow

                readonly property bool hasIp: Network.available && Network.connected && (Network.ipAddress !== "" || Network.ipv6Address !== "")
                readonly property bool hit: ipInfoRow.hasIp && SettingsContext.shows(ipInfoRow, "ip ipv4 ipv6 address gateway dns " + Network.ipAddress + " " + Network.ipv6Address + " " + Network.gateway + " " + Network.dnsServers + " " + Network.ipv6Dns)

                width: parent.width
                height: ipInfoRow.hit ? ipInfoCol.implicitHeight : 0
                visible: ipInfoRow.hit

                Column {
                    id: ipInfoCol

                    width: parent.width
                    spacing: 2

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
                        topPadding: 4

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
                    }
                }
            }
        }

        Group {
            title: "DNS, IPv4 & IPv6"

            ToggleRow {
                label: "Connect automatically"
                applies: Network.available && Network.connected && Network.activeConnection !== ""
                checked: Network.autoconnect
                onToggled: Network.setAutoconnect(!Network.autoconnect)
            }

            ChoiceRow {
                label: "DNS"
                applies: Network.available && Network.connected && Network.activeConnection !== ""
                options: [
                    { value: "auto", label: "Auto" },
                    { value: "cloudflare", label: "Cloudflare" },
                    { value: "google", label: "Google" },
                    { value: "quad9", label: "Quad9" },
                    { value: "custom", label: "Custom" }
                ]
                current: networkPage.customDnsOpen ? "custom" : Network.dnsPreset
                onPicked: value => {
                    if (value === "custom") {
                        networkPage.customDnsOpen = true;
                        customDnsField.text = Network.customDns;
                        Qt.callLater(customDnsField.focusInput);
                    } else {
                        networkPage.customDnsOpen = false;
                        Network.setDnsPreset(value, "");
                    }
                }
            }

            Item {
                id: customDnsBox

                readonly property bool hit: networkPage.customDnsOpen && Network.available && Network.connected && !SettingsContext.searching

                width: parent.width
                height: customDnsBox.hit ? customDnsCol.implicitHeight : 0
                visible: customDnsBox.hit

                Column {
                    id: customDnsCol

                    width: parent.width
                    spacing: 8

                    TextField {
                        id: customDnsField

                        width: parent.width
                        label: "Custom DNS servers (space or comma separated)"
                        placeholder: "1.1.1.1 9.9.9.9"
                        onAccepted: {
                            Network.setDnsPreset("custom", customDnsField.text);
                            networkPage.customDnsOpen = false;
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        spacing: 6

                        PanelButton {
                            label: "Cancel"
                            onActivated: networkPage.customDnsOpen = false
                        }

                        PanelButton {
                            label: "Apply DNS"
                            accented: true
                            available: !Network.busy && customDnsField.text.trim() !== ""
                            onActivated: {
                                Network.setDnsPreset("custom", customDnsField.text);
                                networkPage.customDnsOpen = false;
                            }
                        }
                    }
                }
            }

            ChoiceRow {
                label: "IPv4"
                applies: Network.available && Network.connected && Network.activeConnection !== ""
                options: [
                    { value: "auto", label: "Auto (DHCP)" },
                    { value: "manual", label: "Manual" }
                ]
                current: networkPage.manualIpv4Open ? "manual" : (Network.ipv4Method === "manual" ? "manual" : "auto")
                onPicked: value => {
                    if (value === "manual") {
                        networkPage.manualIpv4Open = true;
                        manualIpField.text = Network.ipAddress;
                        manualGwField.text = Network.gateway;
                        Qt.callLater(manualIpField.focusInput);
                    } else {
                        networkPage.manualIpv4Open = false;
                        Network.setIpv4Auto();
                    }
                }
            }

            Item {
                id: manualIpv4Box

                readonly property bool hit: networkPage.manualIpv4Open && Network.available && Network.connected && !SettingsContext.searching

                width: parent.width
                height: manualIpv4Box.hit ? manualIpv4Col.implicitHeight : 0
                visible: manualIpv4Box.hit

                Column {
                    id: manualIpv4Col

                    width: parent.width
                    spacing: 8

                    TextField {
                        id: manualIpField

                        width: parent.width
                        label: "IPv4 Address (CIDR)"
                        placeholder: "192.168.1.50/24"
                        onAccepted: manualGwField.focusInput()
                    }

                    TextField {
                        id: manualGwField

                        width: parent.width
                        label: "Gateway (optional)"
                        placeholder: "192.168.1.1"
                        onAccepted: {
                            Network.setIpv4Manual(manualIpField.text, manualGwField.text);
                            networkPage.manualIpv4Open = false;
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        spacing: 6

                        PanelButton {
                            label: "Cancel"
                            onActivated: networkPage.manualIpv4Open = false
                        }

                        PanelButton {
                            label: "Apply IPv4"
                            accented: true
                            available: !Network.busy && manualIpField.text.trim() !== ""
                            onActivated: {
                                Network.setIpv4Manual(manualIpField.text, manualGwField.text);
                                networkPage.manualIpv4Open = false;
                            }
                        }
                    }
                }
            }

            ChoiceRow {
                label: "IPv6"
                applies: Network.available && Network.connected && Network.activeConnection !== ""
                options: [
                    { value: "auto", label: "Auto" },
                    { value: "disabled", label: "Disabled" },
                    { value: "ignore", label: "Ignore" },
                    { value: "link-local", label: "Link-local" }
                ]
                current: Network.ipv6Method
                onPicked: value => Network.setIpv6Method(value)
            }
        }

        Group {
            title: "Hotspot"

            ButtonRow {
                label: Network.hotspotActive ? "Stop Wi-Fi hotspot" : (networkPage.hotspotOpen ? "Hide Wi-Fi hotspot form" : "Create Wi-Fi hotspot")
                applies: Network.available && Network.wifiDevice !== null
                enabledAction: !Network.busy
                onTriggered: {
                    if (Network.hotspotActive)
                        Network.stopHotspot();
                    else
                        networkPage.hotspotOpen = !networkPage.hotspotOpen;
                }
            }

            Item {
                id: hotspotBox

                readonly property bool hit: networkPage.hotspotOpen && !Network.hotspotActive && Network.available && Network.wifiDevice !== null && !SettingsContext.searching

                width: parent.width
                height: hotspotBox.hit ? hotspotCol.implicitHeight : 0
                visible: hotspotBox.hit

                Column {
                    id: hotspotCol

                    width: parent.width
                    spacing: 8

                    TextField {
                        id: hotspotSsid

                        width: parent.width
                        label: "Hotspot SSID"
                        placeholder: "MyHotspot"
                        onAccepted: hotspotPass.focusInput()
                    }

                    TextField {
                        id: hotspotPass

                        width: parent.width
                        label: "Hotspot password (min 8 chars, empty for open)"
                        secret: true
                        onAccepted: {
                            if (hotspotSsid.text.trim() !== "") {
                                Network.startHotspot(hotspotSsid.text, hotspotPass.text);
                                hotspotPass.clear();
                                networkPage.hotspotOpen = false;
                            }
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        spacing: 6

                        PanelButton {
                            label: "Cancel"
                            onActivated: {
                                hotspotPass.clear();
                                networkPage.hotspotOpen = false;
                            }
                        }

                        PanelButton {
                            label: "Start Hotspot"
                            accented: true
                            available: !Network.busy && hotspotSsid.text.trim() !== "" && (hotspotPass.text === "" || hotspotPass.text.length >= 8)
                            onActivated: {
                                Network.startHotspot(hotspotSsid.text, hotspotPass.text);
                                hotspotPass.clear();
                                networkPage.hotspotOpen = false;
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
    }

    Column {
        id: vpnTab

        readonly property string searchTitle: "VPN WireGuard tunnel"
        readonly property bool hit: SettingsContext.searching && SettingsContext.anyHit(vpnTab.children)

        width: parent.width
        spacing: 18
        visible: SettingsContext.searching ? vpnTab.hit : networkPage.tab === "vpn"

        Group {
            title: "VPN and WireGuard"

            ToggleRow {
                label: "Auto-connect VPN on startup"
                applies: Network.available
                checked: Settings.vpnAutoconnect
                onToggled: Network.setVpnAutoconnectGlobal(!Settings.vpnAutoconnect)
            }

            PanelMessage {
                width: parent.width
                visible: Network.available && Network.vpns.length === 0 && !SettingsContext.searching
                text: "No VPN or WireGuard profiles configured in NetworkManager yet."
            }

            Repeater {
                model: Network.available ? Network.vpns : []

                delegate: Item {
                    id: vpnRow

                    required property var modelData

                    readonly property bool hit: SettingsContext.shows(vpnRow, "vpn wireguard " + vpnRow.modelData.name)

                    width: parent.width
                    height: vpnRow.hit ? 40 : 0
                    visible: vpnRow.hit

                    Row {
                        anchors.left: parent.left
                        anchors.right: vpnBtns.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        IconText {
                            anchors.verticalCenter: parent.verticalCenter
                            fillBarHeight: false
                            text: Glyphs.shield
                            color: vpnRow.modelData.active ? Theme.accent : Theme.textMuted
                            font.pixelSize: Theme.fontSizeSmall
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 24
                            spacing: 1

                            Text {
                                width: parent.width
                                textFormat: Text.PlainText
                                text: vpnRow.modelData.name
                                color: Theme.textPrimary
                                font.family: Theme.sansFamily
                                font.pixelSize: Theme.fontSizeSmall
                                font.weight: vpnRow.modelData.active ? Theme.fontWeightStrong : Theme.fontWeightNormal
                                elide: Text.ElideRight
                            }

                            Text {
                                width: parent.width
                                textFormat: Text.PlainText
                                text: (vpnRow.modelData.active ? ("Connected · " + vpnRow.modelData.type) : vpnRow.modelData.type) + (vpnRow.modelData.autoconnect ? " · auto-connect on" : " · auto-connect off")
                                color: vpnRow.modelData.active ? Theme.accent : Theme.textMuted
                                font.family: Theme.sansFamily
                                font.pixelSize: Theme.fontSizeSmall - 1
                                elide: Text.ElideRight
                            }
                        }
                    }

                    Row {
                        id: vpnBtns

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        PanelButton {
                            label: vpnRow.modelData.autoconnect ? "Auto: On" : "Auto: Off"
                            accented: vpnRow.modelData.autoconnect === true
                            available: !Network.busy
                            onActivated: Network.setVpnProfileAutoconnect(vpnRow.modelData.name, !vpnRow.modelData.autoconnect)
                        }

                        PanelButton {
                            label: vpnRow.modelData.active ? "Disconnect" : "Connect"
                            accented: !vpnRow.modelData.active
                            available: !Network.busy
                            onActivated: Network.toggleVpn(vpnRow.modelData.name, vpnRow.modelData.active)
                        }

                        PanelButton {
                            glyph: Glyphs.xmark
                            available: !Network.busy
                            onActivated: Network.forget(vpnRow.modelData.name)
                        }
                    }
                }
            }

            FieldRow {
                label: "Import WireGuard (.conf)"
                value: networkPage.wgImportPath
                placeholder: "~/Downloads/wg0.conf"
                browse: "file"
                nameFilters: ["*.conf"]
                applies: Network.available
                onCommitted: text => {
                    if (text.trim() !== "") {
                        Network.importWireguard(text);
                        networkPage.wgImportPath = "";
                    }
                }
            }
        }
    }
}
