#!/usr/bin/env bash
# apply-dual-wallpaper.sh
#
# Splits a single panoramic image across your external monitors (auto-detected
# via hyprctl, excluding laptop eDP-* screens) and applies it via swww.
#
# Usage:
#   ./dual_wall.sh --source /path/to/image.png   # generate crops + apply
#   ./dual_wall.sh --apply-only                  # just reapply saved crops
#
set -euo pipefail

# ── Configuration ────────────────────────────────────────────────
# External monitors are auto-detected from Hyprland (excluding eDP-*), sorted
# left-to-right. Fallback below is only used if hyprctl/jq is unavailable.
# Format per line: "NAME WIDTH HEIGHT X_OFFSET Y_OFFSET"
declare -a FALLBACK_MONITORS=(
  "DP-2 1920 1080 0 0"
  "HDMI-A-1 1920 1080 1920 0"
)

WALLPAPER_DIR="$HOME/.config/hypr/wallpapers"
COMBINED="$WALLPAPER_DIR/combined.png"

mkdir -p "$WALLPAPER_DIR"

# ── Detect external monitors ─────────────────────────────────────
declare -a MONITORS=()
TOTAL_WIDTH=0
TOTAL_HEIGHT=0

detect_monitors() {
  if command -v hyprctl &>/dev/null && command -v jq &>/dev/null; then
    local json
    if json=$(hyprctl monitors -j 2>/dev/null); then
      mapfile -t MONITORS < <(
        jq -r '
          [ .[]
            | select(.disabled == false and (.name | startswith("eDP-") | not))
            | {
                name,
                x,
                y,
                w: (if (.transform % 2) == 1 then .height else .width end),
                h: (if (.transform % 2) == 1 then .width else .height end)
              }
          ]
          | if length == 0 then empty else
              (map(.x) | min) as $min_x
              | (map(.y) | min) as $min_y
              | sort_by(.x, .y)
              | .[]
              | "\(.name) \(.w) \(.h) \(.x - $min_x) \(.y - $min_y)"
            end
        ' <<< "$json"
      )
    fi
  fi

  if [[ ${#MONITORS[@]} -eq 0 ]]; then
    if command -v hyprctl &>/dev/null && hyprctl monitors -j &>/dev/null; then
      echo "No active external monitors detected (only laptop screen connected)."
      exit 0
    fi
    MONITORS=("${FALLBACK_MONITORS[@]}")
  fi

  for entry in "${MONITORS[@]}"; do
    read -r _ width height xoff yoff <<< "$entry"
    local right=$((xoff + width))
    local bottom=$((yoff + height))
    if (( right > TOTAL_WIDTH )); then TOTAL_WIDTH=$right; fi
    if (( bottom > TOTAL_HEIGHT )); then TOTAL_HEIGHT=$bottom; fi
  done
}

# ── Argument parsing ─────────────────────────────────────────────
SOURCE=""
APPLY_ONLY=false

usage() {
  echo "Usage: $0 [--source /path/to/image.png] [--apply-only]"
  echo
  echo "  --source FILE   Generate new crops from FILE, save them, then apply"
  echo "  --apply-only    Skip generation, just reapply previously saved crops"
  echo "                  (useful for autostart on login)"
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --source)
      if [[ $# -lt 2 ]]; then
        echo "Error: --source requires a file path"
        usage
      fi
      SOURCE="$2"
      shift 2
      ;;
    --apply-only) APPLY_ONLY=true; shift ;;
    -h|--help) usage ;;
    *) echo "Unknown option: $1"; usage ;;
  esac
done

detect_monitors

# ── Generate crops (skipped with --apply-only) ──────────────────
if ! $APPLY_ONLY; then
  if [[ -z "$SOURCE" ]]; then
    echo "Error: --source is required unless using --apply-only"
    usage
  fi
  if [[ ! -f "$SOURCE" ]]; then
    echo "Error: source image not found: $SOURCE"
    exit 1
  fi
  if ! command -v magick &>/dev/null; then
    echo "Error: 'magick' command not found. Install with: sudo pacman -S imagemagick"
    exit 1
  fi

  echo "==> Building combined canvas (${TOTAL_WIDTH}x${TOTAL_HEIGHT}) from $SOURCE"
  magick "$SOURCE" -resize "${TOTAL_WIDTH}x${TOTAL_HEIGHT}^" \
    -gravity center -extent "${TOTAL_WIDTH}x${TOTAL_HEIGHT}" "$COMBINED"

  for i in "${!MONITORS[@]}"; do
    read -r name width height xoff yoff <<< "${MONITORS[$i]}"
    out="$WALLPAPER_DIR/slice-${i}.png"
    echo "==> Cropping slice ${i} for $name (${width}x${height}+${xoff}+${yoff})"
    magick "$COMBINED" -crop "${width}x${height}+${xoff}+${yoff}" +repage "$out"
  done

  rm -f "$COMBINED"
  echo "==> Crops saved to $WALLPAPER_DIR"
fi

# ── Apply via swww ───────────────────────────────────────────────
if ! command -v swww &>/dev/null; then
  echo "Error: swww not found in PATH"
  exit 1
fi

if ! swww query &>/dev/null; then
  echo "==> No swww/awww daemon responding, starting one..."
  swww-daemon &
  disown
  sleep 0.5
fi

for i in "${!MONITORS[@]}"; do
  read -r name width height xoff yoff <<< "${MONITORS[$i]}"
  img="$WALLPAPER_DIR/slice-${i}.png"
  if [[ -f "$img" ]]; then
    echo "==> Applying wallpaper to $name"
    swww img "$img" -o "$name"
  else
    echo "Warning: no saved wallpaper found for $name at $img (run with --source first)"
  fi
done

echo "==> Done."
