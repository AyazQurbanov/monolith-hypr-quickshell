# EndeavourOS Monolith — Hyprland 0.53+ & Quickshell

Повседневный минималистичный райс для **EndeavourOS** со строгой геометрией `0px`, непрозрачными матовыми поверхностями (`opacity = 1.0`, без blur, теней и градиентов) и единой монохромной палитрой с проверенным WCAG-контрастом.

## Палитра и инварианты

| Токен | Hex | Назначение | Контраст |
| --- | --- | --- | --- |
| `bg` | `#101010` | Базовый фон, панель, терминал, обои, lockscreen | — |
| `surface` | `#181818` | Уведомления, OSD, лаунчер, меню питания | — |
| `surfaceRaised` | `#222222` | Hover, активная строка, поля ввода | — |
| `border` | `#333333` | Неактивная рамка и разделители `1px` | 1.51:1 (декор) |
| `borderActive` | `#D4D4D4` | Активное окно и видимый фокус `1px` | 12.84:1 к `bg` |
| `fg` | `#EAEAEA` | Основной текст и активные SVG-иконки | 15.82:1 к `bg` |
| `fgMuted` | `#9E9E9E` | Вторичные подписи, пустые воркспейсы | ≥5.94:1 |
| `accent` | `#E5E5E5` | Инверсное выделение (текст `#101010`) | 15.11:1 |
| `urgentBg` | `#9E2A2B` | Только батарея ≤10%, `critical` и подтверждение Reboot/Shutdown | 6.19:1 с `fg` |

Единый источник токенов: `quickshell/Theme.qml` (зеркало для Hyprland/hyprlock — `hypr/colors.conf`, для терминала — `foot/foot.ini`, для лаунчера — `fuzzel/fuzzel.ini`).

## Установка на EndeavourOS

1. **Пакеты** (см. `packages.txt`; не ставьте и не запускайте `dunst`/`mako`/`waybar` параллельно с Quickshell):
   ```bash
   sudo pacman -S --needed hyprland hyprlock hypridle xdg-desktop-portal-hyprland \
     qt6-base qt6-declarative qt6-wayland qt6-svg foot fuzzel swaybg grim slurp \
     wl-clipboard libnotify pipewire wireplumber upower brightnessctl networkmanager \
     ttf-jetbrains-mono ttf-jetbrains-mono-nerd inter-font
   yay -S --needed quickshell-git
   ```

2. **Проверка плана и деплой конфигов** (существующие каталоги в `~/.config` автоматически сохраняются в `~/.config/.monolith-backup-<timestamp>`):
   ```bash
   ./install.sh --self-test
   ./install.sh --dry-run
   ./install.sh --symlink        # или ./install.sh --copy
   ```

## Горячие клавиши (`hypr/keybinds.conf`)

| Комбинация | Действие |
| --- | --- |
| `SUPER + Return` | Терминал `foot` |
| `SUPER + D` / `SUPER + Space` | Лаунчер `fuzzel` |
| `SUPER + Q` | Закрыть активное окно |
| `SUPER + H/J/K/L` или стрелки | Перемещение фокуса |
| `SUPER + Shift + H/J/K/L` или стрелки | Перемещение окна |
| `SUPER + Alt + H/J/K/L` / `SUPER + Ctrl + стрелки` | Изменение размера окна |
| `SUPER + 1..9` / `SUPER + Shift + 1..9` | Переключить воркспейс / перенести окно |
| `SUPER + S` / `SUPER + Shift + S` | Показать scratchpad / убрать окно в scratchpad |
| `SUPER + V` / `SUPER + F` | Floating / Fullscreen |
| `Alt + Shift` (или клик по `EN`/`RU` в баре) | Переключение раскладки `us,ru` |
| `Print` / `SUPER + Shift + P` | Скриншот области (`grim` + `slurp` + `wl-copy`) |
| `Shift + Print` | Скриншот всего экрана |
| `SUPER + N` / `SUPER + Shift + N` | Режим DND / закрыть все уведомления |
| `SUPER + Ctrl + L` | Мгновенная блокировка (`hyprlock`) |
| `SUPER + Escape` / `SUPER + Shift + E` | Меню питания (`Esc`, стрелки/`HJKL`, `1..4`, `Enter`) |
| `SUPER + W` / `SUPER + Shift + W` | Выбор обоев + пересчёт палитры (`fuzzel`) / откат в `#101010` |
| `XF86Audio*` / `XF86MonBrightness*` | Громкость (`wpctl`) и яркость (`qs ipc call brightness up/down`) с OSD |

## Адаптация цветов под обои

Скрипт `scripts/set-wallpaper.sh` принимает картинку, извлекает доминирующий оттенок через `scripts/apply-wallpaper-theme.py` (с приглушённой монохромной тонировкой и проверкой WCAG-контраста) и синхронно обновляет `quickshell/palette.json` (живой hot-reload через `FileView`), `hypr/colors.conf` (`hyprctl reload`), `foot/foot.ini` и `fuzzel/fuzzel.ini`:

```bash
~/.config/hypr-scripts/set-wallpaper.sh ~/Pictures/Wallpapers/my-wall.png
~/.config/hypr-scripts/set-wallpaper.sh --pick    # выбрать через fuzzel (SUPER + W)
~/.config/hypr-scripts/set-wallpaper.sh --reset   # вернуть чистый монохром #101010
```

## Быстрая настройка мониторов и раскладки

- **Мониторы:** по умолчанию в `hypr/hyprland.conf` стоит автоопределение `monitor = , preferred, auto, 1`, а `quickshell/Bar.qml` автоматически создаёт панель на каждом экране через `Variants { model: Quickshell.screens }`. Для фиксированной геометрии замените строку `monitor` на вывод из `hyprctl monitors` (например, `monitor = DP-1, 2560x1440@144, 0x0, 1`).
- **Раскладка:** секция `input` в `hypr/hyprland.conf` (`kb_layout = us,ru`, `kb_options = grp:alt_shift_toggle`). Для переключения по `CapsLock` замените на `grp:caps_toggle`.

## Тема GRUB2 (`grub/monolith/`)

Если на EndeavourOS используется **GRUB2** (а не `systemd-boot`), доступна строгая тема загрузчика в той же `0px` палитре (`#101010` фон, `#181818` окно меню с `1px` рамкой `#D4D4D4`, инверсная строка выбора `#E5E5E5` с текстом `#101010`, без иконок и скруглений):

```bash
./grub/install-grub-theme.sh --self-test
./grub/install-grub-theme.sh --dry-run
sudo ./grub/install-grub-theme.sh                 # чистый монохром #101010
sudo ./grub/install-grub-theme.sh --sync-palette  # перенести текущую палитру из quickshell/palette.json
sudo ./grub/install-grub-theme.sh --uninstall     # удалить тему и вернуть прежний GRUB
```

Установщик автоматически создаёт бэкап `/etc/default/grub.monolith-backup-<timestamp>`, собирает `.pf2`-шрифты из `JetBrainsMono-Regular.ttf` (через `grub-mkfont`) и безопасно прерывается на системах с `systemd-boot`.

## Откат из резервной копии

Если `install.sh` заменил прежние конфиги, он вывел путь `~/.config/.monolith-backup-<timestamp>`. Для полного отката:

```bash
BACKUP=~/.config/.monolith-backup-<timestamp>
for item in hypr hypr-scripts quickshell foot fuzzel; do
  rm -rf ~/.config/"$item"
  [ -e "$BACKUP/$item" ] && mv "$BACKUP/$item" ~/.config/"$item"
done
hyprctl reload
```
