-- Theme 7: Yozakura (桜) — Midnight Obsidian Plum & Pale Cherry Blossom
-- Soft 14px rounding, rose-quartz to smoked-plum gradient borders, delicate night glass blur.

return {
    name = "Yozakura (桜)",

    palette = {
        accent          = "rgba(dfa3b7ee)", -- Pale Blossom Rose
        accent_deep     = "rgba(6e4556cc)", -- Deep Dusk Plum
        active_border   = {
            colors = { "rgba(f5eef2dd)", "rgba(8a586eaa)", "rgba(dfa3b7ee)" },
            angle  = 50,
        },
        inactive_border = "rgba(f5eef216)", -- Moonlight Hairline
    },

    general = {
        gaps_in     = 7,
        gaps_out    = 14,
        border_size = 2,
    },

    groupbar = {
        height           = 2,
        indicator_height = 4,
        indicator_gap    = 2,
        gaps_in          = 4,
        gaps_out         = 3,
        rounding         = 8,
    },

    decoration = {
        rounding         = 14,
        rounding_power   = 2.8,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        dim_inactive     = true,
        dim_strength     = 0.08,
        shadow = {
            enabled      = true,
            range        = 26,
            render_power = 3,
            color        = "0xad08060a",
        },
        blur = {
            enabled           = true,
            size              = 7,
            passes            = 3,
            new_optimizations = true,
            ignore_opacity    = true,
            xray              = false,
            brightness        = 0.87,
            vibrancy          = 0.14,
            noise             = 0.012,
            contrast          = 0.96,
        },
    },
}
