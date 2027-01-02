-- Reforged's map painting (ours, 2026-12-01; the QoL list's "Map painting": draw on the map, seen by allies and kept in
-- the replay; widened 2026-12-11, ui.md F-ui-147). The interface's half; the simulation's is our hook of
-- /lua/SimCallbacks.lua (ReforgedPaint), which only passes each stroke on, with its painter's army, in
-- Sync.ReforgedPaint; our hook of /lua/UserSync.lua hands those to Received here. The engine draws the strokes as lines
-- on the ground (moho64ui_SetPaint, ui/maui/worldview.cpp).
--
-- Drag with the right mouse button over the map with no unit selected and no order being given (and no Shift held): a
-- stroke, in the army's colour (white for a watcher). Let go: it goes to the game's orders, so every player's game shows
-- it at the same moment, to the painter's allies (and watchers), and a replay shows it when it was drawn. A watcher's
-- stroke goes to the other watchers only, in pieces of a few points, and is not in the replay. Ctrl, Alt and the right
-- button draw with units selected too, and a click without a drag wipes the painter's own strokes.
-- Alt and the right button (nothing selected) wipe the strokes they pass over, in the player's own view. Ctrl, Alt and
-- the right button starting on another painter's stroke wipe it and every stroke that painter draws from then on.
-- A stroke stays for the Options' Painting Duration (25 seconds; 15 for a watcher) and fades in its last seconds. The
-- Options' "Map Painting" is On, Only While Watching, or Off: nothing is drawn or shown.
local Dragger = import('/lua/maui/dragger.lua').Dragger
local Prefs = import('/lua/user/prefs.lua')

