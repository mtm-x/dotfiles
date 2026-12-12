-- Custom Standalone Hyprland 0.57+ Lua Configuration
-- Theme: Sumi-Ink (墨) & Crimson (紅) — fast, lightweight, Japanese editorial aesthetic
-- Swap the accent color below in one place whenever you want a new vibe.

local home = os.getenv("HOME") or ""

-- Active Theme Loader (~/.config/hypr/theme.lua managed by theme-switch.sh)
package.loaded["theme"] = nil
local ok_theme, theme = pcall(require, "theme")
if not ok_theme or type(theme) ~= "table" then
    theme = {
        palette = {
            accent          = "rgba(dc2626ee)",
            accent_deep     = "rgba(991b1bcc)",
            active_border   = "rgba(ece7df6e)",
            inactive_border = "rgba(ffffff18)",
        },
        general = { gaps_in = 5, gaps_out = 10, border_size = 2 },
        groupbar = { height = 1, indicator_height = 3, indicator_gap = 0, gaps_in = 3, gaps_out = 2, rounding = 2 },
        decoration = {
            rounding = 2, rounding_power = 2, active_opacity = 1.0, inactive_opacity = 1.0,
            dim_inactive = false, dim_strength = 0.0,
            shadow = { enabled = true, range = 16, render_power = 3, color = "0x99000000" },
            blur = {
                enabled = true, size = 4, passes = 7, new_optimizations = true,
                ignore_opacity = true, xray = false, brightness = 0.90, vibrancy = 0.14,
            },
        },
    }
end

local ACCENT          = theme.palette.accent
local ACCENT_DEEP     = theme.palette.accent_deep
local ACTIVE_BORDER   = theme.palette.active_border
local INACTIVE_BORDER = theme.palette.inactive_border

------------------
---- MONITORS ----
------------------
require("monitors")

---------------------
---- MY PROGRAMS ----
---------------------
local terminal = "kitty --single-instance"
local explorer = "yazi"
local browser  = "zen-browser"

-------------------
---- AUTOSTART ----
-------------------
hl.on("hyprland.start", function()
    hl.exec_cmd("qs -c switcher -d")
    hl.exec_cmd("/usr/lib/hyprpolkitagent/hyprpolkitagent")
    hl.exec_cmd(home .. "/.config/personal_scripts/bt-notify.sh")
    hl.exec_cmd("clipse --listen")
    hl.exec_cmd("hypridle")
    hl.exec_cmd(home .. "/.config/personal_scripts/setwall.sh --restore")
    hl.exec_cmd("kitty --single-instance --class cliamp-scratchpad -e cliamp --sample-rate 48000")
end)

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

-----------------------
---- LOOK AND FEEL ----
-----------------------
hl.config({
    general = {
        gaps_in          = theme.general.gaps_in,
        gaps_out         = theme.general.gaps_out,
        border_size      = theme.general.border_size,
        resize_on_border = true,
        allow_tearing    = false,
        layout           = "dwindle",
        col = {
            active_border   = ACTIVE_BORDER,
            inactive_border = INACTIVE_BORDER,
        },
    },

    group = {
        col = {
            border_active          = ACTIVE_BORDER,
            border_inactive        = INACTIVE_BORDER,
            border_locked_active   = { colors = { ACCENT_DEEP, ACCENT }, angle = 45 },
            border_locked_inactive = INACTIVE_BORDER,
        },
        groupbar = {
            enabled          = true,
            render_titles    = false,
            gradients        = false,
            keep_upper_gap   = false,
            height           = theme.groupbar.height,
            indicator_height = theme.groupbar.indicator_height,
            indicator_gap    = theme.groupbar.indicator_gap,
            gaps_in          = theme.groupbar.gaps_in,
            gaps_out         = theme.groupbar.gaps_out,
            rounding         = theme.groupbar.rounding,
            col = {
                active          = ACCENT,
                inactive        = INACTIVE_BORDER,
                locked_active   = ACCENT_DEEP,
                locked_inactive = INACTIVE_BORDER,
            },
        },
    },

    decoration = {
        rounding         = theme.decoration.rounding,
        rounding_power   = theme.decoration.rounding_power,
        active_opacity   = theme.decoration.active_opacity,
        inactive_opacity = theme.decoration.inactive_opacity,
        dim_inactive     = theme.decoration.dim_inactive,
        dim_strength     = theme.decoration.dim_strength,
        shadow           = theme.decoration.shadow,
        blur             = theme.decoration.blur,
    },

    animations = {
        enabled = true,
    },

    dwindle = {
        preserve_split = true,
    },

    master = {
        new_status = "master",
    },

    misc = {
        force_default_wallpaper  = 0,
        disable_hyprland_logo    = true,
        disable_splash_rendering = true,
        key_press_enables_dpms   = true,
        mouse_move_enables_dpms  = true,
    },

    input = {
        kb_layout    = "us",
        follow_mouse = 1,
        sensitivity  = 0,
        touchpad = {
            natural_scroll = true,
            scroll_factor  = 0.5,
        },
    },
})

