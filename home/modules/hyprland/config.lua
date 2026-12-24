-- Loaded straight from the checkout by home/modules/hyprland.nix, so edits
-- apply on save. A port of home/modules/niri/config.kdl: the same keys do the
-- same things. API: /run/current-system/sw/share/hypr/stubs/hl.meta.lua

local dsp = hl.dsp
-- Relative names would resolve next to hyprland.lua, not next to this file.
local niri = require(debug.getinfo(1, "S").source:match("^@(.*)/") .. "/niri.lua")

---- Monitors --------------------------------------------------------------------

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

-- 14.55" OLED: 1560x1040 logical. 2.5 is the next scale without a remainder.
hl.monitor({ output = "eDP-1", mode = "3120x2080@120", position = "0x0", scale = 2 })

-- HDMI dummy plug streamed to the 16:10 tablet through Weylus; see
-- modules/weylus/README.md. Matched by identity, not by connector.
hl.monitor({ output = "desc:PNP(BBC) HDP-V104 demoset-1", mode = "1440x900@120", position = "auto", scale = 1.125 })

---- Look --------------------------------------------------------------------------

hl.config({
    general = {
        layout = "scrolling",
        -- gaps_in applies to each side, so windows end up 6 apart as well.
        gaps_in = 3,
        gaps_out = 6,
        -- niri's focus ring: only the active window has one.
        border_size = 3,
        col = { active_border = "rgb(7fc8ff)", inactive_border = "rgba(00000000)" },
        no_focus_fallback = true,
    },

    scrolling = {
        column_width = 0.5,
        explicit_column_widths = "0.33333, 0.5, 0.66667",
        fullscreen_on_one_column = false,
        focus_fit_method = 1,
        wrap_focus = false,
        wrap_swapcol = false,
    },

    decoration = {
        rounding = 0,
        shadow = { enabled = false },
        blur = {
            enabled = true,
            passes = 3,
            size = 4,
            noise = 0.2,
            contrast = 1.0,
            brightness = 1.0,
            vibrancy = 0.3,
        },
    },

    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        force_default_wallpaper = 0,
        key_press_enables_dpms = true,
        mouse_move_enables_dpms = true,
        -- Kov restarts a locker that died; without this the screen stays dead.
        allow_session_lock_restore = true,
    },

    ecosystem = { no_update_news = true, no_donation_nag = true },
})

-- niri's springs, with its "slowdown 1.2".
hl.curve("move", { type = "spring", mass = 1, stiffness = 555, damping = 47 })
hl.curve("switch", { type = "spring", mass = 1, stiffness = 694, damping = 53 })
hl.curve("out", { type = "bezier", points = { { 0.16, 1 }, { 0.3, 1 } } })

hl.animation({ leaf = "windows", enabled = true, speed = 3, spring = "move" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 1.8, bezier = "out", style = "popin 50%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.8, bezier = "out", style = "popin 80%" })
hl.animation({ leaf = "fade", enabled = true, speed = 1.8, bezier = "out" })
hl.animation({ leaf = "border", enabled = false })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3, spring = "switch", style = "slidevert" })
-- Kov animates its own surfaces.
hl.animation({ leaf = "layers", enabled = false })
hl.animation({ leaf = "fadeLayers", enabled = false })

---- Input -------------------------------------------------------------------------

hl.config({
    input = {
        kb_layout = "us,ru",
        kb_options = "grp:toggle,compose:rctrl",
        follow_mouse = 1,
        sensitivity = -0.2,
        touchpad = {
            tap_to_click = true,
            tap_and_drag = true,
            drag_lock = 0,
            disable_while_typing = true,
            natural_scroll = true,
            scroll_factor = 0.3,
        },
    },
    cursor = { no_warps = true },
    binds = { scroll_event_delay = 150 },
})

-- Hyprland's sensitivity covers touchpads too; niri's -0.2 was for mice only.
hl.device({ name = "bltp7853:00-347d:7853-touchpad", sensitivity = 0 })

niri.track_layouts()
niri.follow_monitor()

