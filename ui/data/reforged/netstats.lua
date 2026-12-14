-- [Q3-ui2] The network windows (ours, 2026-12-12; ui.md F-ui-134 and keys.md 13, keys.md "Connection details" and
-- "Bandwidth window"). One small, plain window over the game with a table of the game's players, three views of it, one
-- for each key action:
--   reforged_network_stats        Network statistics: each player's ping, how long they have been quiet, the kind of link
--                                 and the rate each way now (F9 in the Hotbuild and Alternative presets);
--   reforged_connection_details   Connection details: each player's state, link, ping, quiet time, resent packets and the
--                                 packets each way;
--   reforged_bandwidth            Bandwidth: each player's rate each way now and the bytes each way since the link was
--                                 made, with the totals of all.
-- The same key again closes the window; another of the three keys changes its view; the X closes it. The figures are the
-- engine's own (moho64ui_NetworkStats: link traffic, interface only, nothing of the game's state, nothing is sent to
-- anyone); the engine does not give the other players' addresses and none is shown. A game with no network shows the
-- one local player and zeros. The window is updated twice a second while open. Reforged games only.
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return not ok or v
end

local RowHeight = 20
local Interval = 0.5    -- seconds between two refreshes while open

-- for the tests: the open window, its view, what the last refresh showed, and where the figures come from
State = { open = false, mode = false, rows = {}, shown = 0, refreshes = 0, gen = 0 }
Source = function()
    if rawget(_G, 'moho64ui_NetworkStats') then return moho64ui_NetworkStats() end
    return {}
end

local panel = false

-- Figures as text --------------------------------------------------------------------------------------------------

function Bytes(n)
    n = n or 0
    if n < 1024 then return string.format("%d B", math.floor(n + 0.5)) end
    if n < 1048576 then return string.format("%.1f KB", n / 1024) end
    if n < 1073741824 then return string.format("%.2f MB", n / 1048576) end
    return string.format("%.2f GB", n / 1073741824)
end

function Rate(n)
    n = n or 0
    if n < 1024 then return string.format("%d B/s", math.floor(n + 0.5)) end
    if n < 1048576 then return string.format("%.1f KB/s", n / 1024) end
    return string.format("%.2f MB/s", n / 1048576)
end

-- a time in milliseconds
function Millis(ms)
    ms = ms or 0
    if ms >= 10000 then return string.format("%d s", math.floor(ms / 1000 + 0.5)) end
    if ms >= 1000 then return string.format("%.1f s", ms / 1000) end
    return string.format("%d ms", math.floor(ms + 0.5))
end

local function Count(n) return string.format("%d", math.floor((n or 0) + 0.5)) end

local function Link(c)
    if c['local'] then return "this PC" end
    if c.protocol and c.protocol ~= '' then return c.protocol end
    return "none"
end

local function Name(c)
    local name = tostring(c.name or '?')
    local ok, loc = pcall(LOC, name)
    if ok and type(loc) == 'string' then name = loc end
    if name == '' then name = '?' end
    return name
end

-- the colour of a player's row: the game's own colours for fine, slow and lost
local Fine, Slow, Lost = 'ffe8eef2', 'ffffd36b', 'fff08080'
local function Colour(c)
    if c['local'] then return Fine end
    if not c.connected then return Lost end
    if (c.quiet or 0) >= 2000 or (c.ping or 0) >= 500 then return Slow end
    return Fine
end

-- Views: title, columns { label, width in pixels } and what each player's row says --------------------------------