FadeSeconds = 5        -- its last seconds, fading out
StepPixels = 6         -- a point of the stroke each time the mouse has moved this far
MaxPoints = 400        -- (the simulation's limit too)
Width = 3              -- pixels
PieceSize = 40         -- points in a watcher's message
Lift = 0.5             -- how far above the ground a line is drawn
Slack = 0.2            -- how far a drawn line may leave that height before it gets another point
MostLines = 1500       -- drawn for one stroke (the engine takes 20000 in all)

-- for the tests: the strokes shown, the last one sent, whether a stroke is being drawn, the painters hidden, the
-- watchers' messages that came (their own too), the last of them sent
State = { strokes = {}, sent = nil, drawing = false, muted = {}, watcherSeen = 0, watcherSent = nil }

local strokes = State.strokes   -- { author, color, points, born, life }
local local_ = nil              -- the stroke being drawn: { points, color }
local ticking = false

-- 'on', 'watching' (only while watching) or 'off'
function Mode()
    local v = Prefs.GetOption('reforged_map_paint')
    if v == 2 then return 'watching' end
    if v == nil or v == 1 or v == true then return 'on' end
    return 'off'
end

local function Watching() return GetFocusArmy() == -1 end

local function Active()
    local m = Mode()
    return m == 'on' or (m == 'watching' and Watching())
end

-- seconds a new stroke stays: the Options' two durations
function Life()
    local key, default = 'reforged_paint_seconds', 25
    if Watching() then key, default = 'reforged_paint_seconds_watching', 15 end
    local v = tonumber(Prefs.GetOption(key))
    if not v or v < 5 then v = default end
    return v
end

local function ArmyColor(army)
    local armies = GetArmiesTable().armiesTable
    local c = armies and armies[army] and armies[army].color
    if type(c) ~= 'string' then return 'ffffffff' end
    if string.len(c) == 6 then c = 'ff' .. c end
    return c
end

local function Visible(army)
    local focus = GetFocusArmy()
    if focus == -1 or army == focus then return true end
    return IsAlly(focus, army) and true or false
end

-- who draws as a watcher: the name of the player, as its key
local function WatcherKey(name) return 'obs:' .. string.lower(tostring(name or '')) end

local function MyName()
    for _, c in GetSessionClients() or {} do
        if c['local'] then return c.name end
    end
end

-- the colour with its alpha scaled (0..1)
local function Faded(color, share)
    local a = tonumber(string.sub(color, 1, 2), 16) or 255
    return string.format('%02x', math.floor(a * share)) .. string.sub(color, 3)
end

-- (TODO 239; report "drawing on the map suffers from hills") A stroke's points are far apart (the mouse moved fast, Thin), and the
-- straight lines between them went through every hill on the way. For the picture only, each viewer's game lays them on its own
-- ground (or the water): between two points the place farthest off the line gets a point of its own, until none is off by more
-- than `slack`. What is sent and kept in a replay stays the few points.
local function Ground(x, z)
    local ground, surface = moho64ui_TerrainHeightAt(x, z)
    return ground and math.max(ground, surface or ground) + Lift
end

local function Lay(out, ax, ay, az, bx, by, bz, slack)
    local n = math.floor(math.max(math.abs(bx - ax), math.abs(bz - az)))   -- (the ground has a height at each whole unit)
    local worst, wx, wy, wz = slack, nil, nil, nil
    for i = 1, n - 1 do
        local f = i / n
        local x, z = ax + (bx - ax) * f, az + (bz - az) * f
        local y = Ground(x, z)
        local off = y and math.abs(y - (ay + (by - ay) * f)) or 0
        if off > worst then worst, wx, wy, wz = off, x, y, z end
    end
    if wx then
        Lay(out, ax, ay, az, wx, wy, wz, slack)
        Lay(out, wx, wy, wz, bx, by, bz, slack)
    else
        table.insert(out, bx) table.insert(out, by) table.insert(out, bz)
    end
end

-- the points to draw for stroke `s`, kept in it: the one being drawn only gets its new part laid
local function OnGround(s)
    if not rawget(_G, 'moho64ui_TerrainHeightAt') then return s.points end
    local p, slack = s.points, s.slack or Slack
    local n = table.getn(p)
    if not s.laid then
        s.laid, s.done = { p[1], Ground(p[1], p[3]) or p[2], p[3] }, 3
    end
    local out = s.laid
    while s.done < n do
        local k, m = s.done, table.getn(out)
        Lay(out, out[m - 2], out[m - 1], out[m], p[k + 1], Ground(p[k + 1], p[k + 3]) or p[k + 2], p[k + 3], slack)
        s.done = k + 3
    end
    if table.getn(out) > MostLines * 3 and slack < 10 then   -- (a very long one over rough ground: coarser)
        s.slack, s.laid = slack * 3, nil
        return OnGround(s)
    end
    return out
end

local function Show()
    local list = {}
    local now = CurrentTime()
    for _, s in strokes do
        local left = s.life - (now - s.born)
        local fade = math.min(FadeSeconds, s.life / 2)
        local share = left < fade and math.max(0, left / fade) or 1
        table.insert(list, { color = Faded(s.color, share), width = Width, points = OnGround(s) })
    end
    if local_ and table.getn(local_.points) >= 6 then
        table.insert(list, { color = local_.color, width = Width, points = OnGround(local_) })
    end
    if moho64ui_SetPaint then moho64ui_SetPaint(list) end
end

-- (while there are strokes: the old ones go, the last seconds fade)
local function Tick()
    if ticking then return end
    ticking = true
    ForkThread(function()
        while strokes[1] or local_ do
            local now = CurrentTime()
            for i = table.getn(strokes), 1, -1 do
                if now - strokes[i].born > strokes[i].life then table.remove(strokes, i) end
            end
            Show()
            WaitSeconds(0.25)
        end
        Show()
        ticking = false
    end)
end

local function Add(author, color, points)
    table.insert(strokes, { author = author, color = color, points = points, born = CurrentTime(), life = Life() })
end

-- Sync.ReforgedPaint of a beat: { army, points, color, tick } or { army, clear = true }
function Received(list)
    if type(list) ~= 'table' then return end
    local changed = false
    for _, p in list do
        if p.clear then
            for i = table.getn(strokes), 1, -1 do
                if strokes[i].author == p.army then table.remove(strokes, i) end
            end
            changed = true
        elseif type(p.points) == 'table' and Active() and Visible(p.army) and not State.muted[p.army] then
            Add(p.army, ArmyColor(p.army), p.points)
            changed = true
        end
    end
    if changed then
        Show()
        Tick()
    end
end

-- A watcher's message from the game's chat (our hook of gamemain.lua's ReceiveChat): { points = {...} } or { clear = true },
-- from `sender`. Only the other watchers get it; what comes back to the sender is not drawn twice.
function ReceivedWatcher(sender, data)
    State.watcherSeen = State.watcherSeen + 1
    if type(data) ~= 'table' or not Watching() or not Active() then return end
    local mine = MyName()
    if mine and string.lower(mine) == string.lower(tostring(sender)) then return end
    local key = WatcherKey(sender)
    if data.clear then
        for i = table.getn(strokes), 1, -1 do
            if strokes[i].author == key then table.remove(strokes, i) end
        end
    elseif type(data.points) == 'table' and not State.muted[key] then
        local n = table.getn(data.points)
        if n < 6 or n > PieceSize * 3 or math.mod(n, 3) ~= 0 then return end
        for i = 1, n do
            if type(data.points[i]) ~= 'number' then return end
        end
        Add(key, 'ffffffff', data.points)
    else
        return
    end
    Show()
    Tick()
end

local function Send(data)
    data.Army = GetFocusArmy()  -- (whose hand it is: with cheats allowed the simulation cannot tell it from the order, TODO 378)
    State.sent = data
    SimCallback({ Func = 'ReforgedPaint', Args = data }, false)
end

-- a watcher's stroke or its wipe, to the other watchers (the clients that command no army)
local function SendWatcher(data)
    State.watcherSent = data
    local ok, why = pcall(function()
        local clients = import('/lua/ui/game/chat.lua').FindClients()
        if data.points then
            local p = data.points
            local n = table.getn(p) / 3
            local i = 1
            while i < n do
                local last = math.min(i + PieceSize - 1, n)
                local piece = {}
                for k = (i - 1) * 3 + 1, last * 3 do table.insert(piece, p[k]) end
                if table.getn(piece) >= 6 then
                    SessionSendChatMessage(clients, { ReforgedPaint = { points = piece } })
                end
                i = last   -- (the next piece starts at this one's last point: the line stays whole)
            end
        else
            SessionSendChatMessage(clients, { ReforgedPaint = data })
        end
    end)
    if not ok then WARN("Reforged map painting: " .. tostring(why)) end
end

local function Round(v) return math.floor(v * 10 + 0.5) / 10 end

local function AddPoint(view)
    local at = GetMouseWorldPos()
    if not at or not at[1] then return end
    local p = local_.points
    local n = table.getn(p)
    if n >= MaxPoints * 3 then return end
    -- (a little above the ground, so the line is not hidden in it)
    table.insert(p, Round(at[1])); table.insert(p, Round(at[2] + 0.3)); table.insert(p, Round(at[3]))
end

-- Fewer points on the straight parts: a point goes when the line from the one before to the one after passes within
-- `tolerance` of it (in ground units).
function Thin(p, tolerance)
    local n = table.getn(p) / 3
    if n < 3 then return p end
    local out = { p[1], p[2], p[3] }
    local ax, az = p[1], p[3]
    for i = 2, n - 1 do
        local bx, bz = p[(i - 1) * 3 + 1], p[(i - 1) * 3 + 3]
        local cx, cz = p[i * 3 + 1], p[i * 3 + 3]
        local dx, dz = cx - ax, cz - az
        local len = math.sqrt(dx * dx + dz * dz)
        local off = len > 0 and math.abs(dx * (bz - az) - dz * (bx - ax)) / len or 0
        if off > tolerance then
            table.insert(out, p[(i - 1) * 3 + 1]); table.insert(out, p[(i - 1) * 3 + 2]); table.insert(out, p[(i - 1) * 3 + 3])
            ax, az = bx, bz
        end
    end
    table.insert(out, p[n * 3 - 2]); table.insert(out, p[n * 3 - 1]); table.insert(out, p[n * 3])
    return out
end

-- the squared distance from (x, z) to the segment (ax, az)-(bx, bz)
local function SegmentDistance2(x, z, ax, az, bx, bz)
    local dx, dz = bx - ax, bz - az
    local len2 = dx * dx + dz * dz
    local t = len2 > 0 and ((x - ax) * dx + (z - az) * dz) / len2 or 0
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    local px, pz = ax + t * dx, az + t * dz
    return (x - px) * (x - px) + (z - pz) * (z - pz)
end

-- how near the pointer must be to a stroke to be on it: ground units, more as the camera is farther out
local function Reach()
    local ok, z = pcall(function() return GetCamera('WorldCamera'):GetZoom() end)
    return math.max(4, ok and type(z) == 'number' and z * 0.02 or 0)
end

-- the strokes of `list` that pass within `reach` of the ground point (x, z): their indexes
local function Near(x, z, reach, other)
    local hit = {}
    local mine = Watching() and WatcherKey(MyName()) or GetFocusArmy()
    for i, s in strokes do
        if not other or s.author ~= mine then
            local p = s.points
            local n = table.getn(p) / 3
            for k = 1, n - 1 do
                if SegmentDistance2(x, z, p[(k - 1) * 3 + 1], p[(k - 1) * 3 + 3], p[k * 3 + 1], p[k * 3 + 3]) <= reach * reach then
                    table.insert(hit, i)
                    break
                end
            end
        end
    end
    return hit
end

-- Wipe what is under the pointer from this view; `mute`: and hide what its painters draw from now on. Returns how many.
function Erase(x, z, mute, other)
    local hit = Near(x, z, Reach(), other)
    local n = table.getn(hit)
    if n == 0 then return 0 end
    local authors = {}
    for _, i in hit do authors[strokes[i].author] = true end
    for k = n, 1, -1 do table.remove(strokes, hit[k]) end
    if mute then
        for a in authors do
            State.muted[a] = true
            -- (everything of theirs on screen goes too)
            for i = table.getn(strokes), 1, -1 do
                if strokes[i].author == a then table.remove(strokes, i) end
            end
        end
    end
    Show()
    return n
end

PaintDragger = Class(Dragger) {
    -- plain: a right press with no unit selected (a click without a drag does nothing then)
    __init = function(self, view, x, y, plain)
        Dragger.__init(self)
        self.View = view
        self.X, self.Y = x, y
        self.Moved = false
        self.Plain = plain
        local_ = { points = {}, color = Watching() and 'ffffffff' or ArmyColor(GetFocusArmy()) }
        State.drawing = true
        AddPoint(view)
        PostDragger(view:GetRootFrame(), 'RBUTTON', self)
    end,

    OnMove = function(self, x, y)
        if math.abs(x - self.X) + math.abs(y - self.Y) < StepPixels then return end
        self.X, self.Y = x, y
        self.Moved = true
        AddPoint(self.View)
        Show()
        Tick()
    end,

    OnRelease = function(self, x, y)
        local stroke = local_
        local_ = nil
        State.drawing = false
        if self.Moved and stroke and table.getn(stroke.points) >= 6 then
            local points = Thin(stroke.points, 0.5)
            if Watching() then
                WatcherStroke(points)
            else
                Send({ Points = points, Color = 1 })
            end
        elseif not self.Moved and not self.Plain then
            if Watching() then
                SendWatcher({ clear = true })
                local key = WatcherKey(MyName())
                for i = table.getn(strokes), 1, -1 do
                    if strokes[i].author == key then table.remove(strokes, i) end
                end
                State.sent = { Clear = true }
            else
                Send({ Clear = true })
            end
        end
        Show()
        self:Destroy()
    end,

    OnCancel = function(self)
        local_ = nil
        State.drawing = false
        Show()
        self:Destroy()
    end,
}

EraseDragger = Class(Dragger) {
    __init = function(self, view, x, y, mute)
        Dragger.__init(self)
        self.View = view
        self.X, self.Y = x, y
        self.Mute = mute
        self.Erased = 0
        State.erasing = true
        self:Sweep()
        PostDragger(view:GetRootFrame(), 'RBUTTON', self)
    end,

    Sweep = function(self)
        local at = GetMouseWorldPos()
        if at and at[1] then
            self.Erased = self.Erased + Erase(at[1], at[3], self.Mute, self.Mute)
        end
    end,

    OnMove = function(self, x, y)
        if math.abs(x - self.X) + math.abs(y - self.Y) < 3 then return end
        self.X, self.Y = x, y
        self:Sweep()
    end,

    OnRelease = function(self, x, y)
        State.erasing = false
        self:Destroy()
    end,

    OnCancel = function(self)
        State.erasing = false
        self:Destroy()
    end,
}

-- nothing selected and no order being given
local function Idle()
    local sel = GetSelectedUnits()
    if sel and sel[1] then return false end
    local ok, mode = pcall(function() return import('/lua/ui/game/commandmode.lua').GetCommandMode() end)
    if ok and type(mode) == 'table' and mode[1] then return false end
    return true
end

-- What a right press with `event`'s modifiers is, at the ground point `at` (nil: the pointer is not over the ground):
-- 'draw' (a stroke; true with units selected too, a click then wipes), 'plain' (a stroke, a click does nothing), 'erase'
-- (wipe what the pointer passes over), 'mute' (the same, and hide its painters from then on), or nil: not painting's.
function Decide(view, event, at)
    local m = event.Modifiers or {}
    if not m.Right or not Active() then return nil end
    if SessionIsReplay() or view:IsInputLocked() then return nil end
    if view._cameraName == 'MiniMap' then return nil end
    if m.Ctrl and m.Alt then
        -- (on another painter's stroke: wipe it and mute its painter; anywhere else, draw, with units selected too)
        if at and at[1] and table.getn(Near(at[1], at[3], Reach(), true)) > 0 then return 'mute' end
        return 'draw'
    end
    if m.Shift or m.Ctrl or not Idle() then return nil end
    return m.Alt and 'erase' or 'plain'
end

-- A right press in a world view (our hook of /lua/ui/controls/worldview.lua): a stroke begins, or the strokes under the
-- pointer are wiped, and the press is taken (the engine then gives no order for it); false: it goes on to the game.
function OnPress(view, event)
    local kind = Decide(view, event, GetMouseWorldPos())
    if not kind then return false end
    local x, y = event.MouseX or 0, event.MouseY or 0
    if kind == 'mute' then
        EraseDragger(view, x, y, true)
    elseif kind == 'erase' then
        EraseDragger(view, x, y, false)
    else
        PaintDragger(view, x, y, kind == 'plain')
    end
    return true
end

-- A watcher's stroke: to the other watchers, and shown here at once (what letting go of the button does).
function WatcherStroke(points)
    points = Thin(points, 0.5)
    SendWatcher({ points = points })
    Add(WatcherKey(MyName()), 'ffffffff', points)
    Tick()
end

-- (a new game: nothing painted, nobody hidden)
function Reset()
    for i = table.getn(strokes), 1, -1 do table.remove(strokes, i) end
    for k in State.muted do State.muted[k] = nil end
    local_ = nil
    Show()
end