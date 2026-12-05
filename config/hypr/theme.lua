-- Theme 1: Sumi-Ink (墨) & Crimson (紅) — Classic Editorial Setup
-- Exact snapshot of the original Hyprland visual configuration.

return {
    name = "Sumi-Ink (墨)",

    palette = {
        accent          = "rgba(dc2626ee)", -- Crimson / Vermilion Ink
        accent_deep     = "rgba(991b1bcc)", -- Deep Blood Ink
        active_border   = "rgba(ece7df6e)", -- Frosted Pearl Glass
        inactive_border = "rgba(ffffff18)", -- Subtle Glass Hairline
    },

    general = {
        gaps_in     = 5,
        gaps_out    = 10,
        border_size = 2,
    },

    groupbar = {
        height           = 1,
        indicator_height = 3,
        indicator_gap    = 0,
        gaps_in          = 3,
        gaps_out         = 2,
        rounding         = 2,
    },

    decoration = {
        rounding         = 2,
        rounding_power   = 2,
        active_opacity   = 1.0,
        inactive_opacity = 1.0,
        dim_inactive     = false,
        dim_strength     = 0.0,
        shadow = {
            enabled      = true,
            range        = 16,
            render_power = 3,
            color        = "0x99000000",
        },
        blur = {
            enabled           = true,
            size              = 4,
            passes            = 7,
            new_optimizations = true,
            ignore_opacity    = true,
            xray              = false,
            brightness        = 0.90,
            vibrancy          = 0.14,
        },
    },

    waybar_blur = false,
}