local Views = {
    reforged_network_stats = {
        title = "Network statistics",
        columns = { { "Player", 190 }, { "Ping", 80 }, { "Quiet", 80 }, { "Link", 80 }, { "Sending", 110 }, { "Receiving", 110 } },
        row = function(c)
            local mine = c['local']
            return { Name(c), mine and "-" or Millis(c.ping), mine and "-" or Millis(c.quiet), Link(c), Rate(c.rateOut), Rate(c.rateIn) }
        end,
    },
    reforged_connection_details = {
        title = "Connection details",
        columns = { { "Player", 190 }, { "State", 100 }, { "Link", 80 }, { "Ping", 80 }, { "Quiet", 80 }, { "Resent", 70 },
                    { "Packets out", 100 }, { "Packets in", 100 } },
        row = function(c)
            local mine = c['local']
            local state = mine and "you" or (c.connected and "connected" or "lost")
            return { Name(c), state, Link(c), mine and "-" or Millis(c.ping), mine and "-" or Millis(c.quiet),
                     mine and "-" or Count(c.resends), Count(c.packetsOut), Count(c.packetsIn) }
        end,
    },
    reforged_bandwidth = {
        title = "Bandwidth",
        columns = { { "Player", 190 }, { "Sending", 110 }, { "Receiving", 110 }, { "Sent", 110 }, { "Received", 110 } },
        row = function(c)
            return { Name(c), Rate(c.rateOut), Rate(c.rateIn), Bytes(c.bytesOut), Bytes(c.bytesIn) }
        end,
        total = function(clients)
            local t = { rateOut = 0, rateIn = 0, bytesOut = 0, bytesIn = 0 }
            for _, c in clients do
                t.rateOut = t.rateOut + (c.rateOut or 0)
                t.rateIn = t.rateIn + (c.rateIn or 0)
                t.bytesOut = t.bytesOut + (c.bytesOut or 0)
                t.bytesIn = t.bytesIn + (c.bytesIn or 0)
            end
            return { "All", Rate(t.rateOut), Rate(t.rateIn), Bytes(t.bytesOut), Bytes(t.bytesIn) }
        end,
    },
}

function ViewNames() return { 'reforged_network_stats', 'reforged_connection_details', 'reforged_bandwidth' } end

-- The window's lines for a view and a list of clients (moho64ui_NetworkStats' table): { title, columns, rows =
-- { { cells, colour } ... }, note }. Pure, for the tests too.
function Table(mode, clients)
    local view = Views[mode]
    if not view then return nil end
    local out = { title = view.title, columns = view.columns, rows = {} }
    clients = clients or {}
    for _, c in clients do
        table.insert(out.rows, { cells = view.row(c), colour = Colour(c) })
    end
    if view.total and table.getn(clients) > 1 then
        table.insert(out.rows, { cells = view.total(clients), colour = 'ffb8c8d4' })
    end
    if table.getn(clients) <= 1 then
        out.note = "No other players: this game has no network link."
    end
    return out
end

-- The window -----------------------------------------------------------------------------------------------------

local function Text(parent, label, size, color)
    local t = UIUtil.CreateText(parent, label, size or 13, UIUtil.bodyFont)
    t:SetColor(color or Fine)
    t:DisableHitTest()
    return t
end

local function WidthOf(columns)
    local w = 0
    for _, c in columns do w = w + c[2] end
    return w
end

local function Destroy()
    if panel then
        local p = panel
        panel = false
        p:Destroy()
    end
end

