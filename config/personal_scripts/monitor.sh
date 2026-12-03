#!/bin/bash

# Define the target configuration file
CONFIG_FILE="$HOME/.config/hypr/monitors.lua"

case "$1" in
--desk | -d)
  echo "Applying Desk (Standard) Monitor Configuration..."
  cat <<'EOF' >"$CONFIG_FILE"
-- Left Monitor (DisplayPort)
hl.monitor({
    output   = "desc:LG Electronics LG IPS FULLHD 201PMZR063837",
    mode     = "preferred",
    position = "0x0",
    scale    = 1,
})

-- Middle Monitor (Standard Desk HDMI)
hl.monitor({
    output   = "desc:LG Electronics LG IPS FULLHD 0x01010101",
    mode     = "preferred",
    position = "1920x0",
    scale    = 1,
})

-- Right Monitor / Laptop (eDP)
hl.monitor({
    output   = "desc:Lenovo Group Limited 0x403D",
    mode     = "preferred",
    position = "3840x0",
    scale    = 1,
})

-- Fallback
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})
EOF
  ;;

--tv | -t)
  echo "Applying TV (4K Scaled) Monitor Configuration..."
  cat <<'EOF' >"$CONFIG_FILE"
-- Left Monitor (DisplayPort)
hl.monitor({
    output   = "desc:LG Electronics LG IPS FULLHD 201PMZR063837",
    mode     = "1920x1080@60.00",
    position = "0x0",
    scale    = 1,
})

-- Middle Monitor (4K TV via HDMI, scaled by 2 -> 1920px logical width)
hl.monitor({
    output   = "desc:SKYDATA S.P.A. TV MONITOR 0x00000001",
    mode     = "3840x2160@60.00",
    position = "1920x0",
    scale    = 2,
})

-- Right Monitor / Laptop (eDP)
hl.monitor({
    output   = "desc:Lenovo Group Limited 0x403D",
    mode     = "1920x1200@60.026",
    position = "3840x0",
    scale    = 1,
})

-- Fallback
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})
EOF
  ;;

*)
  echo "Error: Invalid or missing flag."
  echo "Usage: $0 [--desk | --tv]"
  echo "  --desk, -d   Apply your standard desk layout"
  echo "  --tv,   -t   Apply the 4K TV layout"
  exit 1
  ;;
esac

# Force Hyprland to reload the config to apply changes immediately
hyprctl reload

echo "Monitor setup updated successfully!"