hl.gesture({ fingers = 3, direction = "horizontal", action = "scroll_move" })
hl.gesture({ fingers = 3, direction = "vertical", action = "workspace" })

---- Windows -----------------------------------------------------------------------

-- "music" sits first, as on niri, so Mod+1 opens it. The session starts on 2.
hl.workspace_rule({ workspace = "1", default_name = "music", persistent = true })
hl.on("hyprland.start", function()
    hl.dispatch(dsp.focus({ workspace = 2 }))
end)

-- Tiled windows are told they are maximized. Some, like kitty, remember it and
-- ask to be maximized the next time.
hl.window_rule({ match = { class = ".*" }, suppress_event = "maximize" })

-- Class and title patterns must match the whole string.
hl.window_rule({ match = { class = "(?i).*spotify.*" }, opacity = "0.97", scrolling_width = 1.0, workspace = "1" })
hl.window_rule({ match = { class = ".*code" }, opacity = "0.95" })
hl.window_rule({ match = { class = ".*zed.*" }, opacity = "0.95" })
hl.window_rule({ match = { class = ".*qView.*" }, float = true })
hl.window_rule({ match = { class = ".*telegram.*" }, opacity = "0.9" })
hl.window_rule({ match = { class = ".*[Tt]hunar.*" }, opacity = "0.8" })
hl.window_rule({ match = { title = ".*[Oo]bsidian.*" }, opacity = "0.85" })

-- Hidden from screenshots, recordings and screen sharing.
hl.window_rule({ match = { class = "(?i).*telegram.*" }, no_screen_share = true })
hl.window_rule({ match = { class = "org\\.gnome\\.World\\.Secrets" }, no_screen_share = true })

hl.window_rule({ match = { class = "yanzi-keys" }, float = true, size = "900 700", center = true })

-- Kov's glass surfaces, as in its share/kov/niri-glass.kdl. ignore_alpha keeps
-- the blur inside their rounded corners.
for _, name in ipairs({ "bar-blur", "launcher-glass", "polkit-glass", "toast-glass" }) do
    hl.layer_rule({ match = { namespace = "kov-" .. name }, blur = true, xray = false, ignore_alpha = 0.1 })
end

---- Keys --------------------------------------------------------------------------

local held = { repeating = true }

local function key(keys, action, description, options)
    local opts = { description = description }
    for name, value in pairs(options or {}) do
        opts[name] = value
    end
    hl.bind(keys, type(action) == "string" and dsp.exec_cmd(action) or action, opts)
end

key("SUPER + SHIFT + slash", "kitty --class yanzi-keys sh -c 'hypr-keys | less -R'", "Show these keys")

-- Apps
key("SUPER + Q", "kitty", "Terminal: kitty")
key("SUPER + B", "zen-beta", "Browser: Zen")
key("SUPER + E", "thunar", "File manager: Thunar")
key("SUPER + T", "Telegram", "Telegram")
key("SUPER + S", "spotify", "Spotify")
key("SUPER + Z", "zeditor", "Code editor: Zed")
key("SUPER + G", "obsidian", "Obsidian")
key("SUPER + X", "wechat-arch", "WeChat (Arch distrobox)")

-- Kov
key("SUPER + A", "kov msg control toggle", "Control center")
key("SUPER + N", "kov msg notes toggle", "Quick notes")
key("SUPER + W", "kov msg wallpaper toggle", "Wallpaper picker")
key("SUPER + ALT + W", "kov msg wallpaper random", "Random wallpaper")
key("SUPER + R", "kov msg launcher toggle", "Application launcher")
key("SUPER + ALT + V", "kov msg clipboard", "Clipboard history")
key("SUPER + ALT + R", "kov msg emoji", "Emoji picker")
key("SUPER + SHIFT + Z", "kov msg lock", "Lock screen")

key("XF86AudioRaiseVolume", "kov msg volume +5%", nil, held)
key("XF86AudioLowerVolume", "kov msg volume -5%", nil, held)
key("XF86AudioMute", "kov msg volume mute")
key("XF86MonBrightnessUp", "kov msg brightness +5%", nil, held)
key("XF86MonBrightnessDown", "kov msg brightness -5%", nil, held)
key("SUPER + ALT + N", "kov msg media next", "Next track")
key("XF86AudioNext", "kov msg media next")
key("SUPER + ALT + M", "kov msg media previous", "Previous track")
key("XF86AudioPrev", "kov msg media previous")
key("XF86AudioPlay", "kov msg media toggle")