--------------------
---- ANIMATIONS ----
--------------------
-- Fast, kinetic curves — instant response, smooth decelerated landing
hl.curve("expoOut",   { type = "bezier", points = { { 0.16, 1.0 }, { 0.30, 1.0 }  } })
hl.curve("windSlide", { type = "bezier", points = { { 0.22, 1.0 }, { 0.36, 1.0 }  } })
hl.curve("overshot",  { type = "bezier", points = { { 0.05, 0.9 }, { 0.10, 1.05 } } })
hl.curve("sharpOut",  { type = "bezier", points = { { 0.12, 0.9 }, { 0.25, 1.0 }  } })
hl.curve("linear",    { type = "bezier", points = { { 0.0,  0.0 }, { 1.0,  1.0 }  } })

hl.animation({ leaf = "global",           enabled = true, speed = 4.0, bezier = "expoOut" })
hl.animation({ leaf = "border",           enabled = true, speed = 4.5, bezier = "expoOut" })
hl.animation({ leaf = "windows",          enabled = true, speed = 3.2, bezier = "overshot",  style = "popin 82%" })
hl.animation({ leaf = "windowsIn",        enabled = true, speed = 3.2, bezier = "overshot",  style = "popin 82%" })
hl.animation({ leaf = "windowsOut",       enabled = true, speed = 2.4, bezier = "sharpOut",  style = "popin 86%" })
hl.animation({ leaf = "windowsMove",      enabled = true, speed = 3.0, bezier = "expoOut" })
hl.animation({ leaf = "fade",             enabled = true, speed = 2.6, bezier = "expoOut" })
hl.animation({ leaf = "fadeIn",           enabled = true, speed = 2.4, bezier = "expoOut" })
hl.animation({ leaf = "fadeOut",          enabled = true, speed = 2.0, bezier = "sharpOut" })
hl.animation({ leaf = "layers",           enabled = true, speed = 3.0, bezier = "expoOut",   style = "slide" })
hl.animation({ leaf = "layersIn",         enabled = true, speed = 3.0, bezier = "expoOut",   style = "slide" })
hl.animation({ leaf = "layersOut",        enabled = true, speed = 2.2, bezier = "sharpOut",  style = "slide" })
hl.animation({ leaf = "fadeLayersIn",     enabled = true, speed = 2.2, bezier = "expoOut" })
hl.animation({ leaf = "fadeLayersOut",    enabled = true, speed = 1.8, bezier = "sharpOut" })
hl.animation({ leaf = "workspaces",       enabled = true, speed = 3.0, bezier = "windSlide", style = "slide" })
hl.animation({ leaf = "workspacesIn",     enabled = true, speed = 3.0, bezier = "windSlide", style = "slide" })
hl.animation({ leaf = "workspacesOut",    enabled = true, speed = 2.8, bezier = "windSlide", style = "slide" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 3.4, bezier = "expoOut",   style = "slidevert" })
hl.animation({ leaf = "zoomFactor",       enabled = true, speed = 5.0, bezier = "expoOut" })

-- Touchpad gestures
hl.gesture({
    fingers   = 3,
    direction = "horizontal",
    action    = "workspace",
})

---------------------
---- KEYBINDINGS ----
---------------------
local MOD = "SUPER"

-- Helper: move floating window by pixels, or tiled window by direction
local function move_window(dir, px)
    local delta = {
        left  = { -px, 0 },
        right = {  px, 0 },
        up    = { 0, -px },
        down  = { 0,  px },
    }
    return function()
        local win = hl.get_active_window()
        if not win then return end
        if win.floating then
            hl.dispatch(hl.dsp.window.move({ x = delta[dir][1], y = delta[dir][2], relative = true }))
        else
            hl.dispatch(hl.dsp.window.move({ direction = dir }))
        end
    end
end

