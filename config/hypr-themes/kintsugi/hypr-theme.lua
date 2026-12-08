-- Theme 3: Velvet (紫) — Neutral Obsidian Charcoal & Muted Lavender Mist
-- Calm low-saturation lavender hairline borders, soft 14px rounded corners.

return {
    name = "Velvet (紫)",

    palette = {
        accent          = "rgba(9a8ec2dd)", -- Muted Lavender Mist
        accent_deep     = "rgba(5a5378cc)", -- Slate Twilight
        active_border   = {
            colors = { "rgba(9a8ec2cc)", "rgba(5a5378aa)", "rgba(c0b8d899)" },
            angle  = 45,
        },
        inactive_border = "rgba(ebe9f216)", -- Neutral Hairline
    },

    general = {
        gaps_in     = 6,
        gaps_out    = 12,
        border_size = 2,
    },

    groupbar = {
        height           = 3,
        indicator_height = 3,
        indicator_gap    = 3,
        gaps_in          = 5,
        gaps_out         = 3,
        rounding         = 6,
    },

    decoration = {
        rounding         = 14,
        rounding_power   = 2.4,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        dim_inactive     = true,
        dim_strength     = 0.08,
        shadow = {
            enabled      = true,
            range        = 22,
            render_power = 3,
            color        = "0xa606060a",
        },
        blur = {
            enabled           = true,
            size              = 6,
            passes            = 3,
            new_optimizations = true,
            ignore_opacity    = true,
            xray              = true,
            brightness        = 0.88,
            vibrancy          = 0.12,
            noise             = 0.012,
            contrast          = 0.96,
        },
    },
}
