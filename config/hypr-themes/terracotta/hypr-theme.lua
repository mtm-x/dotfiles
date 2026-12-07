-- Theme 6: Terracotta (陶) — Desert Clay, Warm Espresso & Burnt Ochre
-- Tactile 10px rounding, warm kiln terracotta-to-ochre gradient borders, rich dark glass blur.

return {
    name = "Terracotta (陶)",

    palette = {
        accent          = "rgba(d97757ee)", -- Kiln Terracotta
        accent_deep     = "rgba(8a4630cc)", -- Deep Fired Umber
        active_border   = {
            colors = { "rgba(e8b88add)", "rgba(b3593eaa)", "rgba(d97757ee)" },
            angle  = 40,
        },
        inactive_border = "rgba(f2e9df18)", -- Warm Bone Hairline
    },

    general = {
        gaps_in     = 6,
        gaps_out    = 12,
        border_size = 2,
    },

    groupbar = {
        height           = 2,
        indicator_height = 4,
        indicator_gap    = 2,
        gaps_in          = 4,
        gaps_out         = 3,
        rounding         = 7,
    },

    decoration = {
        rounding         = 10,
        rounding_power   = 2.6,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        dim_inactive     = true,
        dim_strength     = 0.08,
        shadow = {
            enabled      = true,
            range        = 24,
            render_power = 3,
            color        = "0xad0c0806",
        },
        blur = {
            enabled           = true,
            size              = 6,
            passes            = 3,
            new_optimizations = true,
            ignore_opacity    = true,
            xray              = false,
            brightness        = 0.86,
            vibrancy          = 0.14,
            noise             = 0.015,
            contrast          = 0.98,
        },
    },
}