-- Window management
hl.bind(MOD .. " + Q",         hl.dsp.window.close(),                      { description = "Close focused window" })
hl.bind("ALT + F4",            hl.dsp.window.close(),                      { description = "Close focused window" })
hl.bind(MOD .. " + ALT + F4",  hl.dsp.window.kill(),                       { description = "Kill focused window" })
hl.bind(MOD .. " + Delete",    hl.dsp.exit(),                              { description = "Exit Hyprland session" })
hl.bind(MOD .. " + W",         hl.dsp.window.float({ action = "toggle" }), { description = "Toggle floating" })
hl.bind(MOD .. " + G",         hl.dsp.group.toggle(),                      { description = "Toggle group" })
hl.bind(MOD .. " + X",         hl.dsp.window.fullscreen(),                 { description = "Toggle fullscreen" })
hl.bind(MOD .. " + SHIFT + F", hl.dsp.window.pin(),                        { description = "Toggle pin window" })
hl.bind(MOD .. " + J",         hl.dsp.layout("togglesplit"),               { description = "Toggle split" })

-- Group navigation
hl.bind(MOD .. " + comma",  hl.dsp.group.prev(), { description = "Previous window in group" })
hl.bind(MOD .. " + period", hl.dsp.group.next(), { description = "Next window in group" })

-- Focus
hl.bind(MOD .. " + Left",  hl.dsp.focus({ direction = "left" }),  { description = "Focus left" })
hl.bind(MOD .. " + Right", hl.dsp.focus({ direction = "right" }), { description = "Focus right" })
hl.bind(MOD .. " + Up",    hl.dsp.focus({ direction = "up" }),    { description = "Focus up" })
hl.bind(MOD .. " + Down",  hl.dsp.focus({ direction = "down" }),  { description = "Focus down" })
hl.bind("ALT + Tab",       hl.dsp.window.cycle_next(),            { description = "Cycle focus" })

-- Resize active window
hl.bind(MOD .. " + SHIFT + Right", hl.dsp.window.resize({ x =  30, y =   0, relative = true }), { repeating = true, description = "Resize right" })
hl.bind(MOD .. " + SHIFT + Left",  hl.dsp.window.resize({ x = -30, y =   0, relative = true }), { repeating = true, description = "Resize left" })
hl.bind(MOD .. " + SHIFT + Up",    hl.dsp.window.resize({ x =   0, y = -30, relative = true }), { repeating = true, description = "Resize up" })
hl.bind(MOD .. " + SHIFT + Down",  hl.dsp.window.resize({ x =   0, y =  30, relative = true }), { repeating = true, description = "Resize down" })

-- Move active window (floating pixels / tiled direction)
hl.bind(MOD .. " + SHIFT + CTRL + Left",  move_window("left",  30), { repeating = true, description = "Move window left" })
hl.bind(MOD .. " + SHIFT + CTRL + Right", move_window("right", 30), { repeating = true, description = "Move window right" })
hl.bind(MOD .. " + SHIFT + CTRL + Up",    move_window("up",    30), { repeating = true, description = "Move window up" })
hl.bind(MOD .. " + SHIFT + CTRL + Down",  move_window("down",  30), { repeating = true, description = "Move window down" })

