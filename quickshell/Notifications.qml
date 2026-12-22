import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts

// Top-right 0px notification stack.
// Respects DND (suppresses low/normal popups; critical alerts surface in #9E2A2B).
PanelWindow {
    id: notifWindow

    readonly property var visibleNotifications: {
        const all = ShellState.notifications.values;
        const out = [];
        for (let i = 0; i < all.length && out.length < 5; i++) {
            const item = all[i];
            if (!ShellState.dnd || item.urgency === NotificationUrgency.Critical) {
                out.push(item);
            }
        }
        return out;
    }

    visible: visibleNotifications.length > 0
    anchors {
        top: true
        right: true
    }
    margins {
        top: 8
        right: 8
    }
    implicitWidth: 328
    implicitHeight: Math.max(1, stackCol.implicitHeight)
    exclusiveZone: 0
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-notifications"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Column {
        id: stackCol
        width: parent.width
        spacing: 6

        Repeater {
            model: notifWindow.visibleNotifications

            Rectangle {
                id: card
                required property var modelData
                readonly property bool isCritical: modelData.urgency === NotificationUrgency.Critical

                width: stackCol.width
                implicitHeight: contentCol.implicitHeight + (Theme.padMd * 2)
                radius: Theme.cornerRadius
                color: isCritical
                    ? Theme.urgentBg
                    : (cardMouse.containsMouse ? Theme.surfaceRaised : Theme.surface)
                border.width: Theme.hairline
                border.color: (isCritical || cardMouse.containsMouse) ? Theme.borderActive : Theme.border

                Behavior on color {
                    ColorAnimation { duration: Theme.animMs; easing.type: Easing.OutCubic }
                }

                // Auto-dismiss low/normal notifications; critical alerts wait for explicit click.
                Timer {
                    running: !card.isCritical
                    repeat: false
                    interval: (card.modelData.expireTimeout && card.modelData.expireTimeout > 0)
                        ? card.modelData.expireTimeout
                        : Theme.notifTimeoutMs
                    onTriggered: card.modelData.dismiss()
                }

                ColumnLayout {
                    id: contentCol
                    anchors {
                        left: parent.left
                        right: parent.right
                        top: parent.top
                        margins: Theme.padMd
                    }
                    spacing: 4

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.padSm

                        Text {
                            Layout.fillWidth: true
                            text: (card.modelData.appName || "SYSTEM").toUpperCase()
                            color: card.isCritical ? Theme.fg : Theme.fgMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeXs
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }

                        Text {
                            text: card.isCritical ? "CRITICAL [X]" : "[X]"
                            color: card.isCritical ? Theme.fg : Theme.fgMuted
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeXs
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: (card.modelData.summary || "") !== ""
                        text: card.modelData.summary || ""
                        textFormat: Text.PlainText
                        color: Theme.fg
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.fontSizeMd
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: (card.modelData.body || "") !== ""
                        text: card.modelData.body || ""
                        textFormat: Text.PlainText
                        color: card.isCritical ? Theme.fg : Theme.fgMuted
                        font.family: Theme.fontSans
                        font.pixelSize: Theme.fontSizeSm
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                    }
                }

                MouseArea {
                    id: cardMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: card.modelData.dismiss()
                }
            }
        }
    }
}
