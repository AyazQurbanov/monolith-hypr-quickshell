#!/usr/bin/env python3
"""Generate sharp 0px GRUB2 Monolith theme.txt and 9-slice solid PNGs from palette.json."""
# shortcut: ships 1x1 solid 9-slice PNGs without bundled .pf2 binary fonts; install-grub-theme.sh compiles JetBrains Mono via grub-mkfont on EndeavourOS.

from __future__ import annotations

import argparse
import json
import struct
import zlib
from pathlib import Path

DEFAULT_PALETTE = {
    "bg": "#101010",
    "surface": "#181818",
    "surfaceRaised": "#222222",
    "border": "#333333",
    "borderActive": "#D4D4D4",
    "fg": "#EAEAEA",
    "fgMuted": "#9E9E9E",
    "accent": "#E5E5E5",
    "urgentBg": "#9E2A2B",
}


def hex_to_rgb(h: str) -> tuple[int, int, int]:
    s = h.strip().lstrip("#")
    if len(s) != 6:
        raise ValueError(f"Invalid hex color: {h}")
    return int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)


def write_solid_png(path: Path, rgb: tuple[int, int, int], width: int = 1, height: int = 1) -> None:
    raw = b"".join(b"\x00" + bytes(rgb) * width for _ in range(height))

    def chunk(ctype: bytes, body: bytes) -> bytes:
        return struct.pack(">I", len(body)) + ctype + body + struct.pack(">I", zlib.crc32(ctype + body) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def render_theme_txt(p: dict[str, str], font_main: str, font_small: str) -> str:
    return (
        "# EndeavourOS Monolith — GRUB2 gfxmenu theme\n"
        "# Sharp 0px geometry, solid opaque surfaces, 1px hairline borders.\n\n"
        'title-text: ""\n'
        f'desktop-color: "{p["bg"]}"\n'
        f'terminal-font: "{font_small}"\n'
        'terminal-box: "menu_*.png"\n'
        'terminal-left: "12%"\n'
        'terminal-top: "14%"\n'
        'terminal-width: "76%"\n'
        'terminal-height: "72%"\n'
        'terminal-border: "1"\n\n'
        "+ label {\n"
        "  left = 20%\n"
        "  top = 18%\n"
        "  width = 60%\n"
        "  height = 24\n"
        '  align = "left"\n'
        f'  font = "{font_small}"\n'
        f'  color = "{p["fgMuted"]}"\n'
        '  text = "ENDEAVOUROS  //  MONOLITH"\n'
        "}\n\n"
        "+ boot_menu {\n"
        "  left = 20%\n"
        "  top = 24%\n"
        "  width = 60%\n"
        "  height = 48%\n"
        f'  item_font = "{font_main}"\n'
        f'  item_color = "{p["fg"]}"\n'
        f'  selected_item_font = "{font_main}"\n'
        f'  selected_item_color = "{p["bg"]}"\n'
        "  item_height = 34\n"
        "  item_padding = 12\n"
        "  item_spacing = 4\n"
        "  icon_width = 0\n"
        "  icon_height = 0\n"
        "  item_icon_space = 0\n"
        '  menu_pixmap_style = "menu_*.png"\n'
        '  selected_item_pixmap_style = "select_*.png"\n'
        "  scrollbar = true\n"
        "  scrollbar_width = 2\n"
        '  scrollbar_thumb = "select_c.png"\n'
        "}\n\n"
        "+ progress_bar {\n"
        '  id = "__timeout__"\n'
        "  left = 20%\n"
        "  top = 75%\n"
        "  width = 60%\n"
        "  height = 6\n"
        "  show_text = false\n"
        f'  fg_color = "{p["accent"]}"\n'
        f'  bg_color = "{p["bg"]}"\n'
        f'  border_color = "{p["border"]}"\n'
        "}\n\n"
        "+ label {\n"
        '  id = "__timeout__"\n'
        "  left = 20%\n"
        "  top = 78%\n"
        "  width = 30%\n"
        "  height = 22\n"
        '  align = "left"\n'
        f'  font = "{font_small}"\n'
        f'  color = "{p["fgMuted"]}"\n'
        '  text = "AUTO BOOT IN %dS"\n'
        "}\n\n"
        "+ label {\n"
        "  left = 50%\n"
        "  top = 78%\n"
        "  width = 30%\n"
        "  height = 22\n"
        '  align = "right"\n'
        f'  font = "{font_small}"\n'
        f'  color = "{p["fgMuted"]}"\n'
        '  text = "ENTER: BOOT   E: EDIT   C: CLI"\n'
        "}\n"
    )


def build_theme(out_dir: Path, palette: dict[str, str], font_main: str, font_small: str) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)
    surface_rgb = hex_to_rgb(palette["surface"])
    border_rgb = hex_to_rgb(palette["borderActive"])
    accent_rgb = hex_to_rgb(palette["accent"])

    # Menu box: #181818 solid interior + 1px sharp #D4D4D4 border (0px corners)
    write_solid_png(out_dir / "menu_c.png", surface_rgb, 1, 1)
    for edge in ("n", "s", "e", "w", "nw", "ne", "sw", "se"):
        write_solid_png(out_dir / f"menu_{edge}.png", border_rgb, 1, 1)

    # Selected entry: solid inverted #E5E5E5 bar (0px corners)
    for part in ("c", "n", "s", "e", "w", "nw", "ne", "sw", "se"):
        write_solid_png(out_dir / f"select_{part}.png", accent_rgb, 1, 1)

    theme_text = render_theme_txt(palette, font_main, font_small)
    (out_dir / "theme.txt").write_text(theme_text, encoding="utf-8", newline="\n")


def main() -> int:
    ap = argparse.ArgumentParser(description="Build GRUB2 Monolith 0px theme assets.")
    ap.add_argument("--out-dir", default=str(Path(__file__).resolve().parent), help="Target theme directory")
    ap.add_argument("--palette", help="Path to quickshell/palette.json (defaults to pure #101010 monolith)")
    ap.add_argument("--font-main", default="JetBrains Mono Regular 16", help="GRUB menu font name")
    ap.add_argument("--font-small", default="JetBrains Mono Regular 14", help="GRUB secondary/terminal font name")
    args = ap.parse_args()

    palette = dict(DEFAULT_PALETTE)
    if args.palette:
        p_path = Path(args.palette).expanduser()
        if p_path.is_file():
            loaded = json.loads(p_path.read_text(encoding="utf-8"))
            for key in DEFAULT_PALETTE:
                if key in loaded and isinstance(loaded[key], str):
                    palette[key] = loaded[key]

    build_theme(Path(args.out_dir), palette, args.font_main, args.font_small)
    print(f"[grub] built 0px theme in {args.out_dir} (bg={palette['bg']} accent={palette['accent']})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