-- Mouse drag / resize
hl.bind(MOD .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true, description = "Hold to move window" })
hl.bind(MOD .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Hold to resize window" })
hl.bind(MOD .. " + SHIFT + Z", hl.dsp.window.drag(),   { mouse = true, description = "Hold to move window" })
hl.bind(MOD .. " + SHIFT + X", hl.dsp.window.resize(), { mouse = true, description = "Hold to resize window" })

-- Custom Shell (Quickshell Launcher/Bar/Notifications/Switcher, Theme Switcher, Lock, Logout)
hl.bind(MOD .. " + A",         hl.dsp.exec_cmd("qs -c switcher ipc call launcher toggle"),                                                 { description = "Application launcher" })
hl.bind(MOD .. " + N",         hl.dsp.exec_cmd("qs -c switcher ipc call notify toggle"),                                                  { description = "Notifications drawer" })
hl.bind(MOD .. " + Z",         hl.dsp.exec_cmd(home .. "/.config/personal_scripts/theme-switch.sh --bar-toggle"),                         { description = "Toggle bar / deck" })
hl.bind(MOD .. " + SHIFT + T", hl.dsp.exec_cmd(home .. "/.config/personal_scripts/theme-switch.sh --menu"),                              { description = "Theme switcher menu" })
hl.bind(MOD .. " + CTRL + T",  hl.dsp.exec_cmd(home .. "/.config/personal_scripts/theme-switch.sh --toggle"),                            { description = "Toggle desktop theme" })
hl.bind(MOD .. " + L",         hl.dsp.exec_cmd("pidof hyprlock || hyprlock"),                                                             { description = "Lock screen" })
hl.bind(MOD .. " + SHIFT + L", hl.dsp.exec_cmd("qs -c switcher ipc call power picker"),                                                   { description = "Power menu style picker" })
hl.bind(MOD .. " + slash",     hl.dsp.exec_cmd("qs -c switcher ipc call keybinds toggle"),                                                { description = "Keybindings cheat-sheet" })
hl.bind("CTRL + ALT + Delete", hl.dsp.exec_cmd(home .. "/.config/wlogout/logout-simple.sh"),                                              { description = "Logout menu" })

-- Live-preview window/workspace switcher: hold SUPER, tap TAB/SHIFT+TAB, release SUPER to switch
local switcher_active = false
local switcher_guard  = nil

local function commit_switcher()
    if not switcher_active then return end
    switcher_active = false
    if switcher_guard then switcher_guard:set_enabled(false) end
    hl.exec_cmd("qs -c switcher ipc call switcher commit")
    hl.dispatch(hl.dsp.submap("reset"))
end

local function cancel_switcher()
    if not switcher_active then return end
    switcher_active = false
    if switcher_guard then switcher_guard:set_enabled(false) end
    hl.exec_cmd("qs -c switcher ipc call switcher cancel")
    hl.dispatch(hl.dsp.submap("reset"))
end

switcher_guard = hl.timer(function()
    if switcher_active and not hl.is_key_down("Super_L") and not hl.is_key_down("Super_R") then
        commit_switcher()
    end
end, { timeout = 25, type = "repeat" })
switcher_guard:set_enabled(false)

local function open_switcher(dir)
    switcher_active = true
    hl.exec_cmd("qs -c switcher ipc call switcher " .. dir)
    hl.dispatch(hl.dsp.submap("switcher"))
    switcher_guard:set_enabled(true)
end

hl.bind(MOD .. " + TAB",         function() open_switcher("next") end, { description = "Live window switcher" })
hl.bind(MOD .. " + SHIFT + TAB", function() open_switcher("prev") end, { description = "Live window switcher (reverse)" })

hl.define_submap("switcher", function()
    hl.bind(MOD .. " + TAB",         hl.dsp.exec_cmd("qs -c switcher ipc call switcher next"))
    hl.bind(MOD .. " + SHIFT + TAB", hl.dsp.exec_cmd("qs -c switcher ipc call switcher prev"))
    hl.bind("TAB",                   hl.dsp.exec_cmd("qs -c switcher ipc call switcher next"))
    hl.bind("SHIFT + TAB",           hl.dsp.exec_cmd("qs -c switcher ipc call switcher prev"))
    hl.bind("Right",                 hl.dsp.exec_cmd("qs -c switcher ipc call switcher next"))
    hl.bind("Left",                  hl.dsp.exec_cmd("qs -c switcher ipc call switcher prev"))
    hl.bind("Return",                commit_switcher, { ignore_mods = true })
    hl.bind("Escape",                cancel_switcher, { ignore_mods = true })
    hl.bind("Super_L",               commit_switcher, { release = true, ignore_mods = true, transparent = true, non_consuming = true })
    hl.bind("Super_R",               commit_switcher, { release = true, ignore_mods = true, transparent = true, non_consuming = true })
end)

-- Apps
hl.bind(MOD .. " + T",         hl.dsp.exec_cmd(terminal),                                            { description = "Terminal" })
hl.bind(MOD .. " + ALT + T",   hl.dsp.exec_cmd("kitty --single-instance --class floating-kitty"),    { description = "Floating terminal" })
hl.bind(MOD .. " + E",         hl.dsp.exec_cmd(terminal .. " -e " .. explorer),                      { description = "File explorer (yazi)" })
hl.bind(MOD .. " + ALT + E",   hl.dsp.exec_cmd('qs -c switcher ipc call files toggle ""'),            { description = "File manager (QML)" })
hl.bind(MOD .. " + B",         hl.dsp.exec_cmd(browser),                                             { description = "Web browser" })
hl.bind(MOD .. " + D",         hl.dsp.exec_cmd("discord"),                                           { description = "Discord" })
hl.bind(MOD .. " + F",         hl.dsp.exec_cmd("sioyek"),                                            { description = "Sioyek PDF reader" })
hl.bind(MOD .. " + V",         hl.dsp.exec_cmd("qs -c switcher ipc call clipboard toggle"),           { description = "Clipboard palette" })
hl.bind(MOD .. " + C",         hl.dsp.exec_cmd("qs -c switcher ipc call clock toggle"),               { description = "Floating clock" })
hl.bind(MOD .. " + SHIFT + C", hl.dsp.exec_cmd("qs -c switcher ipc call clock picker"),               { description = "Clock style picker" })
hl.bind(MOD .. " + M",         hl.dsp.exec_cmd(home .. "/.config/personal_scripts/music-scratchpad.sh"), { description = "Music scratchpad (cliamp)" })
hl.bind(MOD .. " + SHIFT + M", hl.dsp.exec_cmd("qs -c switcher ipc call media toggle"),                   { description = "Media visualizer studio" })
hl.bind(MOD .. " + SHIFT + B", hl.dsp.exec_cmd("qs -c switcher ipc call bluetooth toggle"),           { description = "Bluetooth popover" })
hl.bind(MOD .. " + I",         hl.dsp.exec_cmd("qs -c switcher ipc call wifi toggle"),                { description = "Wi-Fi popover" })
hl.bind(MOD .. " + SHIFT + I", hl.dsp.exec_cmd("qs -c switcher ipc call caffeine toggle"),            { description = "Toggle Caffeine (prevent sleep)" })
hl.bind(MOD .. " + K",         hl.dsp.exec_cmd("qs -c switcher ipc call focus toggle"),               { description = "Focus Hub (Pomodoro & Tasks)" })
hl.bind(MOD .. " + SHIFT + K", hl.dsp.exec_cmd("qs -c switcher ipc call focus toggleRun"),            { description = "Start/pause Pomodoro timer" })
hl.bind(MOD .. " + O",         hl.dsp.exec_cmd("qs -c switcher ipc call notes toggle"),               { description = "Quick scratchpad notes" })
hl.bind(MOD .. " + R",         hl.dsp.exec_cmd("qs -c switcher ipc call session toggle"),             { description = "Session restore & profiles" })
hl.bind(MOD .. " + SHIFT + R", hl.dsp.exec_cmd("python3 " .. home .. "/.config/personal_scripts/session-manager.py save --kind manual --notify"), { description = "Quick-save session snapshot" })
hl.bind(MOD .. " + SHIFT + W", hl.dsp.exec_cmd("qs -c switcher ipc call wallpaper toggle"),           { description = "Wallpaper coverflow picker" })
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd("kitty --single-instance -e sh -c 'command -v btop >/dev/null && exec btop || exec htop'"), { description = "System monitor" })

