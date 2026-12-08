#!/usr/bin/env bash
# =====================================================================
# Standalone Hyprland 0.57+ (Lua) Dotfiles Installer
# Stack: Hyprland (Lua) + Quickshell + Rofi + Kitty + Zsh + Vim
# =====================================================================
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
BACKUP_DIR="$HOME/.dotfiles-backup-$(date +%Y%m%d-%H%M%S)"

INSTALL_PKGS=false
COPY_WALLS=true
DRY_RUN=false
BACKUP_CREATED=false

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
CYAN='\033[0;36m'
NC='\033[0m'

log_info()    { echo -e "${BLUE}[*]${NC} $*"; }
log_ok()      { echo -e "${GREEN}[✓]${NC} $*"; }
log_warn()    { echo -e "${YELLOW}[!]${NC} $*"; }
log_err()     { echo -e "${RED}[✗]${NC} $*" >&2; }

usage() {
    cat <<EOF
Usage: ./install.sh [options]

Options:
  --packages        Install Arch/AUR dependencies via pacman & yay before deploying
  --no-wallpapers   Skip copying wallpapers to ~/Pictures/wallpapers
  --dry-run         Show what would be done without modifying anything
  -h, --help        Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --packages)      INSTALL_PKGS=true; shift ;;
        --no-wallpapers) COPY_WALLS=false; shift ;;
        --dry-run)       DRY_RUN=true; shift ;;
        -h|--help)       usage; exit 0 ;;
        *)               log_err "Unknown option: $1"; usage; exit 1 ;;
    esac
done

run_cmd() {
    if $DRY_RUN; then
        echo -e "  ${CYAN}[dry-run]${NC} $*"
    else
        "$@"
    fi
}

backup_path() {
    local target="$1"
    if [[ -e "$target" || -L "$target" ]]; then
        if ! $BACKUP_CREATED; then
            run_cmd mkdir -p "$BACKUP_DIR"
            BACKUP_CREATED=true
        fi
        local rel="${target#$HOME/}"
        run_cmd mkdir -p "$BACKUP_DIR/$(dirname "$rel")"
        run_cmd cp -a "$target" "$BACKUP_DIR/$rel"
    fi
}

deploy_dir() {
    local src="$1"
    local dst="$2"
    local label="$3"

    if [[ ! -d "$src" ]]; then
        log_warn "Skipping missing source: $src"
        return
    fi

    backup_path "$dst"
    run_cmd mkdir -p "$dst"
    run_cmd cp -a "$src/." "$dst/"
    log_ok "Deployed ${CYAN}$label${NC} -> $dst"
}

install_packages() {
    local pacman_pkgs=(
        hyprland hyprlock hypridle hyprsunset hyprpicker hyprpolkitagent
        xdg-desktop-portal-hyprland uwsm
        gvfs gvfs-mtp python-dbus python-gobject fd wl-clipboard
        rofi
        kitty zsh starship fastfetch vim yazi loupe btop jq
        grim slurp satty playerctl brightnessctl imagemagick libvips
        wireplumber pipewire-pulse network-manager-applet
        ttf-cascadia-code-nerd ttf-jetbrains-mono-nerd noto-fonts-cjk
    )
    local aur_pkgs=(
        swww clipse wlogout tty-clock bluetui sioyek quickshell
    )

    log_info "Installing official Arch packages..."
    run_cmd sudo pacman -Syu --needed "${pacman_pkgs[@]}"

    if command -v yay &>/dev/null; then
        log_info "Installing AUR packages via yay..."
        run_cmd yay -S --needed "${aur_pkgs[@]}"
    else
        log_warn "yay not found — install AUR packages manually: ${aur_pkgs[*]}"
    fi
}

echo -e "\n${BLUE}==================================================${NC}"
echo -e "${BLUE}   Standalone Hyprland (Lua) Dotfiles Installer   ${NC}"
echo -e "${BLUE}==================================================${NC}\n"

if $INSTALL_PKGS; then
    install_packages
fi

