-- Reforged's reclaim labels (ours, 2026-12-01; the user: "write up some scripts to replace the FAF scripts that were
-- removed so we can get those functions back. Just make sure it's your own scripts"). The interface's half; the
-- simulation's half is our hook of /lua/sim/Prop.lua, whose Sync.ReforgedReclaim tells of every prop's mass when it
-- changes. Our hook of /lua/UserSync.lua hands each beat's to Update.
--
-- While Ctrl and Shift are held, or all the time after the key action "reforged_reclaim_labels", the mass that the
-- wrecks, rocks and trees in view would give is written over them in the world view. Props close together on the
-- screen share one label with their sum, so the labels stay readable from any height: which go together is worked out
-- again at most ten times a second, from a grid of the map that every beat keeps up to date; in between, the labels
-- follow the camera every frame. With the Options' "Wrecks appear only once seen" on, a wreck that the player's army
-- and its allies have not seen gets no label until they have (moho64ui_PropSeen, asked only in the beat's own call,
-- where the simulation stands still). Only seen: nothing of the game depends on it.
local UIUtil = import('/lua/ui/uiutil.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')

local CellSize = 16       -- the grid's cell, in map units
local MergePixels = 44    -- props whose labels would be closer than this on the screen share one
local MaxLabels = 150
local MinLabel = 10       -- no label for less mass than this (a few trees)
local Rework = 0.1        -- seconds between workings-out of which props share a label
local Look = 0.05         -- seconds between looks at the keys
local HeldPerBeat = 300   -- unseen wrecks looked at again in each beat, at most
local TextColor = 'ffb4e65a'
local BackColor = 'b4101410'

-- what the simulation told, by prop id: { mass, x, y, z } (and .cell, its grid cell, while it is in the grid)
local props = {}
local count = 0
local cells = {}          -- [cell key] = { [id] = entry }
local held = {}           -- [id] = entry: a wreck not seen yet (the option on)
local heldList, heldAt = {}, 1
local session, lastTick = nil, -1
local wrecksOnceSeen = false
local always = false
local dirty = true

-- (cell keys stay whole numbers a 32-bit float holds: cells -256 .. 767 each way, maps up to 4096 units and more)
local function CellKey(x, z)
    return (math.floor(x / CellSize) + 256) * 1024 + (math.floor(z / CellSize) + 256)
end

local function Place(id, e)
    local k = CellKey(e[2], e[4])
    local c = cells[k]
    if not c then
        c = {}
        cells[k] = c
    end
    c[id] = e
    e.cell = k
end

local function Unplace(id, e)
    local c = e.cell and cells[e.cell]
    if c then
        c[id] = nil
        if next(c) == nil then cells[e.cell] = nil end
    end
    e.cell = nil
end

local function Seen(id)
    if not wrecksOnceSeen then return true end
    return moho64ui_PropSeen(id) and true or false
end

local function Reset()
    props, cells, held, heldList, heldAt, count = {}, {}, {}, {}, 1, 0
    dirty = true
end

local function WrecksOnceSeenNow()
    local f = rawget(_G, 'moho64ui_WrecksOnceSeen')
    return f and f() and true or false
end

-- ---- the beats ----------------------------------------------------------------------------------------------------

local EnsureWatching  -- (below)

