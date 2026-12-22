pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import QtQuick

// Reactive system state hub using native Quickshell services (zero shell polling loops).
Singleton {
    id: root

    // --- Clock (tabular numerals, in-process QML timer) ---
    property string clockText: Qt.formatDateTime(new Date(), "yyyy-MM-dd  HH:mm")

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.clockText = Qt.formatDateTime(new Date(), "yyyy-MM-dd  HH:mm")
    }

    // --- OSD state ---
    property bool osdVisible: false
    property string osdIcon: "volume"
    property string osdLabel: "VOL"
    property int osdValue: 0
    property bool osdMuted: false

    function triggerOsd(iconName: string, label: string, val: int, muted: bool): void {
        root.osdIcon = iconName;
        root.osdLabel = label;
        root.osdValue = Math.max(0, Math.min(100, val));
        root.osdMuted = muted;
        root.osdVisible = true;
        osdHideTimer.restart();
    }

    Timer {
        id: osdHideTimer
        interval: Theme.osdTimeoutMs
        repeat: false
        onTriggered: root.osdVisible = false
    }

    // --- Audio (native Pipewire tracker) ---
    readonly property PwNode audioSink: Pipewire.defaultAudioSink
    readonly property bool audioReady: Pipewire.ready && root.audioSink !== null && root.audioSink.audio !== null
    readonly property int volumePercent: root.audioReady ? Math.round(root.audioSink.audio.volume * 100) : 0
    readonly property bool audioMuted: root.audioReady ? root.audioSink.audio.muted : false
    property bool audioGuardReady: false

    PwObjectTracker {
        objects: root.audioSink ? [root.audioSink] : []
    }

    Timer {
        interval: 450
        running: true
        repeat: false
        onTriggered: root.audioGuardReady = true
    }

    Connections {
        target: root.audioReady ? root.audioSink.audio : null
        ignoreUnknownSignals: true

        function onVolumeChanged(): void {
            if (!root.audioGuardReady) return;
            root.triggerOsd(root.audioMuted ? "mute" : "volume", root.audioMuted ? "MUTED" : "VOL", root.volumePercent, root.audioMuted);
        }

        function onMutedChanged(): void {
            if (!root.audioGuardReady) return;
            root.triggerOsd(root.audioMuted ? "mute" : "volume", root.audioMuted ? "MUTED" : "VOL", root.volumePercent, root.audioMuted);
        }
    }

    function stepVolume(deltaPercent: int): void {
        if (!root.audioReady) return;
        const next = Math.max(0.0, Math.min(1.0, root.audioSink.audio.volume + (deltaPercent / 100.0)));
        if (deltaPercent > 0 && root.audioSink.audio.muted) {
            root.audioSink.audio.muted = false;
        }
        root.audioSink.audio.volume = next;
    }

    function toggleMute(): void {
        if (!root.audioReady) return;
        root.audioSink.audio.muted = !root.audioSink.audio.muted;
    }

    // --- Battery (native UPower; auto-hidden when no laptop battery is present) ---
    readonly property var batteryDevice: UPower.displayDevice
    readonly property bool hasBattery: root.batteryDevice !== null && root.batteryDevice.ready && root.batteryDevice.isLaptopBattery
    readonly property int batteryPercent: root.hasBattery ? Math.round(root.batteryDevice.percentage * 100) : 100
    readonly property bool batteryCharging: root.hasBattery && (!UPower.onBattery || root.batteryDevice.state === 1 || root.batteryDevice.state === 4)
    readonly property bool batteryCritical: root.hasBattery && !root.batteryCharging && root.batteryPercent <= 10

    // --- Brightness (Quickshell.Io + brightnessctl; hidden on desktops without backlight) ---
    // shortcut: uses brightnessctl CLI via Quickshell.Io, replace with native backlight service if Quickshell adds one.
    property bool hasBacklight: false
    property int brightnessPercent: 100
    property string brightnessStepArg: "5%+"

    function parseBrightnessCsv(raw: string): int {
        const line = raw.trim().split("\n")[0] || "";
        const fields = line.split(",");
        if (fields.length >= 4) {
            const pct = parseInt(fields[3].replace("%", ""), 10);
            if (!isNaN(pct)) return Math.max(0, Math.min(100, pct));
        }
        return -1;
    }

    Process {
        id: backlightProbe
        running: true
        command: ["sh", "-c", "if [ -n \"$(ls -A /sys/class/backlight 2>/dev/null)\" ] && command -v brightnessctl >/dev/null 2>&1; then brightnessctl -m; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                const pct = root.parseBrightnessCsv(this.text);
                if (pct >= 0) {
                    root.hasBacklight = true;
                    root.brightnessPercent = pct;
                }
            }
        }
    }

    Process {
        id: backlightStepProc
        command: ["brightnessctl", "-m", "set", root.brightnessStepArg]
        stdout: StdioCollector {
            onStreamFinished: {
                const pct = root.parseBrightnessCsv(this.text);
                if (pct >= 0) {
                    root.brightnessPercent = pct;
                    root.triggerOsd("brightness", "BRT", pct, false);
                }
            }
        }
    }

    function stepBrightness(deltaPercent: int): void {
        if (!root.hasBacklight || backlightStepProc.running) return;
        const absStep = Math.abs(deltaPercent);
        root.brightnessStepArg = deltaPercent >= 0 ? (absStep + "%+") : (absStep + "%-");
        backlightStepProc.running = true;
    }

    IpcHandler {
        target: "brightness"

        function up(): void {
            root.stepBrightness(5);
        }

        function down(): void {
            root.stepBrightness(-5);
        }
    }

    // --- Keyboard layout (Hyprland socket2 activelayout event, zero polling) ---
    property string kbLayout: "EN"

    function normalizeLayout(raw: string): string {
        const lower = raw.trim().toLowerCase();
        if (!lower) return "EN";
        if (lower.indexOf("rus") !== -1 || lower === "ru") return "RU";
        if (lower.indexOf("eng") !== -1 || lower.indexOf("us") !== -1) return "EN";
        return raw.trim().slice(0, 2).toUpperCase();
    }

    Process {
        id: kbInitProc
        running: true
        command: ["sh", "-c", "hyprctl devices 2>/dev/null | awk -F': ' '/active keymap:/ {print $2; exit}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (this.text.trim() !== "") {
                    root.kbLayout = root.normalizeLayout(this.text);
                }
            }
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event: var): void {
            if (event.name === "activelayout") {
                const parts = String(event.data).split(",");
                root.kbLayout = root.normalizeLayout(parts[parts.length - 1]);
            }
        }
    }

    function nextLayout(): void {
        Hyprland.dispatch("switchxkblayout all next");
    }

    // --- Network status (event-driven nmcli monitor stream + /sys/class/net fallback) ---
    // shortcut: listens to nmcli monitor stream, upgrade to native NetworkManager D-Bus module when Quickshell exposes one.
    property bool netOnline: false
    property string netLabel: "OFF"

    Process {
        id: netMonitorProc
        running: true
        command: ["sh", "-c", "printf 'INIT\\n'; if command -v nmcli >/dev/null 2>&1; then exec nmcli monitor; fi"]
        stdout: SplitParser {
            onRead: _line => netRefreshDebounce.restart()
        }
    }

    Timer {
        id: netRefreshDebounce
        interval: 150
        repeat: false
        onTriggered: {
            if (!netQueryProc.running) netQueryProc.running = true;
        }
    }

    Process {
        id: netQueryProc
        command: [
            "sh", "-c",
            "if command -v nmcli >/dev/null 2>&1; then nmcli -t -f TYPE,STATE,CONNECTION device status 2>/dev/null; " +
            "else for i in /sys/class/net/*; do n=${i##*/}; [ \"$n\" = lo ] && continue; " +
            "[ \"$(cat \"$i/operstate\" 2>/dev/null)\" = up ] && printf 'ethernet:connected:%s\\n' \"$n\"; done; fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.trim().split("\n");
                let foundEth = false;
                let wifiName = "";
                let foundOther = false;
                for (let i = 0; i < lines.length; i++) {
                    const row = lines[i].trim();
                    if (!row) continue;
                    const parts = row.split(":");
                    if (parts.length < 2 || parts[1] !== "connected") continue;
                    if (parts[0] === "ethernet") {
                        foundEth = true;
                    } else if (parts[0] === "wifi") {
                        wifiName = (parts.slice(2).join(":") || "WIFI").slice(0, 12);
                    } else if (parts[0] !== "loopback" && parts[0] !== "bridge") {
                        foundOther = true;
                    }
                }
                if (foundEth) {
                    root.netOnline = true;
                    root.netLabel = "ETH";
                } else if (wifiName !== "") {
                    root.netOnline = true;
                    root.netLabel = wifiName;
                } else if (foundOther) {
                    root.netOnline = true;
                    root.netLabel = "NET";
                } else {
                    root.netOnline = false;
                    root.netLabel = "OFF";
                }
            }
        }
    }

    // --- Notifications & DND (native Quickshell NotificationServer) ---
    // shortcut: DND suppresses low/normal popups while critical alerts still surface for safety, add full mute flag if needed.
    property bool dnd: false
    readonly property alias notifications: notifServer.trackedNotifications
    readonly property int notifCount: notifServer.trackedNotifications.values.length

    NotificationServer {
        id: notifServer
        keepOnReload: true
        bodySupported: true
        urgencySupported: true
        actionsSupported: false

        onNotification: notif => {
            notif.tracked = true;
        }
    }

    function clearNotifications(): void {
        const list = notifServer.trackedNotifications.values.slice();
        for (let i = 0; i < list.length; i++) {
            list[i].dismiss();
        }
    }

    IpcHandler {
        target: "notifications"

        function toggleDnd(): void {
            root.dnd = !root.dnd;
        }

        function dismissAll(): void {
            root.clearNotifications();
        }
    }

    // --- Power menu & session actions ---
    property bool powerMenuOpen: false
    property list<string> pendingPowerCmd: []

    Process {
        id: powerActionProc
        command: root.pendingPowerCmd
    }

    function runPowerAction(actionId: string): void {
        root.powerMenuOpen = false;
        switch (actionId) {
        case "lock":
            root.pendingPowerCmd = ["sh", "-c", "pidof hyprlock >/dev/null 2>&1 || hyprlock"];
            break;
        case "suspend":
            root.pendingPowerCmd = ["systemctl", "suspend"];
            break;
        case "reboot":
            root.pendingPowerCmd = ["systemctl", "reboot"];
            break;
        case "shutdown":
            root.pendingPowerCmd = ["systemctl", "poweroff"];
            break;
        default:
            return;
        }
        powerActionProc.running = true;
    }

    IpcHandler {
        target: "power"

        function toggle(): void {
            root.powerMenuOpen = !root.powerMenuOpen;
        }

        function open(): void {
            root.powerMenuOpen = true;
        }

        function close(): void {
            root.powerMenuOpen = false;
        }
    }
}