-- the window built for a view and the number of rows it has now
local function Build(mode, t)
    Destroy()
    local root = GetFrame(0)
    local g = Group(root)
    g.Depth:Set(function() return root.Depth() + 60 end)
    g.Width:Set(WidthOf(t.columns) + 40)
    local rows = table.getn(t.rows)
    g.Height:Set(64 + (rows + 1) * RowHeight + (t.note and RowHeight or 0))
    LayoutHelpers.AtLeftTopIn(g, root, 20, 90)
    local back = Bitmap(g)
    back:SetSolidColor('ee101820')
    LayoutHelpers.FillParent(back, g)
    -- [notify2] (PR-48) the controls are children of the background, so above it; Escape closes the window
    back.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' or event.Type == 'ButtonDClick' then
            pcall(function() self:AcquireKeyboardFocus(false) end)
            return true
        end
        if event.Type == 'KeyDown' and event.KeyCode == 27 then
            Close()
            return true
        end
        return false
    end
    g.title = Text(back, t.title, 16, 'ffffe08a')
    LayoutHelpers.AtLeftTopIn(g.title, g, 20, 10)
    local x = Bitmap(back)
    x:SetSolidColor('ff2c3a48')
    x.Width:Set(24)
    x.Height:Set(20)
    LayoutHelpers.AtRightTopIn(x, g, 8, 8)
    x.label = Text(x, 'X', 13)
    LayoutHelpers.AtCenterIn(x.label, x)
    x.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then self:SetSolidColor('ff3f5468') return true end
        if event.Type == 'MouseExit' then self:SetSolidColor('ff2c3a48') return true end
        if event.Type == 'ButtonPress' then Close() return true end
        return false
    end
    g.closeButton = x
    g.headers = {}
    local left = 20
    for i, c in t.columns do
        local h = Text(back, c[1], 13, 'ffb8c8d4')
        LayoutHelpers.AtLeftTopIn(h, g, left, 40)
        g.headers[i] = h
        left = left + c[2]
    end
    g.cells = {}
    for r = 1, rows do
        g.cells[r] = {}
        left = 20
        for i, c in t.columns do
            local cell = Text(back, '', 13)
            LayoutHelpers.AtLeftTopIn(cell, g, left, 40 + r * RowHeight + 4)
            g.cells[r][i] = cell
            left = left + c[2]
        end
    end
    if t.note then
        g.note = Text(back, t.note, 13, 'ffb8c8d4')
        LayoutHelpers.AtLeftTopIn(g.note, g, 20, 40 + (rows + 1) * RowHeight + 8)
    end
    g.rowCount = rows
    g.mode = mode
    panel = g
end

-- the window brought up to date (twice a second while open; for the tests too)
function Refresh()
    if not State.open then return end
    local ok, clients = pcall(Source)
    if not ok or type(clients) ~= 'table' then clients = {} end
    local t = Table(State.mode, clients)
    if not t then return end
    if not panel or panel.mode ~= State.mode or panel.rowCount ~= table.getn(t.rows) or (t.note and not panel.note)
            or (panel.note and not t.note) then
        Build(State.mode, t)
    end
    State.refreshes = State.refreshes + 1
    State.rows = {}
    for r, row in t.rows do
        local cells = {}
        for i, text in row.cells do
            cells[i] = text
            panel.cells[r][i]:SetText(text)
            panel.cells[r][i]:SetColor(row.colour)
        end
        State.rows[r] = cells
    end
    State.shown = table.getn(t.rows)
    State.title = t.title
    State.note = t.note
end

function Close()
    State.open = false
    State.mode = false
    State.rows = {}
    State.shown = 0
    State.gen = (State.gen or 0) + 1   -- (the refreshing thread of this opening ends)
    Destroy()
end

-- the thread that refreshes the window twice a second while this opening lasts
local function Loop(gen)
    while State.open and State.gen == gen do
        WaitSeconds(Interval)
        if State.open and State.gen == gen then
            local ok, why = pcall(Refresh)
            if not ok then
                WARN("Reforged network window: " .. tostring(why))
                Close()
            end
        end
    end
end

-- the key actions: the view's own key closes the window when its view is the one shown
function Open(mode)
    if Vanilla() or not Views[mode] then return end
    if State.open and State.mode == mode then return Close() end
    local fresh = not State.open
    State.open = true
    State.mode = mode
    Refresh()
    if fresh then ForkThread(Loop, State.gen) end
end

function IsOpen() return State.open and true or false end

-- the window's control, for the tests
function Panel() return panel end

Actions = {
    { name = 'reforged_network_stats', category = 'ui', text = "Network statistics window: each player's ping, quiet time, link and traffic now" },
    { name = 'reforged_connection_details', category = 'ui', text = "Connection details window: each player's link state, ping, quiet time, resent packets and packets each way" },
    { name = 'reforged_bandwidth', category = 'ui', text = "Bandwidth window: each player's traffic now and the bytes sent and received" },
}

function Run(name)
    if Vanilla() then return end
    local ok, why = pcall(Open, name)
    if not ok then WARN("Reforged network window: " .. tostring(why)) end
end