-- Each beat's Sync.ReforgedReclaim (nil when no prop changed), from our hook of /lua/UserSync.lua.
function Update(told)
    -- a new game, or the same one played again from its start (a jump back on the replay timeline): afresh
    local info = SessionGetScenarioInfo()
    local tick = GameTick()
    if info ~= session or tick < lastTick then
        Reset()
        session = info
    end
    lastTick = tick
    -- the option switched: every prop looked at again
    local onceSeen = WrecksOnceSeenNow()
    if onceSeen ~= wrecksOnceSeen then
        wrecksOnceSeen = onceSeen
        held, heldList, heldAt = {}, {}, 1
        for id, e in props do
            if e.cell then Unplace(id, e) end
            if Seen(id) then Place(id, e) else held[id] = e end
        end
        dirty = true
    end
    if type(told) == 'table' then
        for id, e in told do
            local old = props[id]
            if old then
                if old.cell then Unplace(id, old) end
                held[id] = nil
                props[id] = nil
                count = count - 1
            end
            if type(e) == 'table' and type(e[1]) == 'number' and type(e[2]) == 'number' and type(e[4]) == 'number' then
                props[id] = e
                count = count + 1
                if Seen(id) then Place(id, e) else held[id] = e end
            end
        end
        dirty = true
    end
    -- the wrecks held back: some of them looked at again in every beat, all of them in turn
    if wrecksOnceSeen and next(held) ~= nil then
        if heldAt > table.getn(heldList) then
            heldList, heldAt = {}, 1
            for id in held do table.insert(heldList, id) end
        end
        local last = math.min(table.getn(heldList), heldAt + HeldPerBeat - 1)
        for i = heldAt, last do
            local id = heldList[i]
            local e = held[id]
            if e and Seen(id) then
                held[id] = nil
                Place(id, e)
                dirty = true
            end
        end
        heldAt = last + 1
    end
    EnsureWatching()
end

-- ---- the labels ---------------------------------------------------------------------------------------------------

local layer, layerView = nil, nil
local labels = {}         -- the controls, made as needed and kept
local shown = {}          -- what the last working-out gave: { mass, x, y, z } each, the biggest first
local showing = false
local sinceWork = 0

local function TheView()
    local ok, wv = pcall(import, '/lua/ui/game/worldview.lua')
    return ok and wv and wv.viewLeft or nil
end

local function Label(i)
    local l = labels[i]
    if l then return l end
    local bg = Bitmap(layer)
    bg:SetSolidColor(BackColor)
    bg:DisableHitTest()
    local text = UIUtil.CreateText(bg, '', 12, UIUtil.bodyFont)
    text:SetColor(TextColor)
    text:SetDropShadow(true)
    text:DisableHitTest()
    LayoutHelpers.AtCenterIn(text, bg)
    bg.Width:Set(function() return text.Width() + 8 end)
    bg.Height:Set(function() return text.Height() + 2 end)
    bg.Left:Set(0)
    bg.Top:Set(0)
    bg.Right:Set(function() return bg.Left() + bg.Width() end)
    bg.Bottom:Set(function() return bg.Top() + bg.Height() end)
    l = { bg = bg, text = text, mass = -1 }
    labels[i] = l
    return l
end

local function MassText(m)
    if m >= 10000 then return string.format("%dk", math.floor(m / 1000 + 0.5)) end
    if m >= 1000 then return string.format("%.1fk", m / 1000) end
    return string.format("%d", math.floor(m + 0.5))
end

