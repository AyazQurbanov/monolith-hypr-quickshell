#!/usr/bin/env python3
"""Wallpaper-adaptive strict monotone palette generator for EndeavourOS Monolith.

Reads a wallpaper image (stdlib PNG/PPM + optional Pillow/ffmpeg/magick for JPEG/WebP),
derives a low-chroma dark monotone palette with mathematically enforced WCAG contrast,
and atomically updates quickshell/palette.json, hypr/colors.conf, foot/foot.ini, and fuzzel/fuzzel.ini.
"""
# shortcut: stdlib decoder covers non-interlaced 8-bit PNG and P6 PPM; JPEG/WebP require python-pillow, ffmpeg, or imagemagick.

from __future__ import annotations

import argparse
import colorsys
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import zlib
from pathlib import Path

DEFAULT_PALETTE: dict[str, str] = {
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


def clamp(v: float, lo: float, hi: float) -> float:
    return max(lo, min(hi, v))


def rgb_to_hex(r: int, g: int, b: int) -> str:
    return f"#{int(clamp(r, 0, 255)):02X}{int(clamp(g, 0, 255)):02X}{int(clamp(b, 0, 255)):02X}"


def hex_to_rgb(h: str) -> tuple[int, int, int]:
    s = h.strip().lstrip("#")
    if len(s) != 6:
        raise ValueError(f"Expected 6-digit hex color, got: {h}")
    return int(s[0:2], 16), int(s[2:4], 16), int(s[4:6], 16)


def hsl_to_hex(h_deg: float, sat: float, lit: float) -> str:
    r, g, b = colorsys.hls_to_rgb((h_deg % 360.0) / 360.0, clamp(lit, 0.0, 1.0), clamp(sat, 0.0, 1.0))
    return rgb_to_hex(round(r * 255), round(g * 255), round(b * 255))


def rel_luminance(hex_color: str) -> float:
    r, g, b = hex_to_rgb(hex_color)
    lin = []
    for ch in (r / 255.0, g / 255.0, b / 255.0):
        lin.append(ch / 12.92 if ch <= 0.04045 else ((ch + 0.055) / 1.055) ** 2.4)
    return 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2]


def contrast_ratio(c1: str, c2: str) -> float:
    l1, l2 = sorted((rel_luminance(c1), rel_luminance(c2)), reverse=True)
    return (l1 + 0.05) / (l2 + 0.05)


def _paeth(a: int, b: int, c: int) -> int:
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    return b if pb <= pc else c