-- Utilities
key("SUPER + SHIFT + A", "hyprpicker -al", "Pick a color")
key("SUPER + SHIFT + S", "hypr-screenshot region", "Screenshot: region")
key("SUPER + SHIFT + X", "hypr-screenshot screen", "Screenshot: screen")
key("SUPER + SHIFT + C", "hypr-screenshot window", "Screenshot: window")
key("SUPER + SHIFT + T", "translate-screen", "Translate screen region (CN->EN)")

key("SUPER + C", dsp.window.close(), "Close window")

-- Focus and move. Arrows stay in the column; J and K go on to workspaces.
for name, direction in pairs({ left = "left", H = "left", right = "right", L = "right" }) do
    local side = direction:sub(1, 1)
    key("SUPER + " .. name, niri.focus_column(direction), "Focus column " .. direction, held)
    key("SUPER + CTRL + " .. name, niri.layout("swapcol " .. side), "Move column " .. direction, held)
end
key("SUPER + up", niri.focus_window(-1), "Focus window up", held)
key("SUPER + down", niri.focus_window(1), "Focus window down", held)
key("SUPER + K", niri.focus_window(-1, true), "Focus window or workspace up", held)
key("SUPER + J", niri.focus_window(1, true), "Focus window or workspace down", held)
for name, step in pairs({ up = -1, K = -1, down = 1, J = 1 }) do
    key("SUPER + CTRL + " .. name, niri.move_window(step), "Move window in its column", held)
end

key("SUPER + Home", niri.focus_edge(false), "Focus first column")
key("SUPER + End", niri.focus_edge(true), "Focus last column")
key("SUPER + CTRL + Home", niri.move_to_edge(false), "Move column to the start")
key("SUPER + CTRL + End", niri.move_to_edge(true), "Move column to the end")

-- Monitors
for name, direction in pairs({
    left = "l", H = "l", down = "d", J = "d", up = "u", K = "u", right = "r", L = "r",
}) do
    key("SUPER + SHIFT + " .. name, niri.focus_monitor(direction), "Focus monitor")
    key("SUPER + SHIFT + CTRL + " .. name, niri.move_column_to_monitor(direction), "Move column to monitor")
    if #name == 1 then
        key("SUPER + ALT + " .. name, niri.move_workspace_to_monitor(direction), "Move workspace to monitor")
    end
end

-- Workspaces
key("SUPER + U", niri.focus_workspace(1), "Workspace down", held)
key("SUPER + I", niri.focus_workspace(-1), "Workspace up", held)
key("SUPER + CTRL + U", niri.move_column_by(1), "Move column to workspace down")
key("SUPER + CTRL + I", niri.move_column_by(-1), "Move column to workspace up")
key("SUPER + SHIFT + U", niri.move_workspace(1), "Move workspace down")
key("SUPER + SHIFT + I", niri.move_workspace(-1), "Move workspace up")
key("SUPER + Tab", dsp.focus({ workspace = "previous" }), "Previous workspace")
for i = 1, 9 do
    key("SUPER + " .. i, dsp.focus({ workspace = i }), "Workspace " .. i)
    key("SUPER + CTRL + " .. i, niri.move_column_to(i), "Move column to workspace " .. i)
end

-- Wheel
key("SUPER + mouse_down", niri.focus_workspace(1))
key("SUPER + mouse_up", niri.focus_workspace(-1))
key("SUPER + CTRL + mouse_down", niri.move_column_by(1))
key("SUPER + CTRL + mouse_up", niri.move_column_by(-1))
key("SUPER + mouse_left", niri.focus_column("left"))
key("SUPER + mouse_right", niri.focus_column("right"))
key("SUPER + SHIFT + mouse_down", niri.focus_column("right"))
key("SUPER + SHIFT + mouse_up", niri.focus_column("left"))
key("SUPER + CTRL + SHIFT + mouse_down", niri.layout("swapcol r"))
key("SUPER + CTRL + SHIFT + mouse_up", niri.layout("swapcol l"))