-- Personal scripts & compositor profiles
hl.bind(MOD .. " + SHIFT + N", hl.dsp.exec_cmd(home .. "/.config/personal_scripts/hypr-profile normal"), { description = "Normal compositor profile" })
hl.bind(MOD .. " + ALT + C",   hl.dsp.exec_cmd(home .. "/.config/personal_scripts/hypr-profile coding"), { description = "Coding compositor profile" })
hl.bind(MOD .. " + SHIFT + D", hl.dsp.exec_cmd(home .. "/.config/personal_scripts/hide.sh"),             { description = "Hide/restore all windows" })

-- Screenshots & color picker (grim + slurp + satty)
hl.bind(MOD .. " + SHIFT + P", hl.dsp.exec_cmd("hyprpicker -an"),                                                                                                 { description = "Color picker" })
hl.bind(MOD .. " + P",         hl.dsp.exec_cmd('grim -g "$(slurp)" - | satty --filename -'),                                                                      { description = "Snip screen (satty)" })
hl.bind(MOD .. " + CTRL + P",  hl.dsp.exec_cmd('grim -g "$(slurp)" - | satty --filename -'),                                                                      { description = "Snip screen (satty)" })
hl.bind(MOD .. " + ALT + P",   hl.dsp.exec_cmd('grim -g "$(slurp -o)" - | satty --filename -'),                                                                   { locked = true, description = "Capture monitor (satty)" })
hl.bind("Print",               hl.dsp.exec_cmd('grim -o "$(hyprctl monitors -j | jq -r \'.[] | select(.focused) | .name\')" - | satty --filename -'),            { locked = true, description = "Capture focused monitor (satty)" })

