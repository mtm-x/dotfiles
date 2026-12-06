-- Theme 5: Matcha (茶) — Deep Ink-Moss, Soft Sage & Unbleached Paper
-- Organic 10px rounding, muted sage borders, airy gaps, bottom floating dock.

return {
    name = "Matcha (茶)",

    palette = {
        accent          = "rgba(8fb596ee)", -- Soft Matcha Sage
        accent_deep     = "rgba(4c6954cc)", -- Deep Moss
        active_border   = {
            colors = { "rgba(a9ccaedd)", "rgba(57755eaa)", "rgba(8fb596dd)" },
            angle  = 40,
        },
        inactive_border = "rgba(e6e2d318)", -- Warm Paper Hairline
    },

    general = {
        gaps_in     = 8,
        gaps_out    = 14,
        border_size = 2,
    },

    groupbar = {
        height           = 2,
        indicator_height = 4,
        indicator_gap    = 2,
        gaps_in          = 4,
        gaps_out         = 3,
        rounding         = 6,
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
            color        = "0xad060907",
        },
        blur = {
            enabled           = true,
            size              = 5,
            passes            = 3,
            new_optimizations = true,
            ignore_opacity    = true,
            xray              = false,
            brightness        = 0.87,
            vibrancy          = 0.14,
            noise             = 0.014,
            contrast          = 0.96,
        },
    },
}
