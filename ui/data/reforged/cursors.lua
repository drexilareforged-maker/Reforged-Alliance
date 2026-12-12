-- Reforged's watchers' view of the players' cursors (ours, 2026-12-11; ui.md F-ui-148). A client whose Options row "Show My
-- Cursor To Watchers" is on tells the game's watchers (the other clients with no army in the game) where its mouse is on the
-- map, ten times a second, as a private session message ({ ReforgedCursor = { x, z } }): the simulation is not told and
-- no replay has it. A watcher's game (not a replay's) shows each sender as a small sphere with the name, in the sender's
-- army colour (white for another watcher), which trails the real place and moves smoothly; a sender not heard from for
-- two seconds goes. The sender's line is started from our hook of /lua/ui/game/gamemain.lua; the messages arrive through
-- its ReceiveChat hook (Received). Reforged games only.
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Group = import('/lua/maui/group.lua').Group
local UIUtil = import('/lua/ui/uiutil.lua')
local Prefs = import('/lua/user/prefs.lua')

Every = 0.1          -- seconds between two messages
Gone = 2             -- seconds without one: the cursor goes
Follow = 12          -- how fast the shown place follows (the more, the closer it keeps)
Moved = 0.5          -- a place is sent when the mouse has moved this far (map units)

-- for the tests: what was sent, the cursors shown { x, z (heard), sx, sz (shown), heard, color, name }, a test's say that
-- the game is a watcher's, and its own list of the clients to send to
State = { sent = nil, sentCount = 0, cursors = {}, watching = nil, clients = nil, seen = 0 }

local last = nil      -- the place last sent
local group = nil     -- the drawing group over the world view

