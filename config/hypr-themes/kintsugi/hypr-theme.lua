-- Theme 3: Kintsugi (金継ぎ) — Seiji Iron-Glazed Stoneware & Patina Teal
-- Crisp 4px architectural corners, restrained patina-teal & pale-brass hairline border.

return {
    name = "Kintsugi (金)",

    palette = {
        accent          = "rgba(6ca8a2ee)", -- Oxidized Patina Teal
        accent_deep     = "rgba(38615dcc)", -- Deep Seiji Slate
        active_border   = {
            colors = { "rgba(6ca8a2dd)", "rgba(cbb482aa)", "rgba(548a84dd)" },
            angle  = 30,
        },
        inactive_border = "rgba(ebe8e016)", -- Chalk Stoneware Hairline
    },

    general = {
        gaps_in     = 5,
        gaps_out    = 10,
        border_size = 2,
    },

    groupbar = {
        height           = 2,
        indicator_height = 3,
        indicator_gap    = 2,
        gaps_in          = 4,
        gaps_out         = 2,
        rounding         = 2,
    },

    decoration = {
        rounding         = 4,
        rounding_power   = 2.0,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        dim_inactive     = true,
        dim_strength     = 0.08,
        shadow = {
            enabled      = true,
            range        = 20,
            render_power = 3,
            color        = "0xa606090a",
        },
        blur = {
            enabled           = true,
            size              = 5,
            passes            = 3,
            new_optimizations = true,
            ignore_opacity    = true,
            xray              = false,
            brightness        = 0.88,
            vibrancy          = 0.10,
            noise             = 0.012,
            contrast          = 0.96,
        },
    },
}