-- Which props share which label: the grid's cells in view, taken together by as many as fit in MergePixels on the
-- screen there, then labels too close on the screen put together, the biggest first.
local function Work(view)
    shown = {}
    local w, h = view.Width(), view.Height()
    if not (w > 0 and h > 0) then return end
    local size = SessionGetScenarioInfo().size or { 1024, 1024 }
    -- the map's part in view (the world under the view's edges, kept to the map)
    local x0, z0, x1, z1 = 1e9, 1e9, -1e9, -1e9
    for _, p in { { 0, 0 }, { w, 0 }, { 0, h }, { w, h }, { w / 2, 0 }, { w / 2, h }, { 0, h / 2 }, { w, h / 2 } } do
        local at = UnProject(view, p)
        if at and at[1] == at[1] and at[3] == at[3] then
            x0, x1 = math.min(x0, at[1]), math.max(x1, at[1])
            z0, z1 = math.min(z0, at[3]), math.max(z1, at[3])
        end
    end
    x0, z0 = math.max(x0 - CellSize, -CellSize), math.max(z0 - CellSize, -CellSize)
    x1, z1 = math.min(x1 + CellSize, size[1] + CellSize), math.min(z1 + CellSize, size[2] + CellSize)
    if x1 < x0 or z1 < z0 then return end
    -- a cell's size on the screen, at the view's middle
    local mid = UnProject(view, { w / 2, h / 2 })
    local a = view:Project({ mid[1], mid[2], mid[3] })
    local b = view:Project({ mid[1] + CellSize, mid[2], mid[3] })
    local px = math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y))
    local alone = px >= MergePixels * 2           -- near enough: every prop its own label first
    local g = alone and 1 or math.max(1, math.ceil(MergePixels / math.max(px, 0.01)))
    -- the cells in view, by their groups of g x g
    local groups = {}
    local function Add(key, e)
        local s = groups[key]
        if not s then
            s = { 0, 0, 0, 0 }
            groups[key] = s
        end
        local m = e[1]
        s[1] = s[1] + m
        s[2], s[3], s[4] = s[2] + m * e[2], s[3] + m * e[3], s[4] + m * e[4]
    end
    local cx0, cx1 = math.floor(x0 / CellSize), math.floor(x1 / CellSize)
    local cz0, cz1 = math.floor(z0 / CellSize), math.floor(z1 / CellSize)
    local function Cell(cx, cz, c)
        for id, e in c do
            if alone then Add(id, e) else Add((math.floor(cx / g) + 256) * 1024 + math.floor(cz / g) + 256, e) end
        end
    end
    if (cx1 - cx0 + 1) * (cz1 - cz0 + 1) <= 4096 then
        for cz = cz0, cz1 do
            for cx = cx0, cx1 do
                local c = cells[(cx + 256) * 1024 + (cz + 256)]
                if c then Cell(cx, cz, c) end
            end
        end
    else  -- (a great part of a big map in view: the cells that hold anything, rather than every cell)
        for k, c in cells do
            local cx = math.floor(k / 1024) - 256
            local cz = k - (cx + 256) * 1024 - 256
            if cx >= cx0 and cx <= cx1 and cz >= cz0 and cz <= cz1 then Cell(cx, cz, c) end
        end
    end
    -- where each group's label stands (its props' middle by mass), the biggest first
    local list = {}
    for _, s in groups do
        if s[1] > 0 then table.insert(list, { s[1], s[2] / s[1], s[3] / s[1], s[4] / s[1] }) end
    end
    table.sort(list, function(p, q) return p[1] > q[1] end)
    -- labels too close on the screen put together (a grid of the screen finds the near ones)
    local buckets = {}
    local function BucketKey(bx, by) return (bx + 64) * 512 + (by + 64) end
    for _, s in list do
        local p = view:Project({ s[2], s[3], s[4] })
        if p.x >= -MergePixels and p.x <= w + MergePixels and p.y >= -MergePixels and p.y <= h + MergePixels then
            local bx, by = math.floor(p.x / MergePixels), math.floor(p.y / MergePixels)
            local near
            for dy = -1, 1 do
                for dx = -1, 1 do
                    local bucket = buckets[BucketKey(bx + dx, by + dy)]
                    if bucket then
                        for _, o in bucket do
                            local ex, ey = o.sx - p.x, o.sy - p.y
                            if ex * ex + ey * ey < MergePixels * MergePixels then near = o break end
                        end
                    end
                    if near then break end
                end
                if near then break end
            end
            if near then
                near[1] = near[1] + s[1]
            elseif table.getn(shown) < MaxLabels then
                local o = { s[1], s[2], s[3], s[4], sx = p.x, sy = p.y }
                table.insert(shown, o)
                local key = BucketKey(bx, by)
                buckets[key] = buckets[key] or {}
                table.insert(buckets[key], o)
            end
        end
    end
    -- (the groups that only reached MinLabel together are kept; those below it go)
    local kept = {}
    for _, o in shown do
        if o[1] >= MinLabel then table.insert(kept, o) end
    end
    shown = kept
