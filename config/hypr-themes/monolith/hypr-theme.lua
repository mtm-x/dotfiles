-- Theme 2: Monolith (零) — Top Dynamic Notch + Bottom Floating Dock
-- Clean inverted bone-white active framing, 12px rounding, subtle dim,
-- and lightweight 3-pass glass blur.

return {
    name = "Monolith (零)",

    palette = {
        accent          = "rgba(f4f1eaee)", -- Warm Bone White
        accent_deep     = "rgba(dc2626dd)", -- Signal Crimson (locked/urgent)
        active_border   = {
            colors = { "rgba(f4f1eacc)", "rgba(ffffff28)", "rgba(f4f1ea88)" },
            angle  = 45,
        },
        inactive_border = "rgba(ffffff14)", -- Whisper Hairline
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
        dim_strength     = 0.08,
        shadow = {
            enabled      = true,
            range        = 24,
            render_power = 3,
            color        = "0xb0000000",
        },
        blur = {
            enabled           = true,
            size              = 5,
            passes            = 3,
            new_optimizations = true,
            ignore_opacity    = true,
            xray              = false,
            brightness        = 0.88,
            vibrancy          = 0.16,
            noise             = 0.014,
            contrast          = 0.96,
        },
    },

    waybar_blur = true,
    waybar_anim = "slide top",
    swaync_cc_anim = "slide right",
    swaync_toast_anim = "slide right",
}
