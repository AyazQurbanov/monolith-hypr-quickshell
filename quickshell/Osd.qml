import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

// Sharp 0px rectangular OSD for volume and brightness (auto-hides after 1.2s).
PanelWindow {
    id: osdWindow

    visible: ShellState.osdVisible
    anchors {
        bottom: true
    }
    margins.bottom: 44
    implicitWidth: 252
    implicitHeight: 36
    exclusiveZone: 0
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
        anchors.fill: parent
        radius: Theme.cornerRadius
        color: Theme.surface
        border.width: Theme.hairline
        border.color: Theme.borderActive

        RowLayout {
            anchors {
                fill: parent
                leftMargin: Theme.padMd
                rightMargin: Theme.padMd
            }
            spacing: Theme.padSm

            Image {
                width: 14
                height: 14
                sourceSize: Qt.size(14, 14)
                Layout.alignment: Qt.AlignVCenter
                source: Theme.svgIcon(
                    ShellState.osdIcon,
                    ShellState.osdMuted ? Theme.hexFgMuted : Theme.hexFg
                )
            }

            Text {
                Layout.preferredWidth: 42
                Layout.alignment: Qt.AlignVCenter
                text: ShellState.osdLabel
                color: ShellState.osdMuted ? Theme.fgMuted : Theme.fg
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeSm
                font.weight: Font.Medium
            }

            Rectangle {
                id: track
                Layout.fillWidth: true
                Layout.preferredHeight: 6
                Layout.alignment: Qt.AlignVCenter
                radius: Theme.cornerRadius
                color: Theme.bg
                border.width: Theme.hairline
                border.color: Theme.border

                Rectangle {
                    anchors {
                        left: parent.left
                        top: parent.top
                        bottom: parent.bottom
                        margins: Theme.hairline
                    }
                    radius: Theme.cornerRadius
                    width: Math.round((track.width - (Theme.hairline * 2)) * (ShellState.osdValue / 100.0))
                    color: ShellState.osdMuted ? Theme.fgMuted : Theme.accent

                    Behavior on width {
                        NumberAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic }
                    }
                }
            }

            Text {
                Layout.preferredWidth: 36
                Layout.alignment: Qt.AlignVCenter
                horizontalAlignment: Text.AlignRight
                text: ShellState.osdValue + "%"
                color: ShellState.osdMuted ? Theme.fgMuted : Theme.fg
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeSm
                font.features: Theme.tabularNums
            }
        }
    }
}