-- Audio & brightness (wpctl / brightnessctl + Quickshell OSD)
hl.bind("F10",                   hl.dsp.exec_cmd(home .. "/.config/personal_scripts/osd.sh vol-mute"),    { locked = true, description = "Toggle mute" })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd(home .. "/.config/personal_scripts/osd.sh vol-mute"),    { locked = true, description = "Toggle mute" })
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd(home .. "/.config/personal_scripts/osd.sh mic-mute"),    { locked = true, description = "Toggle mic mute" })
hl.bind("F11",                   hl.dsp.exec_cmd(home .. "/.config/personal_scripts/osd.sh vol-down"),    { locked = true, repeating = true, description = "Volume down" })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd(home .. "/.config/personal_scripts/osd.sh vol-down"),    { locked = true, repeating = true, description = "Volume down" })
hl.bind("F12",                   hl.dsp.exec_cmd(home .. "/.config/personal_scripts/osd.sh vol-up"),      { locked = true, repeating = true, description = "Volume up" })
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd(home .. "/.config/personal_scripts/osd.sh vol-up"),      { locked = true, repeating = true, description = "Volume up" })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd(home .. "/.config/personal_scripts/osd.sh bright-up"),   { locked = true, repeating = true, description = "Brightness up" })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(home .. "/.config/personal_scripts/osd.sh bright-down"), { locked = true, repeating = true, description = "Brightness down" })

-- Media controls (targets currently Playing player, falls back to any player)
local function media_cmd(action)
    return hl.dsp.exec_cmd(
        "sh -c 'p=$(playerctl -a -f \"{{playerInstance}} {{status}}\" status 2>/dev/null | grep -m1 \" Playing$\" | cut -d\" \" -f1); playerctl --player=\"${p:-%any}\" " .. action .. "'"
    )
end

hl.bind("XF86AudioPlay",                  media_cmd("play-pause"), { locked = true, description = "Play/pause media" })
hl.bind("XF86AudioPause",                 media_cmd("play-pause"), { locked = true, description = "Play/pause media" })
hl.bind("XF86AudioNext",                  media_cmd("next"),       { locked = true, description = "Next track" })
hl.bind("XF86AudioPrev",                  media_cmd("previous"),   { locked = true, description = "Previous track" })
hl.bind(MOD .. " + bracketright",         media_cmd("next"),       { description = "Media next" })
hl.bind(MOD .. " + SHIFT + bracketright", media_cmd("next"),       { description = "Media next" })
hl.bind(MOD .. " + bracketleft",          media_cmd("previous"),   { description = "Media previous" })
hl.bind(MOD .. " + SHIFT + bracketleft",  media_cmd("previous"),   { description = "Media previous" })
hl.bind(MOD .. " + Y",                    media_cmd("play-pause"), { description = "Media play/pause" })

-- Workspaces 1..10
for i = 1, 10 do
    local key = tostring(i % 10)
    hl.bind(MOD .. " + " .. key,         hl.dsp.focus({ workspace = i }),                      { description = "Workspace " .. i })
    hl.bind(MOD .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }),                { description = "Move to workspace " .. i })
    hl.bind(MOD .. " + ALT + " .. key,   hl.dsp.window.move({ workspace = i, follow = false }), { description = "Move silently to workspace " .. i })
end

-- Relative & special workspaces
hl.bind(MOD .. " + CTRL + Right",       hl.dsp.focus({ workspace = "r+1" }),                       { description = "Next relative workspace" })
hl.bind(MOD .. " + CTRL + Left",        hl.dsp.focus({ workspace = "r-1" }),                       { description = "Previous relative workspace" })
hl.bind(MOD .. " + CTRL + Down",        hl.dsp.focus({ workspace = "empty" }),                     { description = "Nearest empty workspace" })
hl.bind(MOD .. " + CTRL + ALT + Right", hl.dsp.window.move({ workspace = "r+1" }),                 { description = "Move window to next workspace" })
hl.bind(MOD .. " + CTRL + ALT + Left",  hl.dsp.window.move({ workspace = "r-1" }),                 { description = "Move window to prev workspace" })
hl.bind(MOD .. " + mouse_down",         hl.dsp.focus({ workspace = "e+1" }),                       { description = "Scroll next workspace" })
hl.bind(MOD .. " + mouse_up",           hl.dsp.focus({ workspace = "e-1" }),                       { description = "Scroll prev workspace" })
hl.bind(MOD .. " + S",                  hl.dsp.workspace.toggle_special("scratchpad"),             { description = "Toggle scratchpad" })
hl.bind(MOD .. " + SHIFT + S",          hl.dsp.window.move({ workspace = "special:scratchpad" }),  { description = "Move to scratchpad" })
hl.bind(MOD .. " + ALT + S",            hl.dsp.window.move({ workspace = "special:scratchpad", follow = false }), { description = "Move silently to scratchpad" })