def _sample_png_stdlib(path: Path) -> list[tuple[int, int, int]]:
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("Not a PNG file")
    pos = 8
    width = height = bit_depth = color_type = interlace = 0
    plte: list[tuple[int, int, int]] = []
    idat_parts: list[bytes] = []
    while pos + 8 <= len(data):
        length = struct.unpack(">I", data[pos : pos + 4])[0]
        ctype = data[pos + 4 : pos + 8]
        chunk = data[pos + 8 : pos + 8 + length]
        pos += 12 + length
        if ctype == b"IHDR":
            width, height, bit_depth, color_type, _, _, interlace = struct.unpack(">IIBBBBB", chunk)
        elif ctype == b"PLTE":
            plte = [(chunk[i], chunk[i + 1], chunk[i + 2]) for i in range(0, len(chunk) - 2, 3)]
        elif ctype == b"IDAT":
            idat_parts.append(chunk)
        elif ctype == b"IEND":
            break
    if bit_depth != 8 or interlace != 0 or color_type not in (0, 2, 3, 4, 6):
        raise ValueError("Unsupported PNG variant for stdlib decoder")

    bpp_map = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}
    bpp = bpp_map[color_type]
    stride = width * bpp
    raw = zlib.decompress(b"".join(idat_parts))
    step_y = max(1, height // 64)
    step_x = max(1, width // 64)
    prev = bytearray(stride)
    pixels: list[tuple[int, int, int]] = []
    idx = 0

    for y in range(height):
        flt = raw[idx]
        idx += 1
        row = bytearray(raw[idx : idx + stride])
        idx += stride
        if flt == 1:
            for i in range(bpp, stride):
                row[i] = (row[i] + row[i - bpp]) & 0xFF
        elif flt == 2:
            for i in range(stride):
                row[i] = (row[i] + prev[i]) & 0xFF
        elif flt == 3:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif flt == 4:
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                up = prev[i]
                up_left = prev[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + _paeth(left, up, up_left)) & 0xFF
        prev = row
        if y % step_y != 0:
            continue
        for x in range(0, width, step_x):
            off = x * bpp
            if color_type in (2, 6):
                pixels.append((row[off], row[off + 1], row[off + 2]))
            elif color_type in (0, 4):
                v = row[off]
                pixels.append((v, v, v))
            elif color_type == 3 and row[off] < len(plte):
                pixels.append(plte[row[off]])
    return pixels


def _sample_ppm_stdlib(path: Path) -> list[tuple[int, int, int]]:
    data = path.read_bytes()
    if not data.startswith(b"P6"):
        raise ValueError("Not a P6 PPM file")
    m = re.match(rb"P6\s+(?:#[^\n]*\n\s*)*(\d+)\s+(\d+)\s+(\d+)\s", data)
    if not m:
        raise ValueError("Malformed PPM header")
    w, h = int(m.group(1)), int(m.group(2))
    body = data[m.end() :]
    step_y = max(1, h // 64)
    step_x = max(1, w // 64)
    out: list[tuple[int, int, int]] = []
    for y in range(0, h, step_y):
        for x in range(0, w, step_x):
            off = (y * w + x) * 3
            if off + 2 < len(body):
                out.append((body[off], body[off + 1], body[off + 2]))
    return out


def sample_image_rgb(path: Path) -> list[tuple[int, int, int]]:
    # 1. Pillow (fast C decoder for JPEG/PNG/WebP/BMP)
    try:
        from PIL import Image  # type: ignore

        with Image.open(path) as img:
            small = img.convert("RGB").resize((64, 64))
            return list(small.getdata())
    except Exception:
        pass

    # 2. Stdlib decoders (zero extra packages for standard PNG / PPM)
    suffix = path.suffix.lower()
    if suffix == ".png":
        try:
            return _sample_png_stdlib(path)
        except Exception:
            pass
    if suffix == ".ppm":
        try:
            return _sample_ppm_stdlib(path)
        except Exception:
            pass

    # 3. CLI fallback (magick / ffmpeg) for JPEG/WebP/AVIF when Pillow is absent
    if shutil.which("magick"):
        proc = subprocess.run(
            ["magick", str(path), "-resize", "64x64!", "-depth", "8", "rgb:-"],
            capture_output=True,
            check=True,
        )
        raw = proc.stdout
        return [(raw[i], raw[i + 1], raw[i + 2]) for i in range(0, len(raw) - 2, 3)]

    if shutil.which("ffmpeg"):
        proc = subprocess.run(
            ["ffmpeg", "-v", "error", "-i", str(path), "-vf", "scale=64:64", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
            capture_output=True,
            check=True,
        )
        raw = proc.stdout
        return [(raw[i], raw[i + 1], raw[i + 2]) for i in range(0, len(raw) - 2, 3)]

    raise RuntimeError(
        f"Cannot decode {path.name}: install python-pillow (recommended) or ffmpeg/imagemagick for non-PNG images."
    )


def extract_dominant_hs(pixels: list[tuple[int, int, int]]) -> tuple[float, float]:
    bins = [0.0] * 36
    sat_sum = [0.0] * 36
    hue_sum = [0.0] * 36
    for r, g, b in pixels:
        h, l, s = colorsys.rgb_to_hls(r / 255.0, g / 255.0, b / 255.0)
        if s < 0.06 or l < 0.05 or l > 0.95:
            continue
        weight = (s ** 1.35) * (1.0 - abs(2.0 * l - 1.0) * 0.75)
        bidx = int(h * 36.0) % 36
        bins[bidx] += weight
        sat_sum[bidx] += s * weight
        hue_sum[bidx] += (h * 360.0) * weight

    best = max(range(36), key=lambda i: bins[i])
    if bins[best] <= 1e-6:
        return 0.0, 0.0
    dom_hue = hue_sum[best] / bins[best]
    dom_sat = sat_sum[best] / bins[best]
    return dom_hue, dom_sat


def _ensure_min_contrast(hue: float, sat: float, lit: float, against_hex: str, min_ratio: float, lighter: bool) -> str:
    step = 0.01 if lighter else -0.01
    cur = lit
    for _ in range(40):
        cand = hsl_to_hex(hue, sat, cur)
        if contrast_ratio(cand, against_hex) >= min_ratio:
            return cand
        cur = clamp(cur + step, 0.03, 0.97)
    return hsl_to_hex(hue, sat, cur)


def build_monolith_palette(dom_hue: float, dom_sat: float) -> dict[str, str]:
    if dom_sat < 0.08:
        return dict(DEFAULT_PALETTE)

    # Disciplined low-chroma monotone tinting — calm dark surfaces, zero neon wash.
    s_bg = clamp(dom_sat * 0.28, 0.07, 0.18)
    s_surf = clamp(dom_sat * 0.25, 0.07, 0.16)
    s_raise = clamp(dom_sat * 0.22, 0.06, 0.14)
    s_border = clamp(dom_sat * 0.20, 0.06, 0.14)
    s_active = clamp(dom_sat * 0.30, 0.10, 0.24)
    s_fg = clamp(dom_sat * 0.10, 0.03, 0.08)
    s_muted = clamp(dom_sat * 0.14, 0.04, 0.11)
    s_accent = clamp(dom_sat * 0.42, 0.14, 0.32)

    bg = hsl_to_hex(dom_hue, s_bg, 0.070)
    surface = hsl_to_hex(dom_hue, s_surf, 0.105)
    surface_raised = hsl_to_hex(dom_hue, s_raise, 0.148)
    border = hsl_to_hex(dom_hue, s_border, 0.225)

    urgent_bg = DEFAULT_PALETTE["urgentBg"]
    fg = _ensure_min_contrast(dom_hue, s_fg, 0.925, bg, 14.0, lighter=True)
    if contrast_ratio(fg, urgent_bg) < 5.5:
        fg = _ensure_min_contrast(dom_hue, s_fg, 0.94, urgent_bg, 5.5, lighter=True)
    fg_muted = _ensure_min_contrast(dom_hue, s_muted, 0.650, surface_raised, 5.5, lighter=True)
    border_active = _ensure_min_contrast(dom_hue, s_active, 0.825, bg, 10.5, lighter=True)
    accent = _ensure_min_contrast(dom_hue, s_accent, 0.855, bg, 13.0, lighter=True)

    return {
        "bg": bg,
        "surface": surface,
        "surfaceRaised": surface_raised,
        "border": border,
        "borderActive": border_active,
        "fg": fg,
        "fgMuted": fg_muted,
        "accent": accent,
        "urgentBg": urgent_bg,
    }


def atomic_write(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(dir=str(path.parent), prefix=f".{path.name}.")
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as fh:
            fh.write(content)
        os.replace(tmp_name, path)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise


def _replace_ini_keys(text: str, section: str, updates: dict[str, str]) -> str:
    lines = text.splitlines()
    in_sec = False
    out: list[str] = []
    sec_header = f"[{section}]"
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            in_sec = stripped == sec_header
            out.append(line)
            continue
        if in_sec and "=" in line and not stripped.startswith("#"):
            key = line.split("=", 1)[0].strip()
            if key in updates:
                out.append(f"{key}={updates[key]}")
                continue
        out.append(line)
    return "\n".join(out) + "\n"


def apply_palette_to_configs(palette: dict[str, str], config_dir: Path) -> list[str]:
    updated: list[str] = []
    raw = {k: v.lstrip("#") for k, v in palette.items()}
    low = {k: v.lower() for k, v in raw.items()}

    # 1. quickshell/palette.json (live-watched by Theme.qml via FileView)
    qs_json = config_dir / "quickshell" / "palette.json"
    if qs_json.parent.exists():
        atomic_write(qs_json, json.dumps(palette, indent=2) + "\n")
        updated.append(str(qs_json))

    # 2. hypr/colors.conf (sourced by hyprland.conf & hyprlock.conf)
    hypr_colors = config_dir / "hypr" / "colors.conf"
    if hypr_colors.parent.exists():
        hypr_body = (
            "# Monolith wallpaper-adaptive monotone palette (mirrors quickshell/palette.json)\n\n"
            f"$bg             = rgb({raw['bg']})\n"
            f"$surface        = rgb({raw['surface']})\n"
            f"$surface_raised = rgb({raw['surfaceRaised']})\n"
            f"$border         = rgb({raw['border']})\n"
            f"$border_active  = rgb({raw['borderActive']})\n"
            f"$fg             = rgb({raw['fg']})\n"
            f"$fg_muted       = rgb({raw['fgMuted']})\n"
            f"$accent         = rgb({raw['accent']})\n"
            f"$urgent_bg      = rgb({raw['urgentBg']})\n"
        )
        atomic_write(hypr_colors, hypr_body)
        updated.append(str(hypr_colors))

    # 3. foot/foot.ini ([cursor] & [colors-dark])
    foot_ini = config_dir / "foot" / "foot.ini"
    if foot_ini.exists():
        ft = foot_ini.read_text(encoding="utf-8")
        ft = _replace_ini_keys(ft, "cursor", {"color": f"{low['bg']} {low['accent']}"})
        ft = _replace_ini_keys(
            ft,
            "colors-dark",
            {
                "background": low["bg"],
                "foreground": low["fg"],
                "selection-foreground": low["bg"],
                "selection-background": low["accent"],
                "scrollback-indicator": f"{low['bg']} {low['borderActive']}",
                "urls": low["borderActive"],
                "regular0": low["surface"],
                "regular1": low["urgentBg"],
                "regular7": low["borderActive"],
                "bright7": low["fg"],
            },
        )
        atomic_write(foot_ini, ft)
        updated.append(str(foot_ini))

    # 4. fuzzel/fuzzel.ini ([colors], solid opaque ff alpha)
    fuzzel_ini = config_dir / "fuzzel" / "fuzzel.ini"
    if fuzzel_ini.exists():
        fz = fuzzel_ini.read_text(encoding="utf-8")
        fz = _replace_ini_keys(
            fz,
            "colors",
            {
                "background": f"{low['surface']}ff",
                "text": f"{low['fg']}ff",
                "prompt": f"{low['fgMuted']}ff",
                "placeholder": f"{low['fgMuted']}ff",
                "input": f"{low['fg']}ff",
                "match": f"{low['fg']}ff",
                "selection": f"{low['accent']}ff",
                "selection-text": f"{low['bg']}ff",
                "selection-match": f"{low['bg']}ff",
                "counter": f"{low['fgMuted']}ff",
                "border": f"{low['borderActive']}ff",
            },
        )
        atomic_write(fuzzel_ini, fz)
        updated.append(str(fuzzel_ini))

    return updated


def verify_palette_wcag(p: dict[str, str]) -> None:
    checks = [
        ("fg/bg", p["fg"], p["bg"], 13.5),
        ("fg/surface", p["fg"], p["surface"], 12.0),
        ("fgMuted/surfaceRaised", p["fgMuted"], p["surfaceRaised"], 5.2),
        ("accent/bg", p["accent"], p["bg"], 12.5),
        ("borderActive/bg", p["borderActive"], p["bg"], 10.0),
        ("fg/urgentBg", p["fg"], p["urgentBg"], 5.5),
    ]
    for name, a, b, floor in checks:
        r = contrast_ratio(a, b)
        if r < floor:
            raise AssertionError(f"WCAG check failed for {name}: {r:.2f}:1 < {floor}:1 ({a} vs {b})")


def _write_test_png(path: Path, rgb: tuple[int, int, int]) -> None:
    w, h = 16, 16
    raw = b"".join(b"\x00" + bytes(rgb) * w for _ in range(h))

    def chunk(ctype: bytes, body: bytes) -> bytes:
        return struct.pack(">I", len(body)) + ctype + body + struct.pack(">I", zlib.crc32(ctype + body) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b"")
    path.write_bytes(png)


def run_self_test() -> None:
    repo_root = Path(__file__).resolve().parent.parent
    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp)
        cfg = tmp_path / "cfg"
        for sub in ("quickshell", "hypr", "foot", "fuzzel"):
            shutil.copytree(repo_root / sub, cfg / sub)

        # Test diverse wallpaper hues including pure gray, vivid yellow, cyan, forest, and red
        samples = [
            ("gray.png", (64, 64, 64), True),
            ("forest.png", (38, 118, 66), False),
            ("slate.png", (42, 92, 138), False),
            ("amber.png", (196, 148, 36), False),
            ("crimson.png", (180, 44, 52), False),
        ]
        for fname, rgb, expect_default in samples:
            img = tmp_path / fname
            _write_test_png(img, rgb)
            h, s = extract_dominant_hs(sample_image_rgb(img))
            pal = build_monolith_palette(h, s)
            verify_palette_wcag(pal)
            if expect_default:
                assert pal == DEFAULT_PALETTE, f"Grayscale wallpaper should keep default palette, got {pal}"
            else:
                assert pal["bg"] != DEFAULT_PALETTE["bg"], f"Chromatic wallpaper {fname} did not tint bg"
                assert pal["urgentBg"] == "#9E2A2B", "urgentBg invariant drifted"
            updated = apply_palette_to_configs(pal, cfg)
            assert len(updated) == 4, f"Expected 4 updated targets, got {updated}"
            loaded = json.loads((cfg / "quickshell" / "palette.json").read_text(encoding="utf-8"))
            assert loaded == pal

        # Verify reset restores exact original monolith palette
        apply_palette_to_configs(DEFAULT_PALETTE, cfg)
        assert json.loads((cfg / "quickshell" / "palette.json").read_text(encoding="utf-8")) == DEFAULT_PALETTE
        assert "rgb(101010)" in (cfg / "hypr" / "colors.conf").read_text(encoding="utf-8")
        assert "background=101010" in (cfg / "foot" / "foot.ini").read_text(encoding="utf-8")
        assert "background=181818ff" in (cfg / "fuzzel" / "fuzzel.ini").read_text(encoding="utf-8")
    print("[pass] apply-wallpaper-theme self-test: PNG decode, 5 hues, WCAG contrast, config sync, and reset OK")


def main() -> int:
    ap = argparse.ArgumentParser(description="Adapt EndeavourOS Monolith theme colors to a wallpaper.")
    ap.add_argument("image", nargs="?", help="Path to wallpaper image (PNG/JPEG/WebP/PPM)")
    ap.add_argument("--reset", action="store_true", help="Restore default pure monochrome #101010 palette")
    ap.add_argument("--accent", help="Derive tinted palette directly from a hex seed (e.g. #4A6D8C)")
    ap.add_argument("--config-dir", default=os.environ.get("XDG_CONFIG_HOME") or str(Path.home() / ".config"))
    ap.add_argument("--dry-run", action="store_true", help="Compute and validate palette without writing files")
    ap.add_argument("--no-reload", action="store_true", help="Skip calling hyprctl reload")
    ap.add_argument("--self-test", action="store_true", help="Run isolated self-test and exit")
    args = ap.parse_args()

    if args.self_test:
        run_self_test()
        return 0

    if args.reset:
        palette = dict(DEFAULT_PALETTE)
    elif args.accent:
        r, g, b = hex_to_rgb(args.accent)
        h, _, s = colorsys.rgb_to_hls(r / 255.0, g / 255.0, b / 255.0)
        palette = build_monolith_palette(h * 360.0, max(s, 0.25))
    elif args.image:
        img_path = Path(args.image).expanduser()
        if not img_path.is_file():
            print(f"Error: wallpaper not found: {img_path}", file=sys.stderr)
            return 2
        pixels = sample_image_rgb(img_path)
        dom_h, dom_s = extract_dominant_hs(pixels)
        palette = build_monolith_palette(dom_h, dom_s)
    else:
        ap.print_help(sys.stderr)
        return 2

    verify_palette_wcag(palette)

    if args.dry_run:
        print(json.dumps(palette, indent=2))
        print(
            f"WCAG fg/bg={contrast_ratio(palette['fg'], palette['bg']):.2f}:1 "
            f"accent/bg={contrast_ratio(palette['accent'], palette['bg']):.2f}:1 "
            f"fgMuted/raised={contrast_ratio(palette['fgMuted'], palette['surfaceRaised']):.2f}:1"
        )
        return 0

    updated = apply_palette_to_configs(palette, Path(args.config_dir).expanduser())
    print(f"[theme] bg={palette['bg']} accent={palette['accent']} updated={len(updated)}")

    if not args.no_reload and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and shutil.which("hyprctl"):
        subprocess.run(["hyprctl", "reload"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