end

-- Every frame while shown: the labels where their places are on the screen now.
local function Frame(delta)
    local view = layerView
    if not (showing and view) then return end
    sinceWork = sinceWork + (delta or 0)
    if dirty or sinceWork >= Rework then
        dirty, sinceWork = false, 0
        local ok, why = pcall(Work, view)
        if not ok then
            WARN("Reforged reclaim labels: " .. tostring(why))
            shown = {}
        end
    end
    local left, top, w, h = view.Left(), view.Top(), view.Width(), view.Height()
    local n = table.getn(shown)
    for i = 1, n do
        local s = shown[i]
        local l = Label(i)
        local p = view:Project({ s[2], s[3], s[4] })
        if p.x >= 0 and p.x <= w and p.y >= 0 and p.y <= h then
            if l.mass ~= s[1] then
                l.mass = s[1]
                l.text:SetText(MassText(s[1]))
            end
            l.bg.Left:Set(left + p.x - l.bg.Width() / 2)
            l.bg.Top:Set(top + p.y - l.bg.Height() / 2)
            l.bg:Show()
        else
            l.bg:Hide()
        end
    end
    for i = n + 1, table.getn(labels) do labels[i].bg:Hide() end
end

local function MakeLayer(view)
    if layer then pcall(function() layer:Destroy() end) end
    layer, layerView, labels, shown = nil, nil, {}, {}
    if not view then return end
    layer = Group(view)
    LayoutHelpers.FillParent(layer, view)
    layer:DisableHitTest()
    layer.OnFrame = function(self, delta) Frame(delta) end
    layer:Hide()
    layerView = view
end

local function SetShowing(on)
    showing = on
    if not layer then return end
    if on then
        dirty = true
        layer:Show()
        layer:SetNeedsFrameUpdate(true)
        Frame(0)
    else
        layer:SetNeedsFrameUpdate(false)
        layer:Hide()
    end
end

-- The keys looked at, and the layer kept on the game's world view (made anew with a new view: a new game).
local watchGeneration, lastLook = 0, -100
local function Watch(generation)
    while generation == watchGeneration do
        lastLook = GetSystemTimeSeconds()
        local view = TheView()
        if view ~= layerView then
            SetShowing(false)
            MakeLayer(view)
        end
        local want = layer ~= nil and (always or (IsKeyDown('SHIFT') and IsKeyDown('CONTROL'))) and true or false
        if want ~= showing then SetShowing(want) end
        WaitSeconds(Look)
    end
end

EnsureWatching = function()
    if GetSystemTimeSeconds() - lastLook < 1 then return end
    watchGeneration = watchGeneration + 1
    lastLook = GetSystemTimeSeconds()
    local generation = watchGeneration
    ForkThread(function() Watch(generation) end)
end

-- ---- for the player and the tests -----------------------------------------------------------------------------------

-- the key action: the labels all the time, or only while Ctrl and Shift are held
function ToggleAlways()
    if import('/moho64ui/reforged/mode.lua').Vanilla() then return end  -- (a Vanilla game: mode.lua)
    always = not always
    print(always and "Reclaim labels: always on" or "Reclaim labels: while Ctrl and Shift are held")
    EnsureWatching()
end

function Showing() return showing end
function LabelCount() return showing and table.getn(shown) or 0 end
function Count() return count end
function Shown() return shown end
-- what the simulation last told of one prop (its id as the scripts have it), or nil
function Told(id) return props[id] end
-- the props told of within `within` of (x, z), and their mass together
function MassNear(x, z, within)
    local n, m = 0, 0
    for _, e in props do
        local dx, dz = e[2] - x, e[4] - z
        if dx * dx + dz * dz <= within * within then n, m = n + 1, m + e[1] end
    end
    return n, m
end
