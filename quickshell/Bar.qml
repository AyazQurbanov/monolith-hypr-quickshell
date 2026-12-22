import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

// One 28px solid top bar per connected monitor, separated from windows by a 1px #333333 hairline.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: barWindow
        required property var modelData

        screen: modelData
        anchors {
            top: true
            left: true
            right: true
        }
        implicitHeight: Theme.barHeight
        color: Theme.bg

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell-bar"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        readonly property var hyprMonitor: Hyprland.monitorFor(barWindow.screen)
        readonly property int activeWsId: (hyprMonitor && hyprMonitor.activeWorkspace)
            ? hyprMonitor.activeWorkspace.id
            : (Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1)

        function isWorkspaceOccupied(wsId: int): bool {
            const list = Hyprland.workspaces.values;
            for (let i = 0; i < list.length; i++) {
                if (list[i].id === wsId) return true;
            }
            return false;
        }

        RowLayout {
            anchors {
                fill: parent
                leftMargin: Theme.padSm
                rightMargin: Theme.padSm
                bottomMargin: Theme.hairline
            }
            spacing: Theme.padSm

            // --- Left: Workspaces 1-9 ---
            Row {
                spacing: 2
                Layout.alignment: Qt.AlignVCenter

                Repeater {
                    model: 9

                    Rectangle {
                        id: wsButton
                        required property int index
                        readonly property int wsId: index + 1
                        readonly property bool isActive: barWindow.activeWsId === wsId
                        readonly property bool isOccupied: barWindow.isWorkspaceOccupied(wsId)

                        width: 22
                        height: 20
                        radius: Theme.cornerRadius
                        activeFocusOnTab: true
                        color: isActive
                            ? Theme.accent
                            : (wsMouse.containsMouse ? Theme.surfaceRaised : Theme.bg)
                        border.width: (wsButton.activeFocus || (!isActive && isOccupied)) ? Theme.hairline : 0
                        border.color: wsButton.activeFocus ? Theme.borderActive : Theme.border

                        Behavior on color {
                            ColorAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: String(wsButton.wsId)
                            color: wsButton.isActive
                                ? Theme.bg
                                : (wsButton.isOccupied ? Theme.fg : Theme.fgMuted)
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeSm
                            font.weight: wsButton.isActive ? Font.DemiBold : Font.Normal
                            font.features: Theme.tabularNums
                        }

                        Keys.onReturnPressed: Hyprland.dispatch("workspace " + wsButton.wsId)
                        Keys.onSpacePressed: Hyprland.dispatch("workspace " + wsButton.wsId)

                        MouseArea {
                            id: wsMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: Hyprland.dispatch("workspace " + wsButton.wsId)
                        }
                    }
                }
            }

            Rectangle {
                width: Theme.hairline
                height: 14
                color: Theme.border
                Layout.alignment: Qt.AlignVCenter
            }

            // --- Left-Center: Active window title (cleanly elided) ---
            Text {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                text: (Hyprland.activeToplevel && Hyprland.activeToplevel.title)
                    ? Hyprland.activeToplevel.title
                    : ""
                color: Theme.fgMuted
                font.family: Theme.fontSans
                font.pixelSize: Theme.fontSizeSm
                elide: Text.ElideRight
                maximumLineCount: 1
            }

            // --- Right: System Tray (auto-hides when empty) ---
            Row {
                id: trayRow
                visible: SystemTray.items.values.length > 0
                spacing: 4
                Layout.alignment: Qt.AlignVCenter

                Repeater {
                    model: SystemTray.items

                    Rectangle {
                        id: trayItem
                        required property var modelData

                        width: 20
                        height: 20
                        radius: Theme.cornerRadius
                        color: trayMouse.containsMouse ? Theme.surfaceRaised : "transparent"
                        border.width: trayMouse.containsMouse ? Theme.hairline : 0
                        border.color: Theme.border

                        QsMenuAnchor {
                            id: trayMenu
                            anchor.window: barWindow
                            anchor.item: trayItem
                            menu: trayItem.modelData.menu
                        }

                        Image {
                            anchors.centerIn: parent
                            width: 14
                            height: 14
                            sourceSize: Qt.size(14, 14)
                            source: trayItem.modelData.icon
                            smooth: true
                        }

                        MouseArea {
                            id: trayMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    if (trayItem.modelData.menu) trayMenu.open();
                                } else if (mouse.button === Qt.MiddleButton) {
                                    trayItem.modelData.secondaryActivate();
                                } else if (trayItem.modelData.onlyMenu && trayItem.modelData.menu) {
                                    trayMenu.open();
                                } else {
                                    trayItem.modelData.activate();
                                }
                            }
                            onWheel: wheel => {
                                trayItem.modelData.scroll(wheel.angleDelta.y, false);
                            }
                        }
                    }
                }
            }

            // --- Keyboard Layout (EN / RU) ---
            Rectangle {
                id: kbChip
                implicitWidth: kbLabel.implicitWidth + (Theme.padSm * 2)
                height: 20
                radius: Theme.cornerRadius
                activeFocusOnTab: true
                color: kbMouse.containsMouse ? Theme.surfaceRaised : Theme.surface
                border.width: Theme.hairline
                border.color: kbChip.activeFocus ? Theme.borderActive : Theme.border
                Layout.alignment: Qt.AlignVCenter

                Text {
                    id: kbLabel
                    anchors.centerIn: parent
                    text: ShellState.kbLayout
                    color: Theme.fg
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSm
                    font.weight: Font.Medium
                }

                Keys.onReturnPressed: ShellState.nextLayout()
                Keys.onSpacePressed: ShellState.nextLayout()

                MouseArea {
                    id: kbMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: ShellState.nextLayout()
                }
            }

            // --- Volume (scroll to adjust, click to mute) ---
            Rectangle {
                id: volChip
                implicitWidth: volRow.implicitWidth + (Theme.padSm * 2)
                height: 20
                radius: Theme.cornerRadius
                activeFocusOnTab: true
                color: volMouse.containsMouse ? Theme.surfaceRaised : "transparent"
                border.width: (volChip.activeFocus || volMouse.containsMouse) ? Theme.hairline : 0
                border.color: volChip.activeFocus ? Theme.borderActive : Theme.border
                Layout.alignment: Qt.AlignVCenter

                Row {
                    id: volRow
                    anchors.centerIn: parent
                    spacing: 4

                    Image {
                        width: 14
                        height: 14
                        sourceSize: Qt.size(14, 14)
                        anchors.verticalCenter: parent.verticalCenter
                        source: Theme.svgIcon(
                            ShellState.audioMuted ? "mute" : "volume",
                            ShellState.audioMuted ? Theme.hexFgMuted : Theme.hexFg
                        )
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: ShellState.audioMuted ? "MUTE" : (ShellState.volumePercent + "%")
                        color: ShellState.audioMuted ? Theme.fgMuted : Theme.fg
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSm
                        font.features: Theme.tabularNums
                    }
                }

                Keys.onReturnPressed: ShellState.toggleMute()
                Keys.onSpacePressed: ShellState.toggleMute()

                MouseArea {
                    id: volMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: ShellState.toggleMute()
                    onWheel: wheel => {
                        ShellState.stepVolume(wheel.angleDelta.y > 0 ? 5 : -5);
                    }
                }
            }

            // --- Brightness (shown only when /sys/class/backlight exists) ---
            Rectangle {
                id: brtChip
                visible: ShellState.hasBacklight
                implicitWidth: brtRow.implicitWidth + (Theme.padSm * 2)
                height: 20
                radius: Theme.cornerRadius
                color: brtMouse.containsMouse ? Theme.surfaceRaised : "transparent"
                border.width: brtMouse.containsMouse ? Theme.hairline : 0
                border.color: Theme.border
                Layout.alignment: Qt.AlignVCenter

                Row {
                    id: brtRow
                    anchors.centerIn: parent
                    spacing: 4

                    Image {
                        width: 14
                        height: 14
                        sourceSize: Qt.size(14, 14)
                        anchors.verticalCenter: parent.verticalCenter
                        source: Theme.svgIcon("brightness", Theme.hexFg)
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: ShellState.brightnessPercent + "%"
                        color: Theme.fg
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSm
                        font.features: Theme.tabularNums
                    }
                }

                MouseArea {
                    id: brtMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onWheel: wheel => {
                        ShellState.stepBrightness(wheel.angleDelta.y > 0 ? 5 : -5);
                    }
                }
            }

            // --- Network status ---
            Row {
                spacing: 4
                Layout.alignment: Qt.AlignVCenter

                Image {
                    width: 14
                    height: 14
                    sourceSize: Qt.size(14, 14)
                    anchors.verticalCenter: parent.verticalCenter
                    source: Theme.svgIcon(
                        ShellState.netOnline ? "net" : "netOff",
                        ShellState.netOnline ? Theme.hexFg : Theme.hexFgMuted
                    )
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: ShellState.netLabel
                    color: ShellState.netOnline ? Theme.fg : Theme.fgMuted
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeSm
                }
            }

            // --- Battery (shown only when laptop battery exists; urgentBg <= 10%) ---
            Rectangle {
                visible: ShellState.hasBattery
                implicitWidth: batRow.implicitWidth + (Theme.padSm * 2)
                height: 20
                radius: Theme.cornerRadius
                color: ShellState.batteryCritical ? Theme.urgentBg : "transparent"
                border.width: ShellState.batteryCritical ? Theme.hairline : 0
                border.color: Theme.borderActive
                Layout.alignment: Qt.AlignVCenter

                Row {
                    id: batRow
                    anchors.centerIn: parent
                    spacing: 4

                    Image {
                        width: 14
                        height: 14
                        sourceSize: Qt.size(14, 14)
                        anchors.verticalCenter: parent.verticalCenter
                        source: Theme.svgIcon(
                            ShellState.batteryCharging ? "batteryCharging" : "battery",
                            Theme.hexFg
                        )
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: ShellState.batteryPercent + "%"
                        color: Theme.fg
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSm
                        font.features: Theme.tabularNums
                    }
                }
            }

            // --- DND / Notifications control (left-click toggle DND, right-click clear all) ---
            Rectangle {
                id: dndChip
                implicitWidth: dndRow.implicitWidth + (Theme.padSm * 2)
                height: 20
                radius: Theme.cornerRadius
                activeFocusOnTab: true
                color: ShellState.dnd
                    ? Theme.accent
                    : (dndMouse.containsMouse ? Theme.surfaceRaised : "transparent")
                border.width: (dndChip.activeFocus || dndMouse.containsMouse || ShellState.notifCount > 0) ? Theme.hairline : 0
                border.color: dndChip.activeFocus ? Theme.borderActive : Theme.border
                Layout.alignment: Qt.AlignVCenter

                Row {
                    id: dndRow
                    anchors.centerIn: parent
                    spacing: 4

                    Image {
                        width: 14
                        height: 14
                        sourceSize: Qt.size(14, 14)
                        anchors.verticalCenter: parent.verticalCenter
                        source: Theme.svgIcon(
                            ShellState.dnd ? "bellOff" : "bell",
                            ShellState.dnd ? Theme.hexBg : Theme.hexFg
                        )
                    }

                    Text {
                        visible: ShellState.dnd || ShellState.notifCount > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: ShellState.dnd ? "DND" : String(ShellState.notifCount)
                        color: ShellState.dnd ? Theme.bg : Theme.fg
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeSm
                        font.weight: ShellState.dnd ? Font.DemiBold : Font.Normal
                        font.features: Theme.tabularNums
                    }
                }

                Keys.onReturnPressed: ShellState.dnd = !ShellState.dnd
                Keys.onSpacePressed: ShellState.dnd = !ShellState.dnd

                MouseArea {
                    id: dndMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            ShellState.clearNotifications();
                        } else {
                            ShellState.dnd = !ShellState.dnd;
                        }
                    }
                }
            }

            Rectangle {
                width: Theme.hairline
                height: 14
                color: Theme.border
                Layout.alignment: Qt.AlignVCenter
            }

            // --- Date & Clock (tabular numerals) ---
            Text {
                Layout.alignment: Qt.AlignVCenter
                text: ShellState.clockText
                color: Theme.fg
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeSm
                font.features: Theme.tabularNums
            }

            // --- Power Menu button ---
            Rectangle {
                id: pwrChip
                width: 22
                height: 20
                radius: Theme.cornerRadius
                activeFocusOnTab: true
                color: ShellState.powerMenuOpen
                    ? Theme.accent
                    : (pwrMouse.containsMouse ? Theme.surfaceRaised : Theme.surface)
                border.width: Theme.hairline
                border.color: (pwrChip.activeFocus || ShellState.powerMenuOpen) ? Theme.borderActive : Theme.border
                Layout.alignment: Qt.AlignVCenter

                Image {
                    anchors.centerIn: parent
                    width: 14
                    height: 14
                    sourceSize: Qt.size(14, 14)
                    source: Theme.svgIcon(
                        "power",
                        ShellState.powerMenuOpen ? Theme.hexBg : Theme.hexFg
                    )
                }

                Keys.onReturnPressed: ShellState.powerMenuOpen = !ShellState.powerMenuOpen
                Keys.onSpacePressed: ShellState.powerMenuOpen = !ShellState.powerMenuOpen

                MouseArea {
                    id: pwrMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: ShellState.powerMenuOpen = !ShellState.powerMenuOpen
                }
            }
        }

        // Strict 1px solid bottom separator (#333333)
        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: Theme.hairline
            color: Theme.border
        }
    }
}
