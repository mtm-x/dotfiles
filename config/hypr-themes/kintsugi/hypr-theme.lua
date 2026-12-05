-- Theme 3: Kintsugi (金継ぎ) — Urushi Lacquer & Hand-Applied Champagne Gold
-- Angled antique gold-to-bronze seam window borders, warm smoked glass blur,
-- and bespoke Quickshell morphing Dynamic Island bar (zero Waybar process).

return {
    name = "Kintsugi (金)",

    palette = {
        accent          = "rgba(d4b16aee)", -- Antique Champagne Gold
        accent_deep     = "rgba(8a6a32dd)", -- Deep Urushi Bronze
        active_border   = {
            colors = { "rgba(f0d79aee)", "rgba(b38e4899)", "rgba(d4b16add)" },
            angle  = 45,
        },
        inactive_border = "rgba(d4b16a1c)", -- Subtle Gold Hairline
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
        rounding         = 6,
    },

    decoration = {
        rounding         = 12,
        rounding_power   = 2.6,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        dim_inactive     = true,
        dim_strength     = 0.09,
        shadow = {
            enabled      = true,
            range        = 26,
            render_power = 3,
            color        = "0xb8050403",
        },
        blur = {
            enabled           = true,
            size              = 5,
            passes            = 3,
            new_optimizations = true,
            ignore_opacity    = true,
            xray              = false,
            brightness        = 0.86,
            vibrancy          = 0.18,
            noise             = 0.015,
            contrast          = 0.96,
        },
    },

    waybar_blur = false,
}