---------------------
---- LAYER RULES ----
---------------------
hl.layer_rule({
    name         = "quickshell-switcher",
    match        = { namespace = "^quickshell-switcher$" },
    blur         = true,
    ignore_alpha = 0.6,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-osd",
    match        = { namespace = "^quickshell-osd$" },
    blur         = true,
    ignore_alpha = 0.2,
    no_anim      = true,
})

hl.layer_rule({
    name    = "selection-no-anim",
    match   = { namespace = "^selection$" },
    no_anim = true,
})

hl.layer_rule({
    name    = "wlogout-blur",
    match   = { namespace = "^logout_dialog$" },
    blur    = true,
    no_anim = true,
})

hl.layer_rule({
    name         = "quickshell-topbar",
    match        = { namespace = "^quickshell-topbar$" },
    blur         = true,
    ignore_alpha = 0.05,
    animation    = "slide top",
})

hl.layer_rule({
    name         = "quickshell-notify-drawer",
    match        = { namespace = "^quickshell-notify-drawer$" },
    blur         = true,
    ignore_alpha = 0.05,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-audio",
    match        = { namespace = "^quickshell-audio$" },
    blur         = true,
    ignore_alpha = 0.05,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-media",
    match        = { namespace = "^quickshell-media$" },
    blur         = true,
    ignore_alpha = 0.05,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-mediastudio",
    match        = { namespace = "^quickshell-mediastudio$" },
    blur         = true,
    ignore_alpha = 0.6,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-notify-toast",
    match        = { namespace = "^quickshell-notify-toast$" },
    blur         = true,
    ignore_alpha = 0.05,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-clipboard",
    match        = { namespace = "^quickshell-clipboard$" },
    blur         = true,
    ignore_alpha = 0.6,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-launcher",
    match        = { namespace = "^quickshell-launcher$" },
    blur         = true,
    ignore_alpha = 0.6,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-filechooser",
    match        = { namespace = "^quickshell-filechooser$" },
    blur         = true,
    ignore_alpha = 0.6,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-clock",
    match        = { namespace = "^quickshell-clock$" },
    blur         = true,
    ignore_alpha = 0.6,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-keybinds",
    match        = { namespace = "^quickshell-keybinds$" },
    blur         = true,
    ignore_alpha = 0.6,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-focus",
    match        = { namespace = "^quickshell-focus$" },
    blur         = true,
    ignore_alpha = 0.6,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-notes",
    match        = { namespace = "^quickshell-notes$" },
    blur         = true,
    ignore_alpha = 0.6,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-wifi",
    match        = { namespace = "^quickshell-wifi$" },
    blur         = true,
    ignore_alpha = 0.6,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-bluetooth",
    match        = { namespace = "^quickshell-bluetooth$" },
    blur         = true,
    ignore_alpha = 0.6,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-power",
    match        = { namespace = "^quickshell-power$" },
    blur         = true,
    ignore_alpha = 0.6,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-wallpicker",
    match        = { namespace = "^quickshell-wallpicker$" },
    blur         = true,
    ignore_alpha = 0.6,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-themepicker",
    match        = { namespace = "^quickshell-themepicker$" },
    blur         = true,
    ignore_alpha = 0.05,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-transition",
    match        = { namespace = "^quickshell-transition$" },
    blur         = true,
    ignore_alpha = 0.05,
    no_anim      = true,
})

hl.layer_rule({
    name         = "quickshell-session",
    match        = { namespace = "^quickshell-session$" },
    blur         = true,
    ignore_alpha = 0.05,
    no_anim      = true,
})

----------------------
---- WINDOW RULES ----
----------------------
hl.window_rule({
    name           = "suppress-maximize-events",
    match          = { class = ".*" },
    suppress_event = "maximize",
})

hl.window_rule({
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },
    no_focus = true,
})

-- Idle inhibit on fullscreen media & browsers
hl.window_rule({
    name         = "idle-inhibit-media",
    match        = { class = "^(.*celluloid.*|.*mpv.*|.*vlc.*|.*[Ss]potify.*|.*LibreWolf.*|.*floorp.*|.*brave-browser.*|.*firefox.*|.*chromium.*|.*zen.*|.*vivaldi.*)$" },
    idle_inhibit = "fullscreen",
})

-- Picture-in-Picture
hl.window_rule({
    name              = "picture-in-picture",
    match             = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" },
    float             = true,
    keep_aspect_ratio = true,
    move              = "(monitor_w*0.73) (monitor_h*0.72)",
    size              = "(monitor_w*0.25) (monitor_h*0.25)",
    pin               = true,
})

