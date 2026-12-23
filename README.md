<div align="center">

# MONOLITH — Hyprland 0.53+ & Quickshell

**Strict `0px` solid-monotone EndeavourOS desktop rice with wallpaper-adaptive WCAG palette and matching GRUB2 theme.**

![EndeavourOS](https://img.shields.io/badge/EndeavourOS-Rolling-181818?style=flat-square&labelColor=101010&color=333333)
![Hyprland](https://img.shields.io/badge/Hyprland-0.53%2B%20match%3A-181818?style=flat-square&labelColor=101010&color=333333)
![Quickshell](https://img.shields.io/badge/Quickshell-Qt6%20Native-181818?style=flat-square&labelColor=101010&color=333333)
![Geometry](https://img.shields.io/badge/Geometry-0px%20%7C%201px%20border-181818?style=flat-square&labelColor=101010&color=333333)
![WCAG](https://img.shields.io/badge/Contrast-5.9%3A1%20--%2015.8%3A1-181818?style=flat-square&labelColor=101010&color=333333)

<br/>

![Monolith Desktop — 1920x1080 Full HD](assets/preview-desktop.png)

</div>

---

## Core Design & Architecture

- **Sharp `0px` geometry, opaque surfaces (`opacity = 1.0`):** zero rounding, zero blur, zero drop shadows, zero gradients. Hierarchy comes strictly from surface steps and `1px` hairline borders (`#333333` inactive, `#D4D4D4` active focus).
- **Hyprland 0.53+ native rules:** modern `windowrule` / `layerrule` `match:` syntax (`blur off`, `no_anim on`, explicit boolean states) — zero deprecated `windowrulev2`.
- **Native Quickshell Qt6 services (zero polling loops):** `Pipewire` + `PwObjectTracker`, `UPower.displayDevice` (auto-hides on desktops without battery), `NotificationServer` + DND, `SystemTray` with `QsMenuAnchor`, socket2 `activelayout` (`EN`/`RU`), `nmcli monitor` event stream, and `IpcHandler` controls.
- **Wallpaper-adaptive monotone palette:** extracts the dominant hue from any wallpaper (`PNG`/`PPM` stdlib, `JPEG`/`WebP` via Pillow/`ffmpeg`/`magick`), enforces WCAG contrast floors mathematically, and hot-reloads `quickshell/Theme.qml` live via `FileView`, syncing `hypr/colors.conf`, `foot/foot.ini`, and `fuzzel/fuzzel.ini`.
- **End-to-end surface parity:** `foot` (1.20+ `[colors-dark]`), `fuzzel`, `hyprlock` (square `0px` password dots), `hypridle`, `slurp`, and a matching `0px` **GRUB2** theme (`grub/monolith/`).

---

## Previews (16:9 Full HD · 1920×1080)

### Wallpaper-Adaptive Mode (`SUPER + W`), Fuzzel, PowerMenu & Invariant Critical `#9E2A2B`

![Wallpaper-Adaptive Desktop — 1920x1080 Full HD](assets/preview-adaptive.png)

### Matching GRUB2 Bootloader (`grub/monolith/`)

![GRUB2 Monolith Bootloader — 1920x1080 Full HD](assets/preview-grub.png)

---

## Palette & Verified Contrast

Canonical source of truth: [`quickshell/Theme.qml`](quickshell/Theme.qml) + [`quickshell/palette.json`](quickshell/palette.json) (mirrored into [`hypr/colors.conf`](hypr/colors.conf), [`foot/foot.ini`](foot/foot.ini), [`fuzzel/fuzzel.ini`](fuzzel/fuzzel.ini), and [`grub/monolith/theme.txt`](grub/monolith/theme.txt)).

| Token | Default Hex | Role | Verified WCAG Contrast |
| --- | --- | --- | --- |
| `bg` | `#101010` | Base floor, top bar, terminal, wallpaper, lockscreen, GRUB | — |
| `surface` | `#181818` | Popups, notifications, OSD, launcher, PowerMenu, GRUB box | — |
| `surfaceRaised` | `#222222` | Hover, active list item, focused controls | — |
| `border` | `#333333` | Inactive `1px` hairline separator | `1.51:1` (structural hairline) |
| `borderActive` | `#D4D4D4` | Active window border & keyboard focus ring | `12.84:1` vs `bg` |
| `fg` | `#EAEAEA` | Primary text & rectilinear `14x14` inline SVG icons | `15.82:1` vs `bg` · `14.76:1` vs `surface` |
| `fgMuted` | `#9E9E9E` | Secondary metadata & empty workspaces | `5.94:1` vs `surfaceRaised` |
| `accent` | `#E5E5E5` | Inverted fill (active workspace, fuzzel/GRUB selection, text `#101010`) | `15.11:1` with `bg` text |
| `urgentBg` | `#9E2A2B` | **Only** battery `<= 10%`, `urgency=critical`, and Reboot/Shutdown confirm | `6.19:1` with `fg` text |

---

## Installation (EndeavourOS)

### 1. Packages

See [`packages.txt`](packages.txt). Do **not** run `dunst`, `mako`, or `waybar` alongside Quickshell.

```bash
sudo pacman -S --needed hyprland hyprlock hypridle xdg-desktop-portal-hyprland \
  qt6-base qt6-declarative qt6-wayland qt6-svg foot fuzzel swaybg python-pillow \
  grim slurp wl-clipboard libnotify pipewire wireplumber upower brightnessctl \
  networkmanager ttf-jetbrains-mono ttf-jetbrains-mono-nerd inter-font

yay -S --needed quickshell-git
```

### 2. Deploy Dotfiles (Idempotent + Automatic Backup)

Existing folders in `~/.config` are backed up to `~/.config/.monolith-backup-<timestamp>` before replacement.

```bash
git clone https://github.com/AyazQurbanov/monolith-hypr-quickshell.git
cd monolith-hypr-quickshell

./install.sh --self-test      # verify backup, deploy, and idempotency in a temp dir
./install.sh --dry-run        # preview planned changes without touching ~/.config
./install.sh --symlink        # deploy via symlinks (or use --copy)
```

### 3. Wallpaper-Adaptive Colors

```bash
~/.config/hypr-scripts/set-wallpaper.sh ~/Pictures/Wallpapers/my-wall.png
~/.config/hypr-scripts/set-wallpaper.sh --pick    # choose via fuzzel (SUPER + W)
~/.config/hypr-scripts/set-wallpaper.sh --reset   # restore pure #101010 (SUPER + Shift + W)
```

### 4. GRUB2 Theme (Optional — GRUB Systems Only)

Automatically backs up `/etc/default/grub`, compiles `JetBrains Mono` `.pf2` fonts via `grub-mkfont` when available, and aborts cleanly on `systemd-boot` installs.

```bash
./grub/install-grub-theme.sh --self-test
./grub/install-grub-theme.sh --dry-run
sudo ./grub/install-grub-theme.sh                 # default #101010 monochrome
sudo ./grub/install-grub-theme.sh --sync-palette  # match current quickshell/palette.json
sudo ./grub/install-grub-theme.sh --uninstall     # remove theme & restore /etc/default/grub
```

---

## Keybinds (`hypr/keybinds.conf`)

| Shortcut | Action |
| --- | --- |
| `SUPER + Return` | Open `foot` terminal |
| `SUPER + D` / `SUPER + Space` | Open `fuzzel` launcher |
| `SUPER + Q` | Close active window |
| `SUPER + H/J/K/L` or Arrows | Move focus |
| `SUPER + Shift + H/J/K/L` or Arrows | Move window |
| `SUPER + Alt + H/J/K/L` / `SUPER + Ctrl + Arrows` | Resize active window |
| `SUPER + 1..9` / `SUPER + Shift + 1..9` | Switch workspace / move window |
| `SUPER + S` / `SUPER + Shift + S` | Toggle scratchpad / send window to scratchpad |
| `SUPER + V` / `SUPER + F` | Floating / Fullscreen |
| `Alt + Shift` (or click `EN`/`RU` in bar) | Switch `us,ru` layout |
| `SUPER + W` / `SUPER + Shift + W` | Pick wallpaper & recolor theme / reset `#101010` |
| `Print` / `SUPER + Shift + P` | Area screenshot (`grim` + `slurp` + `wl-copy`) |
| `Shift + Print` | Full-screen screenshot |
| `SUPER + N` / `SUPER + Shift + N` | Toggle DND / dismiss all notifications |
| `SUPER + Ctrl + L` | Lock session (`hyprlock`) |
| `SUPER + Escape` / `SUPER + Shift + E` | Open `PowerMenu` (`Esc`, Arrows/`HJKL`, `1..4`, `Enter`) |
| `XF86Audio*` / `XF86MonBrightness*` | PipeWire volume (`wpctl`) & brightness (`qs ipc`) with OSD |

---

## Repository Structure

```text
.
├── assets/                   # 1920x1080 16:9 FHD previews
├── hypr/                     # Hyprland 0.53+ (hyprland, colors, rules, keybinds, hyprlock, hypridle)
├── quickshell/               # Qt6 shell (Theme, ShellState, palette.json, Bar, Osd, Notifications, PowerMenu)
├── foot/                     # Wayland-native terminal (foot 1.20+ [colors-dark])
├── fuzzel/                   # 0px solid Wayland launcher
├── grub/                     # 0px GRUB2 Monolith theme, asset generator & safe installer
├── scripts/                  # set-wallpaper.sh, apply-wallpaper-theme.py, screenshot.sh
├── packages.txt              # Minimal EndeavourOS pacman + AUR manifest
└── install.sh                # Idempotent installer with --dry-run, backup, --symlink/--copy, --self-test
```

## Customization & Rollback

- **Monitors:** [`hypr/hyprland.conf`](hypr/hyprland.conf) defaults to `monitor = , preferred, auto, 1`, and [`quickshell/Bar.qml`](quickshell/Bar.qml) spawns one bar per screen via `Variants { model: Quickshell.screens }`. Pin a specific monitor using output from `hyprctl monitors`.
- **Keyboard layout:** edit `kb_layout` / `kb_options` in [`hypr/hyprland.conf`](hypr/hyprland.conf) (e.g., `grp:caps_toggle`).
- **Rollback dotfiles:**
  ```bash
  BACKUP=~/.config/.monolith-backup-<timestamp>
  for item in hypr hypr-scripts quickshell foot fuzzel; do
    rm -rf ~/.config/"$item"
    [ -e "$BACKUP/$item" ] && mv "$BACKUP/$item" ~/.config/"$item"
  done
  hyprctl reload
  ```