# 1. Deploy ~/.config directories
deploy_dir "$SCRIPT_DIR/config/hypr"             "$HOME/.config/hypr"             "Hyprland (Lua)"
deploy_dir "$SCRIPT_DIR/config/hypr-themes"      "$HOME/.config/hypr-themes"      "Hyprland Themes"
deploy_dir "$SCRIPT_DIR/config/rofi"             "$HOME/.config/rofi"             "Rofi"
deploy_dir "$SCRIPT_DIR/config/fastfetch"        "$HOME/.config/fastfetch"        "Fastfetch"
deploy_dir "$SCRIPT_DIR/config/kitty"            "$HOME/.config/kitty"            "Kitty"
deploy_dir "$SCRIPT_DIR/config/starship"         "$HOME/.config/starship"         "Starship"
deploy_dir "$SCRIPT_DIR/config/zsh"              "$HOME/.config/zsh"              "Zsh"
deploy_dir "$SCRIPT_DIR/config/uwsm"             "$HOME/.config/uwsm"             "UWSM env"
deploy_dir "$SCRIPT_DIR/config/clipse"           "$HOME/.config/clipse"           "Clipse"
deploy_dir "$SCRIPT_DIR/config/yazi"             "$HOME/.config/yazi"             "Yazi"
deploy_dir "$SCRIPT_DIR/config/sioyek"           "$HOME/.config/sioyek"           "Sioyek"
deploy_dir "$SCRIPT_DIR/config/wlogout"          "$HOME/.config/wlogout"          "Wlogout"
deploy_dir "$SCRIPT_DIR/config/quickshell"       "$HOME/.config/quickshell"       "Quickshell (OSD/Notify/Audio/Bar)"
deploy_dir "$SCRIPT_DIR/config/personal_scripts" "$HOME/.config/personal_scripts" "Personal scripts"
deploy_dir "$SCRIPT_DIR/config/gtk-3.0"          "$HOME/.config/gtk-3.0"          "GTK 3 CSS overrides"
deploy_dir "$SCRIPT_DIR/config/xdg-desktop-portal" "$HOME/.config/xdg-desktop-portal" "XDG Desktop Portal"
deploy_dir "$SCRIPT_DIR/config/systemd"          "$HOME/.config/systemd"          "Systemd user units"