-- Opacity rules
hl.window_rule({
    name    = "opacity-browsers",
    match   = { class = "^(firefox|zen|brave-browser)$" },
    opacity = "0.94 0.90 1",
})

hl.window_rule({
    name    = "opacity-apps",
    match   = { class = "^(kitty|code-oss|[Cc]ode|discord|vesktop|org\\.kde\\.dolphin|thunar|nwg-look|qt6ct|kvantummanager)$" },
    opacity = "0.88 0.84 1.0",
})

hl.window_rule({
    name    = "kitty-fullscreen-opaque",
    match   = { class = "^(kitty|kitty-ws-([0-9]+|scratchpad))$", fullscreen = true },
    opaque  = true,
    opacity = "1.0 1.0 1.0",
})

-- Session Manager: per-workspace Kitty placement while keeping --single-instance RAM sharing
for i = 1, 15 do
    hl.window_rule({
        name      = "kitty-session-ws-" .. i,
        match     = { class = "^(kitty-ws-" .. i .. ")$" },
        workspace = tostring(i) .. " silent",
        opacity   = "0.88 0.84 1.0",
    })
end

hl.window_rule({
    name      = "kitty-session-scratchpad",
    match     = { class = "^(kitty-ws-scratchpad)$" },
    workspace = "special:scratchpad silent",
    opacity   = "0.88 0.84 1.0",
})

hl.window_rule({
    name    = "opacity-blender",
    match   = { class = "^(blender)$" },
    opacity = "1.00 1.00 1",
})

-- Personal floating/scratchpad utilities
hl.window_rule({
    name   = "floating-kitty",
    match  = { class = "^(floating-kitty)$" },
    float  = true,
    size   = "(monitor_w*0.55) (monitor_h*0.55)",
    center = true,
})

hl.window_rule({
    name      = "cliamp-scratchpad",
    match     = { class = "^(cliamp-scratchpad)$" },
    float     = true,
    size      = "(monitor_w*0.68) (monitor_h*0.66)",
    center    = true,
    workspace = "special:music silent",
    opacity   = "0.88 0.84 1.0",
})

hl.window_rule({
    name   = "tty-clock",
    match  = { class = "^(tty-clock-window)$" },
    float  = true,
    size   = "(monitor_w*0.4) (monitor_h*0.35)",
    center = true,
})

hl.window_rule({
    name   = "bluetui",
    match  = { class = "^(bluetui-window)$" },
    float  = true,
    size   = "(monitor_w*0.7) (monitor_h*0.7)",
    center = true,
})

hl.window_rule({
    name   = "nmtui",
    match  = { class = "^(nmtui-window)$" },
    float  = true,
    size   = "(monitor_w*0.55) (monitor_h*0.6)",
    center = true,
})

hl.window_rule({
    name   = "satty",
    match  = { class = "^(com\\.gabm\\.satty)$" },
    float  = true,
    size   = "(monitor_w*0.8) (monitor_h*0.8)",
    center = true,
})

hl.window_rule({
    name  = "ghidra-project-manager",
    match = { initial_title = "^(Ghidra: NO ACTIVE PROJECT)" },
    float = true,
})

hl.window_rule({
    name  = "blender-image-editor",
    match = { class = "^(blender)$", initial_title = "^(Image Editor)$" },
    float = true,
    size  = "(monitor_w*0.5) (monitor_h*0.5)",
})

hl.window_rule({
    name             = "jetbrains-popups",
    match            = { class = "^(.*jetbrains.*)$", title = "^(win[0-9]+)$" },
    no_initial_focus = true,
})

-- GTK portal file chooser: opaque surface, centered floating geometry, no blur/fade desync
hl.window_rule({
    name    = "gtk-portal-filechooser",
    match   = { class = "^(xdg-desktop-portal-gtk|org\\.freedesktop\\.impl\\.portal\\.desktop\\.gtk)$" },
    float   = true,
    center  = true,
    size    = "(monitor_w*0.62) (monitor_h*0.70)",
    opaque  = true,
    opacity = "1.0 1.0 1.0",
    no_blur = true,
    no_anim = true,
})

-- Common floating dialogs
hl.window_rule({
    name  = "common-floating-apps",
    match = { class = "^(org\\.pulseaudio\\.pavucontrol|blueman-manager|nm-connection-editor|hyprpolkitagent|hyprland-share-picker|org\\.freedesktop\\.impl\\.portal\\.desktop\\.hyprland)$" },
    float = true,
})
