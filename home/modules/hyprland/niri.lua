-- niri's column, workspace and keyboard-layout behaviour on top of Hyprland's
-- scrolling layout, for what no built-in dispatcher does. Used by config.lua.

local dsp = hl.dsp
local M = {}

local function run(dispatcher)
    hl.dispatch(dispatcher)
end

-- The column of a tiled window, and the window's 1-based place in it.
local function column_of(window)
    local layout = window and not window.floating and window.layout
    if not layout or not layout.column then
        return nil
    end
    for place, other in ipairs(layout.column.windows) do
        if other.address == window.address then
            return layout.column, place
        end
    end
end

local function layout(message)
    if column_of(hl.get_active_window()) then
        run(dsp.layout(message))
    end
end

function M.layout(message)
    return function()
        layout(message)
    end
end

---- Workspaces ----------------------------------------------------------------

-- Numbered workspaces of the focused monitor in order, and every number in use.
local function numbered_workspaces()
    local monitor, here, used = hl.get_active_monitor(), {}, {}
    for _, workspace in ipairs(hl.get_workspaces()) do
        if not workspace.special and workspace.id then
            used[workspace.id] = true
            if monitor and workspace.monitor and workspace.monitor.id == monitor.id then
                here[#here + 1] = workspace.id
            end
        end
    end
    table.sort(here)
    return here, used
end

-- The next workspace on this monitor, then one new empty workspace; no wrap.
local function neighbour(step)
    local current = hl.get_active_workspace()
    if not current or not current.id then
        return nil
    end
    local here, used = numbered_workspaces()
    local found
    for _, id in ipairs(here) do
        if step < 0 and id < current.id then
            found = id
        elseif step > 0 and id > current.id then
            return id
        end
    end
    if step < 0 or current.windows == 0 then
        return found
    end
    local id = current.id + 1
    while used[id] do
        id = id + 1
    end
    return id
end

local function focus_workspace(step)
    local id = neighbour(step)
    if id then
        run(dsp.focus({ workspace = id }))
    end
end

function M.focus_workspace(step)
    return function()
        focus_workspace(step)
    end
end

-- Reorder: trade numbers with the neighbour. Workspace 1 is always "music".
function M.move_workspace(step)
    return function()
        local current = hl.get_active_workspace()
        local here = numbered_workspaces()
        for i, id in ipairs(here) do
            local other = here[i + step]
            if current and id == current.id and other and id ~= 1 and other ~= 1 then
                local spare = here[#here] + 1000
                run(dsp.workspace.change_id({ workspace = id, id = spare }))
                run(dsp.workspace.change_id({ workspace = other, id = id }))
                run(dsp.workspace.change_id({ workspace = spare, id = other }))
                return
            end
        end
    end
end

---- Columns -------------------------------------------------------------------

function M.focus_column(direction)
    return function()
        if column_of(hl.get_active_window()) then
            layout("focus " .. direction:sub(1, 1))
        else
            run(dsp.focus({ direction = direction }))
        end
    end
end

-- Up or down inside the column. At its end, optionally go on to a workspace.
function M.focus_window(step, workspaces)
    return function()
        local window = hl.get_active_window()
        local column, place = column_of(window)
        if column and column.windows[place + step] then
            layout(step < 0 and "focus u" or "focus d")
        elseif workspaces then
            focus_workspace(step)
        elseif window and window.floating then
            run(dsp.focus({ direction = step < 0 and "up" or "down" }))
        end
    end
end

function M.move_window(step)
    return function()
        local column, place = column_of(hl.get_active_window())
        if column and column.windows[place + step] then
            run(dsp.window.move({ direction = step < 0 and "up" or "down" }))
        end
    end
end

-- One window from each column of the workspace, in order.
local function columns()
    local workspace, found = hl.get_active_workspace(), {}
    for _, window in ipairs(workspace and hl.get_workspace_windows(workspace) or {}) do
        local column, place = column_of(window)
        if column and place == 1 then
            found[column.index + 1] = window
        end
    end
    return found
end

function M.focus_edge(last)
    return function()
        local all = columns()
        local window = all[last and #all or 1]
        if window then
            run(dsp.focus({ window = window }))
        end
    end
end

function M.move_to_edge(last)
    return function()
        local column = column_of(hl.get_active_window())
        if column then
            for _ = 1, last and #columns() - 1 - column.index or column.index do
                layout(last and "swapcol r" or "swapcol l")
            end
        end
    end
end

-- Widen the column into the space that fully visible columns leave free.
-- Hyprland's own "fit expand" counts partly visible ones and can reach zero.
function M.expand_column()
    local focused = hl.get_active_window()
    local column, monitor = column_of(focused), hl.get_active_monitor()
    if not column or not monitor then
        return
    end
    local left, right = monitor.x, monitor.x + monitor.width / monitor.scale
    local free = 1
    for _, window in pairs(columns()) do
        local other = column_of(window)
        if other.index ~= column.index and window.at.x >= left and window.at.x + window.size.x <= right then
            free = free - other.width
        end
    end
    if free > column.width then
        run(dsp.layout("colresize " .. free))
    end
end

-- Take the whole column along, keeping its order, width and focused window.
local function move_column(workspace)
    local window = hl.get_active_window()
    local column = column_of(window)
    if not window then
        return
    end
    if not column then
        run(dsp.window.move({ workspace = workspace }))
        return
    end
    local windows, width = column.windows, column.width
    run(dsp.window.move({ window = windows[1], workspace = workspace, follow = true }))
    for i = 2, #windows do
        run(dsp.focus({ window = windows[i - 1] }))
        run(dsp.window.move({ window = windows[i], workspace = workspace, follow = true }))
        run(dsp.focus({ window = windows[i] }))
        run(dsp.layout("consume_or_expel prev"))
    end
    run(dsp.focus({ window = window }))
    run(dsp.layout("colresize " .. width))
end

function M.move_column_to(workspace)
    return function()
        move_column(workspace)
    end
end

function M.move_column_by(step)
    return function()
        local id = neighbour(step)
        if id then
            move_column(id)
        end
    end
end

---- Monitors ------------------------------------------------------------------

-- With cursor.no_warps, Hyprland would hand the focus straight back to the
-- monitor under the pointer. Bring the pointer along when keys change monitor.
function M.follow_monitor()
    hl.on("monitor.focused", function(monitor)
        local under = hl.get_monitor_at_cursor()
        if monitor and under and under.id ~= monitor.id then
            run(dsp.cursor.move({
                x = monitor.x + monitor.width / monitor.scale / 2,
                y = monitor.y + monitor.height / monitor.scale / 2,
            }))
        end
    end)
end

function M.focus_monitor(direction)
    return function()
        if hl.get_monitor(direction) then
            run(dsp.focus({ monitor = direction }))
        end
    end
end

function M.move_column_to_monitor(direction)
    return function()
        local monitor = hl.get_monitor(direction)
        if monitor and monitor.active_workspace then
            move_column(monitor.active_workspace.id)
        end
    end
end

function M.move_workspace_to_monitor(direction)
    return function()
        if hl.get_monitor(direction) then
            run(dsp.workspace.move({ monitor = direction }))
        end
    end
end

---- Heights -------------------------------------------------------------------

local function column_height(column)
    local total = 0
    for _, window in ipairs(column.windows) do
        total = total + window.size.y
    end
    return total
end

local function grow(window, pixels)
    run(dsp.window.resize({ window = window, x = 0, y = math.floor(pixels + 0.5), relative = true }))
end

function M.resize_height(fraction)
    return function()
        local window = hl.get_active_window()
        local column = column_of(window)
        if column and #column.windows > 1 then
            grow(window, fraction * column_height(column))
        end
    end
end

function M.preset_height(presets)
    return function()
        local window = hl.get_active_window()
        local column = column_of(window)
        if not column or #column.windows < 2 then
            return
        end
        local total = column_height(column)
        local target = presets[1]
        for _, preset in ipairs(presets) do
            if preset * total > window.size.y + 2 then
                target = preset
                break
            end
        end
        grow(window, target * total - window.size.y)
    end
end

function M.reset_heights()
    local column = column_of(hl.get_active_window())
    if not column then
        return
    end
    local even = column_height(column) / #column.windows
    for i = 1, #column.windows - 1 do
        grow(column.windows[i], even - column.windows[i].size.y)
    end
end

---- Floating ------------------------------------------------------------------

function M.switch_floating()
    local current, target = hl.get_active_window(), nil
    if not current then
        return
    end
    for _, window in ipairs(hl.get_workspace_windows(current.workspace)) do
        if window.mapped and window.floating ~= current.floating
            and (not target or window.focus_history_id < target.focus_history_id) then
            target = window
        end
    end
    if target then
        run(dsp.focus({ window = target }))
    end
end

---- Keyboard layout per window --------------------------------------------------

-- Each window keeps its layout and new windows start with the first one.
function M.track_layouts()
    local saved, previous = {}, nil

    local function current()
        for _, device in ipairs(hl.get_devices()) do
            if device.type == "keyboard" and device.main then
                return device.active_layout_index or 0
            end
        end
        return 0
    end

    hl.on("window.active", function(window)
        local now = current()
        if previous then
            saved[previous] = now
        end
        previous = window and window.address
        local wanted = previous and saved[previous] or 0
        if previous and wanted ~= now then
            hl.exec_cmd("hyprctl switchxkblayout all " .. wanted)
        end
    end)

    hl.on("window.destroy", function(window)
        if window then
            saved[window.address] = nil
        end
    end)
end

return M