# Wire Quickshell QML FileChooser portal (system portal symlinks + D-Bus activation)
run_cmd mkdir -p "$HOME/.config/xdg-desktop-portal/portals" "$HOME/.local/share/dbus-1/services"
for p in /usr/share/xdg-desktop-portal/portals/*.portal; do
    [[ -f "$p" ]] && run_cmd ln -sf "$p" "$HOME/.config/xdg-desktop-portal/portals/$(basename "$p")"
done
run_cmd ln -sf ../hyprland-portals.conf "$HOME/.config/xdg-desktop-portal/portals/hyprland-portals.conf"
if $DRY_RUN; then
    echo -e "  ${CYAN}[dry-run]${NC} write ~/.local/share/dbus-1/services/org.freedesktop.impl.portal.desktop.quickshell.service"
else
    cat > "$HOME/.local/share/dbus-1/services/org.freedesktop.impl.portal.desktop.quickshell.service" <<DBUS_EOF
[D-BUS Service]
Name=org.freedesktop.impl.portal.desktop.quickshell
Exec=/usr/bin/python3 $HOME/.config/personal_scripts/qs-filechooser-portal.py
SystemdService=xdg-desktop-portal-quickshell.service
DBUS_EOF
fi

# Ensure scripts are executable and sync setwall.sh to ~/.local/bin
run_cmd chmod +x "$HOME/.config/personal_scripts/"* "$HOME/.config/wlogout/logout-simple.sh"
run_cmd mkdir -p "$HOME/.local/bin"
run_cmd cp -f "$HOME/.config/personal_scripts/setwall.sh" "$HOME/.local/bin/setwall.sh"
run_cmd chmod +x "$HOME/.local/bin/setwall.sh"

# Set Loupe as default image viewer if installed
if command -v xdg-mime &>/dev/null && [[ -f /usr/share/applications/org.gnome.Loupe.desktop ]]; then
    run_cmd xdg-mime default org.gnome.Loupe.desktop \
        image/png image/jpeg image/webp image/gif image/bmp image/tiff \
        image/svg+xml image/avif image/heic image/jxl image/apng image/vnd.microsoft.icon
    log_ok "Set ${CYAN}Loupe${NC} as default image viewer"
fi

# Link active theme symlinks (preserves existing selection, defaults to sumi-ink)
ACTIVE_THEME="sumi-ink"
if [[ -f "$HOME/.config/hypr-themes/current" ]]; then
    ACTIVE_THEME="$(tr -d '[:space:]' < "$HOME/.config/hypr-themes/current")"
fi
if [[ -x "$HOME/.config/personal_scripts/theme-switch.sh" ]]; then
    run_cmd "$HOME/.config/personal_scripts/theme-switch.sh" "$ACTIVE_THEME" --no-reload
    log_ok "Linked active theme: ${CYAN}$ACTIVE_THEME${NC}"
fi

# Ensure ~/.zshenv points ZDOTDIR to ~/.config/zsh if not present
if [[ ! -f "$HOME/.zshenv" ]]; then
    if $DRY_RUN; then
        echo -e "  ${CYAN}[dry-run]${NC} write ~/.zshenv (ZDOTDIR=~/.config/zsh)"
    else
        printf 'export ZDOTDIR="$HOME/.config/zsh"\n' > "$HOME/.zshenv"
    fi
    log_ok "Created ~/.zshenv -> ZDOTDIR=\$HOME/.config/zsh"
fi

# 2. Vim config
if [[ -f "$SCRIPT_DIR/vim/.vimrc" ]]; then
    backup_path "$HOME/.vimrc"
    run_cmd cp -a "$SCRIPT_DIR/vim/.vimrc" "$HOME/.vimrc"
    if [[ -d "$SCRIPT_DIR/vim/vim" ]]; then
        run_cmd mkdir -p "$HOME/.vim"
        run_cmd cp -a "$SCRIPT_DIR/vim/vim/." "$HOME/.vim/"
    fi
    log_ok "Deployed ${CYAN}Vim${NC} (~/.vimrc & ~/.vim)"
fi

# 3. Wallpapers & default wallpaper/Rofi banner links
if $COPY_WALLS && [[ -d "$SCRIPT_DIR/wallpapers" ]]; then
    run_cmd mkdir -p "$HOME/Pictures/wallpapers"
    run_cmd cp -an "$SCRIPT_DIR/wallpapers/." "$HOME/Pictures/wallpapers/"
    log_ok "Copied wallpapers -> ~/Pictures/wallpapers"
fi

DEFAULT_WALL="$HOME/Pictures/wallpapers/1401182.jpg"
if [[ ! -e "$HOME/.config/hypr/current_wallpaper" && -f "$DEFAULT_WALL" ]]; then
    run_cmd ln -sf "$DEFAULT_WALL" "$HOME/.config/hypr/current_wallpaper"
fi
if [[ -e "$HOME/.config/hypr/current_wallpaper" ]]; then
    run_cmd ln -sf "$HOME/.config/hypr/current_wallpaper" "$HOME/.config/rofi/banner.png"
    log_ok "Linked current_wallpaper & Rofi banner"
fi

# 4. Reload live Hyprland session if active
if ! $DRY_RUN && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] && command -v hyprctl &>/dev/null; then
    echo ""
    log_info "Reloading active Hyprland session..."
    hyprctl reload >/dev/null 2>&1 && log_ok "Hyprland reloaded" || log_warn "Hyprland reload returned non-zero"

    qs kill -c switcher >/dev/null 2>&1 || pkill -x quickshell 2>/dev/null || true
    sleep 0.3
    hyprctl eval 'hl.exec_cmd("qs -c switcher -d")' >/dev/null 2>&1 && log_ok "Quickshell restarted" || true
fi

echo ""
if $BACKUP_CREATED; then
    log_info "Previous configs backed up to: ${CYAN}$BACKUP_DIR${NC}"
fi
log_ok "Installation complete!"