local function Reforged()
    local ok, v = pcall(function() return not import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and v
end

local function Watching()
    if State.watching ~= nil then return State.watching end
    return GetFocusArmy() == -1 and not SessionIsReplay()
end

function Shared()
    local v = Prefs.GetOption('reforged_cursor_share')
    return v == 1 or v == true
end

local function MyName()
    for _, c in GetSessionClients() or {} do
        if c['local'] then return c.name end
    end
end

-- the clients to send to: those whose armies are all out of the game (or that command none), not this one
function Watchers()
    if State.clients then return State.clients end
    local alive = {}
    for _, info in GetArmiesTable().armiesTable do
        if not info.outOfGame then
            for _, src in info.authorizedCommandSources or {} do alive[src] = true end
        end
    end
    local out = {}
    for index, client in GetSessionClients() or {} do
        local live = false
        for _, src in client.authorizedCommandSources or {} do
            if alive[src] then live = true end
        end
        if not live and not client['local'] then table.insert(out, index) end
    end
    return out
end

-- One look at the mouse: the message sent when it is on the map and has moved. Returns whether one went.
function Step()
    if not Reforged() or SessionIsReplay() or not Shared() then return false end
    local clients = Watchers()
    if not clients[1] then return false end
    local at = GetMouseWorldPos()
    if not at or not at[1] or not at[3] then return false end
    local x, z = math.floor(at[1] * 10 + 0.5) / 10, math.floor(at[3] * 10 + 0.5) / 10
    if last and math.abs(last[1] - x) < Moved and math.abs(last[2] - z) < Moved then return false end
    last = { x, z }
    State.sent = { x, z }
    State.sentCount = State.sentCount + 1
    local ok, why = pcall(function() SessionSendChatMessage(clients, { ReforgedCursor = { x, z } }) end)
    if not ok then WARN("Reforged cursors: " .. tostring(why)) end
    return true
end

local started = false
-- the sender's line, from the game's first update
function Start()
    if started then return end
    started = true
    ForkThread(function()
        while true do
            WaitSeconds(Every)
            local ok, why = pcall(Step)
            if not ok then WARN("Reforged cursors: " .. tostring(why)) end
        end
    end)
end

local function ColorOf(sender)
    local key = string.lower(tostring(sender or ''))
    for _, a in GetArmiesTable().armiesTable do
        if a.nickname and string.lower(a.nickname) == key and type(a.color) == 'string' then
            local c = a.color
            if string.len(c) == 6 then c = 'ff' .. c end
            return c
        end
    end
    return 'ffffffff'
end

local ticking = false
local function Draw(dt)
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local now = CurrentTime()
    local keep = {}
    for name, c in State.cursors do
        if now - c.heard > Gone or not Watching() then
            if c.dot then c.dot:Destroy() c.ring:Destroy() c.label:Destroy() end
        else
            keep[name] = c
            local k = 1 - math.exp(-Follow * dt)
            c.sx = c.sx + (c.x - c.sx) * k
            c.sz = c.sz + (c.z - c.sz) * k
            if view and not c.dot then
                c.ring = Bitmap(view)
                c.ring:SetSolidColor('cc000000')
                c.ring.Width:Set(12) c.ring.Height:Set(12)
                c.ring:DisableHitTest()
                c.dot = Bitmap(view)
                c.dot:SetSolidColor(c.color)
                c.dot.Width:Set(8) c.dot.Height:Set(8)
                c.dot:DisableHitTest()
                c.label = UIUtil.CreateText(view, c.name, 13, UIUtil.bodyFont)
                c.label:SetColor(c.color)
                c.label:SetDropShadow(true)
                c.label:DisableHitTest()
                c.ring.Depth:Set(function() return view.Depth() + 20 end)
                c.dot.Depth:Set(function() return view.Depth() + 21 end)
                c.label.Depth:Set(function() return view.Depth() + 21 end)
            end
            if view and c.dot then
                local ok, p = pcall(function() return view:Project({ c.sx, GetTerrainHeight(c.sx, c.sz), c.sz }) end)
                if ok and p and p.x and p.y then
                    local px, py = view.Left() + p.x, view.Top() + p.y
                    c.ring.Left:Set(px - 6) c.ring.Top:Set(py - 6)
                    c.dot.Left:Set(px - 4) c.dot.Top:Set(py - 4)
                    c.label.Left:Set(px + 9) c.label.Top:Set(py - 8)
                    c.ring:Show() c.dot:Show() c.label:Show()
                else
                    c.ring:Hide() c.dot:Hide() c.label:Hide()
                end
            end
        end
    end
    State.cursors = keep
end

local function Tick()
    if ticking then return end
    ticking = true
    ForkThread(function()
        local before = CurrentTime()
        while next(State.cursors) do
            WaitSeconds(0.03)
            local now = CurrentTime()
            local ok, why = pcall(Draw, now - before)
            if not ok then WARN("Reforged cursors: " .. tostring(why)) end
            before = now
        end
        ticking = false
    end)
end

-- A cursor message from `sender` (gamemain.ReceiveChat's data.ReforgedCursor): { x, z }. Only a watcher of a game shows it.
function Received(sender, data)
    State.seen = State.seen + 1
    if not Reforged() or not Watching() then return false end
    if type(data) ~= 'table' or type(data[1]) ~= 'number' or type(data[2]) ~= 'number' then return false end
    local size = SessionGetScenarioInfo() and SessionGetScenarioInfo().size
    local x, z = data[1], data[2]
    if x ~= x or z ~= z then return false end
    if size and (x < -50 or z < -50 or x > size[1] + 50 or z > size[2] + 50) then return false end
    local mine = MyName()
    if mine and string.lower(mine) == string.lower(tostring(sender)) then return false end
    local name = tostring(sender or '')
    if string.len(name) > 32 then name = string.sub(name, 1, 32) end
    local c = State.cursors[name]
    if not c then
        c = { x = x, z = z, sx = x, sz = z, color = ColorOf(sender), name = name }
        State.cursors[name] = c
    end
    c.x, c.z, c.heard = x, z, CurrentTime()
    Tick()
    return true
end

-- a game's end: nothing left on screen
function Reset()
    for _, c in State.cursors do
        if c.dot then c.dot:Destroy() c.ring:Destroy() c.label:Destroy() end
    end
    State.cursors = {}
    last = nil
end
