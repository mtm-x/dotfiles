-- Theme 4: Nordic Frost (霜) — Crisp Arctic Slate & Glacial Blue
-- Balanced 8px rounding, cool steel-to-ice borders, clean frosted glass blur.

return {
    name = "Nordic (霜)",

    palette = {
        accent          = "rgba(7aa2c4ee)", -- Glacial Slate Blue
        accent_deep     = "rgba(44627ecc)", -- Deep Fjord Slate
        active_border   = {
            colors = { "rgba(a8c7e0dd)", "rgba(5b7c99aa)", "rgba(7aa2c4dd)" },
            angle  = 35,
        },
        inactive_border = "rgba(e5ecf418)", -- Subtle Frost Hairline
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
        rounding         = 6,
    },

    decoration = {
        rounding         = 8,
        rounding_power   = 2.4,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        dim_inactive     = true,
        dim_strength     = 0.08,
        shadow = {
            enabled      = true,
            range        = 22,
            render_power = 3,
            color        = "0xa6070a10",
        },
        blur = {
            enabled           = true,
            size              = 6,
            passes            = 3,
            new_optimizations = true,
            ignore_opacity    = true,
            xray              = false,
            brightness        = 0.88,
            vibrancy          = 0.12,
            noise             = 0.012,
            contrast          = 0.96,
        },
    },
}
