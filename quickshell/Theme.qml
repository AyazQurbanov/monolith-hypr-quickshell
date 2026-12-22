pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Canonical visual tokens for EndeavourOS Monolith.
// Live-reloads from ./palette.json whenever scripts/apply-wallpaper-theme.py updates the wallpaper palette.
Singleton {
    id: root

    // Strict monotone palette (defaults; live-updated from palette.json)
    property color bg: "#101010"
    property color surface: "#181818"
    property color surfaceRaised: "#222222"
    property color border: "#333333"
    property color borderActive: "#D4D4D4"
    property color fg: "#EAEAEA"
    property color fgMuted: "#9E9E9E"
    property color accent: "#E5E5E5"
    property color urgentBg: "#9E2A2B"

    // Hex strings for inline rectilinear SVG stroke coloring
    property string hexBg: "#101010"
    property string hexFg: "#EAEAEA"
    property string hexFgMuted: "#9E9E9E"

    function applyPaletteJson(raw: string): void {
        if (!raw || raw.trim() === "") return;
        try {
            const p = JSON.parse(raw);
            if (p.bg)            { root.bg = p.bg; root.hexBg = p.bg; }
            if (p.surface)       root.surface = p.surface;
            if (p.surfaceRaised) root.surfaceRaised = p.surfaceRaised;
            if (p.border)        root.border = p.border;
            if (p.borderActive)  root.borderActive = p.borderActive;
            if (p.fg)            { root.fg = p.fg; root.hexFg = p.fg; }
            if (p.fgMuted)       { root.fgMuted = p.fgMuted; root.hexFgMuted = p.fgMuted; }
            if (p.accent)        root.accent = p.accent;
            if (p.urgentBg)      root.urgentBg = p.urgentBg;
        } catch (_err) {
            // Keep last valid palette if palette.json is malformed.
        }
    }

    FileView {
        id: paletteFile
        path: Qt.resolvedUrl("./palette.json")
        watchChanges: true
        onFileChanged: this.reload()
        onLoaded: root.applyPaletteJson(this.text())
    }

    // Sharp 0px geometry & compact density
    readonly property int cornerRadius: 0
    readonly property int hairline: 1
    readonly property int barHeight: 28
    readonly property int padXs: 4
    readonly property int padSm: 6
    readonly property int padMd: 10
    readonly property int padLg: 14

    // Typography (Latin + Cyrillic, tabular numerals for metrics)
    readonly property string fontMono: "JetBrains Mono"
    readonly property string fontSans: "Inter"
    readonly property int fontSizeXs: 10
    readonly property int fontSizeSm: 11
    readonly property int fontSizeMd: 12
    readonly property int fontSizeLg: 14
    readonly property var tabularNums: ({ "tnum": 1 })

    // Crisp functional motion (<=120ms, zero bounce)
    readonly property int animMs: 90
    readonly property int osdTimeoutMs: 1200
    readonly property int notifTimeoutMs: 5000

    // Rectilinear 14x14 monochrome SVG icons (square caps, miter joins, zero emoji)
    function svgIcon(name: string, strokeHex: string): string {
        let body = "";
        switch (name) {
        case "volume":
            body = "<polygon points='2,5 5,5 8,2.5 8,11.5 5,9 2,9'/><polyline points='10.2,4.5 11.6,7 10.2,9.5'/>";
            break;
        case "mute":
            body = "<polygon points='2,5 5,5 8,2.5 8,11.5 5,9 2,9'/><line x1='10' y1='5' x2='13' y2='9'/><line x1='13' y1='5' x2='10' y2='9'/>";
            break;
        case "brightness":
            body = "<rect x='4.5' y='4.5' width='5' height='5'/><line x1='7' y1='1.5' x2='7' y2='2.8'/><line x1='7' y1='11.2' x2='7' y2='12.5'/><line x1='1.5' y1='7' x2='2.8' y2='7'/><line x1='11.2' y1='7' x2='12.5' y2='7'/>";
            break;
        case "net":
            body = "<rect x='2' y='2.5' width='10' height='6'/><line x1='7' y1='8.5' x2='7' y2='11.5'/><line x1='4' y1='11.5' x2='10' y2='11.5'/>";
            break;
        case "netOff":
            body = "<rect x='2' y='2.5' width='10' height='6'/><line x1='2' y1='11.5' x2='12' y2='2.5'/>";
            break;
        case "battery":
            body = "<rect x='1.5' y='4' width='9.5' height='6'/><line x1='12.3' y1='5.5' x2='12.3' y2='8.5'/>";
            break;
        case "batteryCharging":
            body = "<rect x='1.5' y='4' width='9.5' height='6'/><line x1='12.3' y1='5.5' x2='12.3' y2='8.5'/><polyline points='6.8,4.8 5.2,7 7.3,7 5.7,9.2'/>";
            break;
        case "bell":
            body = "<polygon points='3.5,9.5 3.5,5 5,3 9,3 10.5,5 10.5,9.5 2,9.5'/><line x1='5.5' y1='11.5' x2='8.5' y2='11.5'/>";
            break;
        case "bellOff":
            body = "<polygon points='3.5,9.5 3.5,5 5,3 9,3 10.5,5 10.5,9.5 2,9.5'/><line x1='2' y1='12' x2='12' y2='2'/>";
            break;
        case "lock":
            body = "<rect x='3' y='6.5' width='8' height='5.5'/><polyline points='4.8,6.5 4.8,3.2 9.2,3.2 9.2,6.5'/>";
            break;
        case "suspend":
            body = "<polyline points='3,4 9,4 3,10 9,10'/><line x1='10.5' y1='7' x2='12.5' y2='7'/>";
            break;
        case "reboot":
            body = "<polyline points='3,8.5 3,3.5 10.5,3.5'/><polyline points='8.5,1.8 10.8,3.5 8.5,5.2'/><polyline points='11,5.5 11,10.5 3.5,10.5'/>";
            break;
        case "power":
        default:
            body = "<line x1='7' y1='1.8' x2='7' y2='7.2'/><polyline points='4.2,4 2.5,5.8 2.5,11.2 11.5,11.2 11.5,5.8 9.8,4'/>";
            break;
        }
        const svg = "<svg xmlns='http://www.w3.org/2000/svg' width='14' height='14' viewBox='0 0 14 14' fill='none' stroke='"
            + strokeHex + "' stroke-width='1.4' stroke-linecap='square' stroke-linejoin='miter'>" + body + "</svg>";
        return "data:image/svg+xml;utf8," + encodeURIComponent(svg);
    }
}
