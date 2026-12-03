-- Monitor configuration (managed/overwritten by ~/.config/personal_scripts/monitor.sh)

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

-- Fallback for any other connected monitor
hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})
