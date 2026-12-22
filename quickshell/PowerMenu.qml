import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

// Keyboard-first Power Menu (Esc / Arrows / HJKL / Enter) with confirmation for Reboot & Shutdown.
PanelWindow {
    id: powerWindow

    visible: ShellState.powerMenuOpen
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: -1
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-power"
    WlrLayershell.keyboardFocus: ShellState.powerMenuOpen
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None

    property int selectedIndex: 0
    property string confirmActionId: ""

    readonly property var actions: [
        { id: "lock",     label: "Lock session",      keyHint: "1", destructive: false },
        { id: "suspend",  label: "Suspend system",    keyHint: "2", destructive: false },
        { id: "reboot",   label: "Reboot machine",    keyHint: "3", destructive: true  },
        { id: "shutdown", label: "Power off machine", keyHint: "4", destructive: true  }
    ]

    onVisibleChanged: {
        if (visible) {
            selectedIndex = 0;
            confirmActionId = "";
            keyScope.forceActiveFocus();
        }
    }

    function activateItem(idx: int): void {
        if (idx < 0 || idx >= actions.length) return;
        selectedIndex = idx;
        const item = actions[idx];
        if (item.destructive && confirmActionId !== item.id) {
            confirmActionId = item.id;
            return;
        }
        confirmActionId = "";
        ShellState.runPowerAction(item.id);
    }

    function moveSelection(delta: int): void {
        confirmActionId = "";
        const len = actions.length;
        selectedIndex = (selectedIndex + delta + len) % len;
    }

    // Click outside dialog closes menu
    MouseArea {
        anchors.fill: parent
        onClicked: {
            powerWindow.confirmActionId = "";
            ShellState.powerMenuOpen = false;
        }
    }

    FocusScope {
        id: keyScope
        anchors.centerIn: parent
        width: 300
        height: dialogBox.implicitHeight
        focus: true

        Keys.onPressed: event => {
            switch (event.key) {
            case Qt.Key_Escape:
                if (powerWindow.confirmActionId !== "") {
                    powerWindow.confirmActionId = "";
                } else {
                    ShellState.powerMenuOpen = false;
                }
                event.accepted = true;
                break;
            case Qt.Key_Down:
            case Qt.Key_Right:
            case Qt.Key_J:
            case Qt.Key_L:
            case Qt.Key_Tab:
                powerWindow.moveSelection(1);
                event.accepted = true;
                break;
            case Qt.Key_Up:
            case Qt.Key_Left:
            case Qt.Key_K:
            case Qt.Key_H:
            case Qt.Key_Backtab:
                powerWindow.moveSelection(-1);
                event.accepted = true;
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
            case Qt.Key_Space:
                powerWindow.activateItem(powerWindow.selectedIndex);
                event.accepted = true;
                break;
            case Qt.Key_1:
                powerWindow.activateItem(0);
                event.accepted = true;
                break;
            case Qt.Key_2:
                powerWindow.activateItem(1);
                event.accepted = true;
                break;
            case Qt.Key_3:
                powerWindow.activateItem(2);
                event.accepted = true;
                break;
            case Qt.Key_4:
                powerWindow.activateItem(3);
                event.accepted = true;
                break;
            }
        }

        Rectangle {
            id: dialogBox
            width: parent.width
            implicitHeight: dialogCol.implicitHeight + (Theme.padLg * 2)
            radius: Theme.cornerRadius
            color: Theme.surface
            border.width: Theme.hairline
            border.color: Theme.borderActive

            // Prevent backdrop click-through inside dialog
            MouseArea {
                anchors.fill: parent
            }

            ColumnLayout {
                id: dialogCol
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: Theme.padLg
                }
                spacing: Theme.padSm

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        Layout.fillWidth: true
                        text: "Session Control"
                        color: Theme.fg
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Font.DemiBold
                    }

                    Text {
                        text: "ESC"
                        color: Theme.fgMuted
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeXs
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: Theme.hairline
                    color: Theme.border
                }

                Repeater {
                    model: powerWindow.actions

                    Rectangle {
                        id: rowItem
                        required property var modelData
                        required property int index
                        readonly property bool isSelected: powerWindow.selectedIndex === index
                        readonly property bool isConfirming: powerWindow.confirmActionId === modelData.id

                        Layout.fillWidth: true
                        height: 36
                        radius: Theme.cornerRadius
                        color: isConfirming
                            ? Theme.urgentBg
                            : ((isSelected || rowMouse.containsMouse) ? Theme.surfaceRaised : Theme.bg)
                        border.width: Theme.hairline
                        border.color: (isSelected || isConfirming) ? Theme.borderActive : Theme.border

                        Behavior on color {
                            ColorAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic }
                        }

                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: Theme.padMd
                                rightMargin: Theme.padMd
                            }
                            spacing: Theme.padMd

                            Image {
                                width: 14
                                height: 14
                                sourceSize: Qt.size(14, 14)
                                Layout.alignment: Qt.AlignVCenter
                                source: Theme.svgIcon(rowItem.modelData.id, Theme.hexFg)
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: rowItem.isConfirming
                                    ? ("Confirm " + rowItem.modelData.id + "? [Enter]")
                                    : rowItem.modelData.label
                                color: Theme.fg
                                font.family: Theme.fontSans
                                font.pixelSize: Theme.fontSizeMd
                                font.weight: (rowItem.isSelected || rowItem.isConfirming)
                                    ? Font.DemiBold
                                    : Font.Normal
                            }

                            Text {
                                Layout.alignment: Qt.AlignVCenter
                                text: "[" + rowItem.modelData.keyHint + "]"
                                color: rowItem.isConfirming ? Theme.fg : Theme.fgMuted
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeSm
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: {
                                if (powerWindow.selectedIndex !== rowItem.index) {
                                    powerWindow.confirmActionId = "";
                                    powerWindow.selectedIndex = rowItem.index;
                                }
                            }
                            onClicked: powerWindow.activateItem(rowItem.index)
                        }
                    }
                }
            }
        }
    }
}