-- Hyprland has no touchpad scroll binds, so volume takes three fingers here.
do
    local travelled = 0
    hl.gesture({
        fingers = 3,
        direction = "vertical",
        mods = "SUPER",
        action = {
            start = function()
                travelled = 0
            end,
            update = function(event)
                travelled = travelled + event.delta.y
                if math.abs(travelled) >= 25 then
                    hl.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 0.02" .. (travelled < 0 and "+" or "-"))
                    travelled = 0
                end
            end,
        },
    })
end

-- Dragging with Mod is built into niri.
hl.bind("SUPER + mouse:272", dsp.window.drag(), { mouse = true })
hl.bind("SUPER + mouse:273", dsp.window.resize(), { mouse = true })

-- Columns
key("SUPER + bracketleft", niri.layout("consume_or_expel prev"), "Window into or out of the left column")
key("SUPER + bracketright", niri.layout("consume_or_expel next"), "Window into or out of the right column")
key("SUPER + comma", niri.layout("consume"), "Pull the next window into this column")
key("SUPER + period", niri.layout("expel"), "Push the last window out of this column")
key("SUPER + D", niri.layout("colresize +conf"), "Next column width")
key("SUPER + SHIFT + R", niri.preset_height({ 1 / 3, 1 / 2, 2 / 3 }), "Next window height")
key("SUPER + CTRL + R", niri.reset_heights, "Even window heights")
key("SUPER + F", dsp.window.fullscreen({ mode = "maximized" }), "Maximize window")
key("SUPER + SHIFT + F", dsp.window.fullscreen({ mode = "fullscreen" }), "Fullscreen window")
key("SUPER + CTRL + F", niri.expand_column, "Fill the remaining width")
key("SUPER + CTRL + C", niri.layout("center"), "Center column")
key("SUPER + minus", niri.layout("colresize -0.1"), "Narrower column", held)
key("SUPER + equal", niri.layout("colresize +0.1"), "Wider column", held)
key("SUPER + SHIFT + minus", niri.resize_height(-0.1), "Shorter window", held)
key("SUPER + SHIFT + equal", niri.resize_height(0.1), "Taller window", held)
key("SUPER + V", dsp.window.float({ action = "toggle" }), "Float or tile window")
key("SUPER + SHIFT + V", niri.switch_floating, "Switch between floating and tiled")

---- Overview ----------------------------------------------------------------------

-- Hyprspace, loaded by home/modules/hyprland.nix: a strip of workspaces above
-- the current one. Hyprland itself has nothing like niri's overview.
if hl.plugin.overview then
    hl.config({
        plugin = {
            overview = {
                panelColor = "rgba(001514cc)",
                panelHeight = 200,
                -- The three-finger swipe already changes workspaces.
                disableGestures = true,
            },
        },
    })

    local function toggle()
        hl.plugin.overview.toggle()
    end
    key("SUPER + space", toggle, "Overview")
    hl.gesture({ fingers = 4, direction = "up", action = toggle })
end

-- Stop applications such as remote desktops from grabbing these keys.
key("SUPER + Escape", function()
    local blocked = hl.get_config("binds.disable_keybind_grabbing")
    hl.config({ binds = { disable_keybind_grabbing = not blocked } })
end, "Allow or block shortcut grabbing", { dont_inhibit = true })

key("XF86Assistant", dsp.dpms({ action = "off" }), "Turn off the screens", { dont_inhibit = true })

-- No confirmation dialog here: press twice.
do
    local armed = false
    local function quit()
        if armed then
            hl.exec_cmd("uwsm stop")
            return
        end
        armed = true
        hl.notification.create({ text = "Press again to log out", timeout = 3000, icon = "warning" })
        hl.timer(function()
            armed = false
        end, { timeout = 3000, type = "oneshot" })
    end
    key("SUPER + SHIFT + E", quit, "Log out")
    key("CTRL + ALT + Delete", quit, "Log out")
end
