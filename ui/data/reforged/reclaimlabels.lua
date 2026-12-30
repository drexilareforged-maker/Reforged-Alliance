-- Reforged's reclaim labels (ours, 2026-12-01; requested: our own scripts in place of the
-- removed FAF scripts, so that their functions come back). The interface's half; the
-- simulation's half is our hook of /lua/sim/Prop.lua, whose Sync.ReforgedReclaim tells of every prop's mass when it
-- changes. Our hook of /lua/UserSync.lua hands each beat's to Update.
--
-- While Ctrl and Shift are held, or all the time after the key action "reforged_reclaim_labels", the mass that the
-- wrecks, rocks and trees in view would give is written over them in the world view. Props close together on the
-- screen share one label with their sum, so the labels stay readable from any height; the biggest sums get labels
-- first, MaxLabels at most.
--
-- How it keeps cheap (game fix 42, 2026-12-09, a player's report that holding Ctrl and Shift drops the frame rate: the
-- labels took up to 95% of the frames with a hundred thousand props or six hundred wrecks on the map, because which
-- props share a label was worked out again every frame once the frames were slow, each time asking the view where every
-- prop in view was on the screen, at 37 us a question). Every beat keeps a grid of the map up to date, each cell of 16
-- with its props' count, their mass and its middle; coarser grids (32, 64 ... 4096 across) are summed from it when
-- first asked and kept until a prop in them changes. Which props share a label is worked out only when the camera has
-- moved (once it stops, and five times a second while it moves) or a prop in the part of the map looked at changed (at
-- most twice a second), from at most MostSums sums in the ground in view: close up the props themselves or squares
-- of 2, 4 or 8 within the cells, else the finest grid of which no more than that are in view. In between, the world
-- view draws the labels where their sums are every frame itself (its SetWorldLabels, ours). With an engine without it,
-- MAUI labels are made ahead, a few at a time before the keys go down, used again, and moved here while the camera
-- moves.
--
-- With the Options' "Wrecks appear only once seen" on, a wreck that the player's army and its allies have not seen
-- gets no label until they have (moho64ui_PropSeen, asked only in the beat's own call, where the simulation stands
-- still). Only seen: nothing of the game depends on it.
--
-- [ui3] (2026-12-11, Q3-ui3, F-ui-060) Finished:
-- - Colour by value: from green for a few mass to red-orange at 30,000, quickly through the small amounts (as the
--   square of the mass up to 95) and slowly through the big ones (its logarithm); a label that one piece makes up
--   mostly is a deeper colour than one summed from many small ones (ColorOf).
-- - Size by value: 12 points, growing with the square root of the mass times the Options' "Reclaim Label Size by
--   Value" (0 to 100, 10 at first; 0: all 12), at most 30 (SizeOf). The biggest are drawn on top.
-- - Combining (the Options' two rows): labels share one only once the camera is farther out than "Combine Reclaim
--   Labels From Zoom" (150 at first, the farthest a reclaim order is taken from; up to 600); closer in, or with
--   "Combine Nearby Reclaim Labels" off, every prop has its own label, the biggest first. Each cell of the grid keeps
--   its biggest prop's mass, so the props worth a label are found without looking at every tree.
-- - At most 1,000 labels with the view's own labels (the engine's limit), 150 with the MAUI labels of an older engine;
--   while the camera moves, the biggest 150 (MovingLabels), all of them again once it stops: 500 labels while the
--   camera moved cost 4 ms a frame (5.5 -> 9.6 ms), standing still nothing (ui/tests/reclaim_labels_ui3_perf.lua). The
--   engine takes each label's colour and size with it (SetWorldLabels' 5th and 6th entries; an older engine draws
--   them all in the one colour and size, as before).
local UIUtil = import('/lua/ui/uiutil.lua')
local Group = import('/lua/maui/group.lua').Group
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Prefs = import('/lua/user/prefs.lua')

local CellSize = 16       -- the grid's cell, in map units
local MergePixels = 44    -- props whose labels would be closer than this on the screen share one
local MaxLabels = 150     -- with MAUI labels (an engine without its own)
local MostLabels = 1000   -- [ui3] with the view's own labels (SetWorldLabels' limit)
local MovingLabels = 150  -- [ui3] ... while the camera moves
local MinLabel = 10       -- no label for less mass than this (a few trees)
local MostSums = 600      -- sums looked at in one working-out, at most (more in view: a coarser grid's)
local Levels = 8          -- the coarser grids: 1 for squares of 32 across, 2 for 64 ... 8 for 4096
local Moving = 0.2        -- seconds between workings-out while the camera moves
local PropsChanged = 0.5  -- seconds between workings-out for props changed in the part of the map looked at
local Look = 0.05         -- seconds between looks at the keys
local MakeAhead = 10      -- labels made ahead at each look while fewer than MaxLabels are made
local HeldPerBeat = 300   -- unseen wrecks looked at again in each beat, at most
local TextColor = 'ffb4e65a'
local BackColor = 'b4101410'
local LabelSize = 12      -- [ui3] the smallest label's size, and every label's with "size by value" at 0
local LargestSize = 30

local Across = { [0] = CellSize }  -- a square's size at each level of the grid
for lv = 1, Levels do Across[lv] = Across[lv - 1] * 2 end

-- what the simulation told, by prop id: { mass, x, y, z } (and .cell, its grid cell's key, while it is in the grid)
local props = {}
local count = 0
-- The grid, kept by every beat: [cell key] = { at = { [id] = entry }, n = props, m = their mass, sx, sy, sz = the sums
-- of mass times place from the cell's corner ox, oz }; and the coarser grids, [level][key] = { m, x, y, z } (mass and
-- its middle) or false (nothing there), summed when first asked and forgotten when a cell under them changed.
local cells = {}
local coarse = {}
local changedCells = {}   -- [cell key] = true: changed since the coarser grids last forgot what lay over them
local held = {}           -- [id] = entry: a wreck not seen yet (the option on)
local heldList, heldAt = {}, 1
local session, lastTick = nil, -1
local wrecksOnceSeen = false
local always = false
local workedArea = nil    -- the part of the map the last working-out looked at: { x0, z0, x1, z1 }
local propsStale = true   -- a prop in it changed since
local summed = false      -- the coarser grids hold sums (else no cell changed need be kept)

-- (keys stay whole numbers a 32-bit float holds: cells -256 .. 767 each way, maps up to 4096 units and more)
local function Key(ix, iz)
    return (ix + 256) * 1024 + (iz + 256)
end

local function Touched(e)
    local a = workedArea
    if a and e[2] >= a[1] and e[2] <= a[3] and e[4] >= a[2] and e[4] <= a[4] then propsStale = true end
end

local function Enter(id, e)
    local cx, cz = math.floor(e[2] / CellSize), math.floor(e[4] / CellSize)
    local k = Key(cx, cz)
    local c = cells[k]
    if not c then
        c = { at = {}, n = 0, m = 0, sx = 0, sy = 0, sz = 0, ox = cx * CellSize, oz = cz * CellSize }
        cells[k] = c
    end
    c.at[id] = e
    local m = e[1]
    c.n, c.m = c.n + 1, c.m + m
    c.sx, c.sy, c.sz = c.sx + m * (e[2] - c.ox), c.sy + m * e[3], c.sz + m * (e[4] - c.oz)
    c.parts = nil
    if c.big and m > c.big then c.big = m end  -- ([ui3] its biggest prop's mass, when known)
    e.cell = k
    if summed then changedCells[k] = true end
    Touched(e)
end

local function Leave(id, e)
    local k = e.cell
    local c = k and cells[k]
    e.cell = nil
    if not (c and c.at[id]) then return end
    c.at[id] = nil
    c.n = c.n - 1
    if c.n <= 0 then
        cells[k] = nil
    else
        local m = e[1]
        c.m = c.m - m
        c.sx, c.sy, c.sz = c.sx - m * (e[2] - c.ox), c.sy - m * e[3], c.sz - m * (e[4] - c.oz)
        c.parts = nil
        if c.big and m >= c.big then c.big = nil end  -- ([ui3] found again when next asked)
    end
    if summed then changedCells[k] = true end
    Touched(e)
end

local function Seen(id)
    if not wrecksOnceSeen then return true end
    return moho64ui_PropSeen(id) and true or false
end

local function Reset()
    props, cells, held, heldList, heldAt, count = {}, {}, {}, {}, 1, 0
    coarse, changedCells, summed = {}, {}, false
    propsStale = true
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
            if e.cell then Leave(id, e) end
            if Seen(id) then Enter(id, e) else held[id] = e end
        end
        propsStale = true
    end
    if type(told) == 'table' then
        for id, e in told do
            local old = props[id]
            if old then
                if old.cell then Leave(id, old) end
                held[id] = nil
                props[id] = nil
                count = count - 1
            end
            -- ([loudreal] a prop with a position that is not a finite number (seen on Setons Clutch 40, 62 beats) made the table index error in Enter:
            -- the whole beat's list was lost to the pcall; now only that prop is left out)
            if type(e) == 'table' and type(e[1]) == 'number' and type(e[2]) == 'number' and type(e[4]) == 'number'
               and e[1] - e[1] == 0 and e[2] - e[2] == 0 and e[4] - e[4] == 0 then
                if type(e[3]) ~= 'number' then e[3] = 0 end
                props[id] = e
                count = count + 1
                if Seen(id) then Enter(id, e) else held[id] = e end
            end
        end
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
                Enter(id, e)
            end
        end
        heldAt = last + 1
    end
    EnsureWatching()
end

-- ---- the grid's sums ----------------------------------------------------------------------------------------------

-- What the coarser grids held over the cells changed since is forgotten (summed again when next asked).
local function Forget()
    for k in changedCells do
        local cx = math.floor(k / 1024) - 256
        local cz = k - (cx + 256) * 1024 - 256
        for lv = 1, Levels do
            cx, cz = math.floor(cx / 2), math.floor(cz / 2)
            local t = coarse[lv]
            if t then t[Key(cx, cz)] = nil end
        end
    end
    changedCells = {}
end

-- The mass in a square of the grid (level 0: a cell; 1: 32 across ...) and its middle: m, x, y, z; nil when none.
local function Sum(lv, ix, iz)
    local key = Key(ix, iz)
    if lv == 0 then
        local c = cells[key]
        if c and c.m > 0 then return c.m, c.ox + c.sx / c.m, c.sy / c.m, c.oz + c.sz / c.m end
        return nil
    end
    local t = coarse[lv]
    if not t then
        t = {}
        coarse[lv] = t
    end
    local s = t[key]
    if s == nil then
        local m, x, y, z = 0, 0, 0, 0
        for dx = 0, 1 do
            for dz = 0, 1 do
                local cm, cx, cy, cz = Sum(lv - 1, ix * 2 + dx, iz * 2 + dz)
                if cm then m, x, y, z = m + cm, x + cm * cx, y + cm * cy, z + cm * cz end
            end
        end
        s = m > 0 and { m, x / m, y / m, z / m } or false
        t[key] = s
        summed = true
    end
    if s then return s[1], s[2], s[3], s[4] end
    return nil
end

-- A cell's props summed in squares of `u` across (2, 4 or 8), kept until the cell changes: { { m, x, y, z } ... }.
local function Parts(c, u)
    if c.parts and c.partsOf == u then return c.parts end
    local per = CellSize / u
    local bins, list = {}, {}
    for _, e in c.at do
        local bx = math.max(0, math.min(per - 1, math.floor((e[2] - c.ox) / u)))
        local bz = math.max(0, math.min(per - 1, math.floor((e[4] - c.oz) / u)))
        local b = bins[bx * per + bz]
        if not b then
            b = { 0, 0, 0, 0 }
            bins[bx * per + bz] = b
            table.insert(list, b)
        end
        local m = e[1]
        b[1], b[2], b[3], b[4] = b[1] + m, b[2] + m * e[2], b[3] + m * e[3], b[4] + m * e[4]
    end
    for _, b in list do
        if b[1] > 0 then b[2], b[3], b[4] = b[2] / b[1], b[3] / b[1], b[4] / b[1] end
    end
    c.parts, c.partsOf = list, u
    return list
end

-- [ui3] A cell's biggest prop's mass (kept until that prop leaves the cell).
local function Big(c)
    if not c.big then
        local big = 0
        for _, e in c.at do
            if e[1] > big then big = e[1] end
        end
        c.big = big
    end
    return c.big
end

-- ---- the labels ---------------------------------------------------------------------------------------------------

local layer, layerView = nil, nil
local engine = false      -- the view draws the labels itself (its SetWorldLabels, game fix 42); else our MAUI labels
local labels = {}         -- the controls, made ahead or as needed, and kept (without the engine's labels)
local shown = {}          -- what the last working-out gave: { mass, x, y, z, sx = , sy = } each, the biggest first
local showing = false
local fresh = true        -- just shown: worked out at once
local workedAt, movedSince = -100, false
local cappedMoving = false  -- [ui3] the last working-out kept to MovingLabels (the camera moving): again once it stops
local workedMid = nil     -- the ground at the view's middle at the last working-out: the camera is looked at by it
local cameraKey = {}
local stats = { works = 0, workSeconds = 0, lastWork = 0, lays = 0, sums = 0, level = '', lastShow = 0, moveSeconds = 0, moves = 0 }

-- Whether the view draws labels at places of the world itself (an engine of game fix 42 or later).
local function EngineLabels(view)
    local ok, f = pcall(function() return view.SetWorldLabels end)
    return ok and (type(f) == 'cfunction' or type(f) == 'function')  -- (the engine's: 'cfunction' here)
end

-- The labels' font: the interface's body font (a name, or a lazy variable giving it).
local function FontName()
    local f = UIUtil.bodyFont
    if type(f) ~= 'string' then
        local ok, v = pcall(function() return f() end)
        f = ok and v or nil
    end
    return type(f) == 'string' and f or 'Arial'
end

local function TheView()
    local ok, wv = pcall(import, '/lua/ui/game/worldview.lua')
    return ok and wv and wv.viewLeft or nil
end

-- A label: a box with the mass in it, all its places plain numbers (no layout functions to work out again).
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
    bg.Left:Set(0)
    bg.Top:Set(0)
    bg.Right:Set(0)
    bg.Bottom:Set(0)
    text.Left:Set(0)
    text.Top:Set(0)
    bg:Hide()
    l = { bg = bg, text = text, mass = -1, w = 8, h = 2, on = false, size = 12 }
    labels[i] = l
    return l
end

local function MassText(m)
    if m >= 10000 then return string.format("%dk", math.floor(m / 1000 + 0.5)) end
    if m >= 1000 then return string.format("%.1fk", m / 1000) end
    return string.format("%d", math.floor(m + 0.5))
end

-- [ui3] The Options' rows, looked at twice a second (Watch): combining on, the zoom it starts from (150 to 600), the
-- size by value (0 to 100).
local opts = { combine = true, zoom = 150, size = 10 }
local function ReadOptions()
    local combine = Prefs.GetOption('reforged_reclaim_combine')
    local zoom = tonumber(Prefs.GetOption('reforged_reclaim_combine_zoom')) or 150
    local size = tonumber(Prefs.GetOption('reforged_reclaim_size')) or 10
    local now = { combine = combine ~= 0 and combine ~= false, zoom = math.max(150, math.min(600, zoom)),
                  size = math.max(0, math.min(100, size)) }
    local changed = now.combine ~= opts.combine or now.zoom ~= opts.zoom or now.size ~= opts.size
    opts = now
    return changed
end

-- [ui3] A label's colour, "ffRRGGBB": its mass along the way from green to red-orange, quickly through the small amounts
-- (as the square of the mass, up to 95) and slowly through the big ones (as its logarithm, up to 30,000); deeper when one
-- piece makes up most of it (`whole`: the biggest piece's share of the label, 0 to 1).
local LogTop = math.log(30000 / 95)
function ColorOf(m, whole)
    local t
    if m <= 95 then t = 0.15 * (m / 95) * (m / 95) else t = math.min(1, 0.15 + 0.85 * math.log(m / 95) / LogTop) end
    local h = (100 - 82 * t) / 60  -- (the hue: 100 degrees a green, 18 a red-orange)
    local sat, val = 0.35 + 0.4 * math.max(0, math.min(1, whole or 1)), 0.95
    local i = math.floor(h)
    local f = h - i
    local p, q, u = val * (1 - sat), val * (1 - sat * f), val * (1 - sat * (1 - f))
    local r, g, b
    if i == 0 then r, g, b = val, u, p else r, g, b = q, val, p end
    return string.format('ff%02x%02x%02x', math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- [ui3] A label's size: LabelSize, and with "size by value" (`by`, 0 to 100) the square root of its mass beyond 10's
-- times by/100 more, at most LargestSize (at 10: 15 points at 1,000 mass, 22 at 10,000).
function SizeOf(m, by)
    if not (by and by > 0) then return LabelSize end
    local grow = (by / 100) * (math.sqrt(math.max(m, 10)) - math.sqrt(10))
    return math.min(LargestSize, math.floor(LabelSize + grow + 0.5))
end

-- [ui3] The camera's zoom (how far out it is), for when combining starts.
local function Zoom()
    local ok, z = pcall(function() return GetCamera('WorldCamera'):GetZoom() end)
    return ok and type(z) == 'number' and z or 0
end

-- The part of the map in view (the world under the view's edges, kept to the map), widened by a cell; and the outline
-- of the ground in view (under the view's corners: four points, or nil when a corner shows the sky), for Inside.
local function ViewArea(view, w, h)
    local size = SessionGetScenarioInfo().size or { 1024, 1024 }
    local x0, z0, x1, z1 = 1e9, 1e9, -1e9, -1e9
    local corners, sky = {}, false
    for i, p in { { 0, 0 }, { w, 0 }, { w, h }, { 0, h }, { w / 2, 0 }, { w / 2, h }, { 0, h / 2 }, { w, h / 2 } } do
        local at = UnProject(view, p)
        if at and at[1] == at[1] and at[3] == at[3] then
            x0, x1 = math.min(x0, at[1]), math.max(x1, at[1])
            z0, z1 = math.min(z0, at[3]), math.max(z1, at[3])
            if i <= 4 then corners[i] = { at[1], at[3] } end
        elseif i <= 4 then
            sky = true
        end
    end
    x0, z0 = math.max(x0 - CellSize, -CellSize), math.max(z0 - CellSize, -CellSize)
    x1, z1 = math.min(x1 + CellSize, size[1] + CellSize), math.min(z1 + CellSize, size[2] + CellSize)
    if x1 < x0 or z1 < z0 then return nil end
    if sky then corners = nil end
    return x0, z0, x1, z1, corners
end

-- Whether a point of the map lies within `d` of the outline of the ground in view (always, without an outline): its
-- distance inside each of the outline's four sides, taken the same way round as the outline goes.
local function Inside(outline, x, z, d)
    if not outline then return true end
    local area = 0
    for i = 1, 4 do
        local a, b = outline[i], outline[math.mod(i, 4) + 1]
        area = area + a[1] * b[2] - b[1] * a[2]
    end
    local turn = area >= 0 and 1 or -1
    for i = 1, 4 do
        local a, b = outline[i], outline[math.mod(i, 4) + 1]
        local ex, ez = b[1] - a[1], b[2] - a[2]
        local len = math.sqrt(ex * ex + ez * ez)
        if len > 0 and turn * (ex * (z - a[2]) - ez * (x - a[1])) / len < -d then return false end
    end
    return true
end

-- [ui3] Every prop its own label (closer in than the zoom combining starts from, or combining off): the biggest `cap`
-- props of MinLabel or more in the ground in view, from the cells whose biggest prop is one (a cell of trees alone is
-- passed by). While more than twice `cap` are found, they are cut to the biggest `cap` and the least of those becomes
-- the bar for the rest.
local function Singles(x0, z0, x1, z1, outline, cap)
    local list, n, bar = {}, 0, MinLabel
    local cx0, cx1 = math.floor(x0 / CellSize), math.floor(x1 / CellSize)
    local cz0, cz1 = math.floor(z0 / CellSize), math.floor(z1 / CellSize)
    local function ByMass(p, q) return p[1] > q[1] end
    local function Look(c, cx, cz)
        if Big(c) < bar or not Inside(outline, (cx + 0.5) * CellSize, (cz + 0.5) * CellSize, CellSize) then return end
        for _, e in c.at do
            if e[1] >= bar and Inside(outline, e[2], e[4], 4) then
                n = n + 1
                list[n] = { e[1], e[2], e[3], e[4] }
            end
        end
        if n > cap * 2 then
            table.sort(list, ByMass)
            local kept = {}
            for i = 1, cap do kept[i] = list[i] end
            list, n, bar = kept, cap, kept[cap][1]
        end
    end
    if (cx1 - cx0 + 1) * (cz1 - cz0 + 1) <= 4096 then
        for cz = cz0, cz1 do
            for cx = cx0, cx1 do
                local c = cells[Key(cx, cz)]
                if c then Look(c, cx, cz) end
            end
        end
    else  -- (a big part of a big map in view: the cells there are, not every place one could be)
        for k, c in cells do
            local cx = math.floor(k / 1024) - 256
            local cz = k - (cx + 256) * 1024 - 256
            if cx >= cx0 and cx <= cx1 and cz >= cz0 and cz <= cz1 then Look(c, cx, cz) end
        end
    end
    table.sort(list, ByMass)
    local out = {}
    for i = 1, math.min(n, cap) do out[i] = list[i] end
    return out
end

-- Which props share which label: the sums in view (the props, parts of cells, or a grid's squares, as many as fit in
-- MergePixels on the screen at the view's middle, and no more than MostSums of them), the biggest first, each joining
-- the label within MergePixels of it on the screen or getting its own. ([ui3] Only once the camera is farther out than
-- the Options' zoom, with combining on; else Singles.)
local function Work(view, moving)
    shown = {}
    local w, h = view.Width(), view.Height()
    if not (w > 0 and h > 0) then return end
    local x0, z0, x1, z1, outline = ViewArea(view, w, h)
    if not x0 then return end
    workedArea = { x0, z0, x1, z1 }
    local cap = engine and MostLabels or MaxLabels
    if moving then cap = math.min(cap, MovingLabels) end  -- ([ui3] the camera moving: the biggest 150)
    local zoom = Zoom()
    stats.zoom, stats.cap = zoom, cap
    stats.merging = opts.combine and zoom > opts.zoom
    if not stats.merging then
        stats.level = 'singles'
        shown = Singles(x0, z0, x1, z1, outline, cap)
        -- (the ground at the view's middle, which CameraMoved watches: without it the camera would seem to move always)
        local mid = UnProject(view, { w / 2, h / 2 })
        if mid and mid[1] == mid[1] and mid[3] == mid[3] then workedMid = { mid[1], mid[2], mid[3] } end
        stats.sums = table.getn(shown)
        if not engine then  -- (the MAUI labels are laid where the view puts them now)
            for _, s in shown do
                local p = view:Project({ s[2], s[3], s[4] })
                s.sx, s.sy = p.x, p.y
            end
        end
        return
    end
    -- a cell's size on the screen, at the view's middle (the larger of its two sides)
    local mid = UnProject(view, { w / 2, h / 2 })
    if not (mid and mid[1] == mid[1] and mid[3] == mid[3]) then return end
    workedMid = { mid[1], mid[2], mid[3] }
    local a = view:Project({ mid[1], mid[2], mid[3] })
    local b = view:Project({ mid[1] + CellSize, mid[2], mid[3] })
    local c = view:Project({ mid[1], mid[2], mid[3] + CellSize })
    local px = math.max(math.sqrt((b.x - a.x) * (b.x - a.x) + (b.y - a.y) * (b.y - a.y)),
        math.sqrt((c.x - a.x) * (c.x - a.x) + (c.y - a.y) * (c.y - a.y)))
    local list, n = {}, 0
    local function Add(m, x, y, z)
        if m and m > 0 then
            n = n + 1
            list[n] = { m, x, y, z }
        end
    end
    local cx0, cx1 = math.floor(x0 / CellSize), math.floor(x1 / CellSize)
    local cz0, cz1 = math.floor(z0 / CellSize), math.floor(z1 / CellSize)
    local lv  -- the grid's level the sums are taken at; nil: closer (the props, or parts of cells)
    if px >= MergePixels * 2 and (cx1 - cx0 + 1) * (cz1 - cz0 + 1) <= 4096 then
        local inView, inProps = {}, 0
        for cz = cz0, cz1 do
            for cx = cx0, cx1 do
                local cell = cells[Key(cx, cz)]
                if cell and Inside(outline, (cx + 0.5) * CellSize, (cz + 0.5) * CellSize, CellSize) then
                    table.insert(inView, cell)
                    inProps = inProps + cell.n
                end
            end
        end
        if inProps <= MostSums then  -- every prop its own sum
            stats.level = 'props'
            for _, cell in inView do
                for _, e in cell.at do Add(e[1], e[2], e[3], e[4]) end
            end
        else  -- the cells' parts: the finest of which no more than MostSums are in view
            local part
            for _, u in { 2, 4, 8 } do
                if not part and px * u / CellSize >= MergePixels then
                    local per, most = (CellSize / u) * (CellSize / u), 0
                    for _, cell in inView do most = most + math.min(cell.n, per) end
                    if most <= MostSums then part = u end
                end
            end
            if part then
                stats.level = 'parts of ' .. part
                for _, cell in inView do
                    for _, s in Parts(cell, part) do Add(s[1], s[2], s[3], s[4]) end
                end
            else
                lv = 0
            end
        end
    else
        lv = 0
        while lv < Levels and px * Across[lv] / CellSize < MergePixels do lv = lv + 1 end
    end
    if lv then
        Forget()
        while true do
            local s = Across[lv]
            local ix0, ix1, iz0, iz1 = math.floor(x0 / s), math.floor(x1 / s), math.floor(z0 / s), math.floor(z1 / s)
            if (ix1 - ix0 + 1) * (iz1 - iz0 + 1) <= 6000 or lv == Levels then
                list, n = {}, 0
                for iz = iz0, iz1 do
                    for ix = ix0, ix1 do
                        if Inside(outline, (ix + 0.5) * s, (iz + 0.5) * s, s) then Add(Sum(lv, ix, iz)) end
                    end
                end
                if n <= MostSums or lv == Levels then break end
            end
            lv = lv + 1
        end
        stats.level = 'grid of ' .. Across[lv]
    end
    stats.sums = n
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
            elseif table.getn(shown) < cap then
                local o = { s[1], s[2], s[3], s[4], sx = p.x, sy = p.y, seed = s[1] }  -- ([ui3] seed: its biggest part)
                table.insert(shown, o)
                local key = BucketKey(bx, by)
                buckets[key] = buckets[key] or {}
                table.insert(buckets[key], o)
            end
        end
    end
    -- (the groups that only reached MinLabel together are kept; those below it go; the biggest first again, as the
    -- smaller ones joined them)
    local kept = {}
    for _, o in shown do
        if o[1] >= MinLabel then table.insert(kept, o) end
    end
    table.sort(kept, function(p, q) return p[1] > q[1] end)
    shown = kept
end

-- The camera as the view shows it: three points of the ground about its middle where they are on the screen, and the
-- view's place. True when it differs from the frame before's.
local function CameraMoved(view)
    local m = workedMid
    if not m then return true end
    local p = view:Project({ m[1], m[2], m[3] })
    local q = view:Project({ m[1] + 64, m[2], m[3] })
    local r = view:Project({ m[1], m[2], m[3] + 64 })
    local k = cameraKey
    local now = { p.x, p.y, q.x, q.y, r.x, r.y, view.Left(), view.Top(), view.Width(), view.Height() }
    local moved = false
    for i = 1, 10 do
        if now[i] ~= k[i] then moved = true break end
    end
    cameraKey = now
    return moved
end

-- The labels where the sums are on the screen (`again`: asked of the view anew, the camera having moved). With the
-- engine's labels the sums are handed to the view, which draws them where they are each frame.
local laidCount = 0  -- [ui3] how many the view was handed (the biggest last: drawn on top)
local function Whole(s) return s.seed and s[1] > 0 and s.seed / s[1] or 1 end
local function Lay(view, again)
    if engine then
        if again then return end
        stats.lays = stats.lays + 1
        local list, n = {}, table.getn(shown)
        for j = 1, n do
            local s = shown[n - j + 1]
            list[j] = { s[2], s[3], s[4], MassText(s[1]), ColorOf(s[1], Whole(s)), SizeOf(s[1], opts.size) }
        end
        laidCount = n
        view:SetWorldLabels(list, FontName(), LabelSize, TextColor, BackColor)
        return
    end
    stats.lays = stats.lays + 1
    local left, top, w, h = view.Left(), view.Top(), view.Width(), view.Height()
    local n = table.getn(shown)
    for i = 1, n do
        local s = shown[i]
        local l = Label(i)
        if again then
            local p = view:Project({ s[2], s[3], s[4] })
            s.sx, s.sy = p.x, p.y
        end
        local x, y = s.sx, s.sy
        if x >= 0 and x <= w and y >= 0 and y <= h then
            local color, size = ColorOf(s[1], Whole(s)), SizeOf(s[1], opts.size)  -- ([ui3])
            if l.mass ~= s[1] or l.color ~= color or l.size ~= size then
                l.mass, l.color = s[1], color
                l.text:SetText(MassText(s[1]))
                l.text:SetColor(color)
                if l.size ~= size then
                    l.size = size
                    l.text:SetFont(UIUtil.bodyFont, size)
                end
                l.w, l.h = l.text.Width() + 8, l.text.Height() + 2
                l.x = nil
            end
            -- (on whole pixels: crisp, and a label that moved less than one is not moved at all)
            local bx, by = math.floor(left + x - l.w / 2 + 0.5), math.floor(top + y - l.h / 2 + 0.5)
            if bx ~= l.x or by ~= l.y then
                l.x, l.y = bx, by
                l.bg.Left:Set(bx)
                l.bg.Top:Set(by)
                l.bg.Right:Set(bx + l.w)
                l.bg.Bottom:Set(by + l.h)
                l.text.Left:Set(bx + 4)
                l.text.Top:Set(by + 1)
            end
            if not l.on then
                l.on = true
                l.bg:Show()
            end
        elseif l.on then
            l.on = false
            l.bg:Hide()
        end
    end
    for i = n + 1, table.getn(labels) do
        local l = labels[i]
        if l.on then
            l.on = false
            l.bg:Hide()
        end
    end
end

-- Every frame while shown: worked out again when the camera has stopped after moving (and while it moves, every
-- Moving seconds) or when props in the part of the map looked at changed (every PropsChanged seconds at most); the
-- labels moved only when the camera has.
local function Frame()
    local view = layerView
    if not (showing and view) then return end
    local now = GetSystemTimeSeconds()
    local moved = CameraMoved(view)
    if moved then movedSince = true end
    if fresh or (movedSince and (not moved or now - workedAt >= Moving)) or (propsStale and now - workedAt >= PropsChanged)
        or (cappedMoving and not moved) then
        fresh, movedSince, propsStale, cappedMoving = false, false, false, moved
        local t0 = GetSystemTimeSeconds()
        local ok, why = pcall(Work, view, moved)
        if not ok then
            WARN("Reforged reclaim labels: " .. tostring(why))
            shown = {}
        end
        workedAt = now
        CameraMoved(view)  -- (the camera's points anew: Work moved them to the view's middle now)
        Lay(view, false)
        local spent = GetSystemTimeSeconds() - t0
        stats.works, stats.workSeconds, stats.lastWork = stats.works + 1, stats.workSeconds + spent, spent
    elseif moved and not engine then
        local t0 = GetSystemTimeSeconds()
        Lay(view, true)
        stats.moveSeconds, stats.moves = stats.moveSeconds + GetSystemTimeSeconds() - t0, stats.moves + 1
    end
end

local function MakeLayer(view)
    if layer then pcall(function() layer:Destroy() end) end
    if engine and layerView then pcall(function() layerView:SetWorldLabels(nil) end) end
    layer, layerView, labels, shown = nil, nil, {}, {}
    engine = view ~= nil and EngineLabels(view)
    if not view then return end
    layer = Group(view)
    LayoutHelpers.FillParent(layer, view)
    layer:DisableHitTest()
    layer.OnFrame = function(self, delta) Frame() end
    layer:Hide()
    layerView = view
end

local function SetShowing(on)
    showing = on
    if not layer then return end
    if on then
        local t0 = GetSystemTimeSeconds()
        fresh = true
        layer:Show()
        for _, l in labels do l.on = true end  -- (a group shown shows all it holds: those not wanted are hidden by Lay)
        layer:SetNeedsFrameUpdate(true)
        Frame()
        stats.lastShow = GetSystemTimeSeconds() - t0
    else
        layer:SetNeedsFrameUpdate(false)
        layer:Hide()
        for _, l in labels do l.on = false end
        if engine and layerView then pcall(function() layerView:SetWorldLabels(nil) end) end
    end
end

-- The keys looked at, and the layer kept on the game's world view (made anew with a new view: a new game). While the
-- labels are not shown, a few are made ahead each time, so that none need making when the keys go down.
local watchGeneration, lastLook, lastOptions = 0, -100, -100
local function Watch(generation)
    while generation == watchGeneration do
        lastLook = GetSystemTimeSeconds()
        if lastLook - lastOptions >= 0.5 then  -- ([ui3] the Options' rows: changed, worked out again)
            lastOptions = lastLook
            if ReadOptions() then fresh = true end
        end
        local view = TheView()
        if view ~= layerView then
            -- (TODO 267: a view that is gone, as with the split screen, took the layer in it along: nothing left to hide)
            if layer and IsDestroyed(layer) then layer = nil end
            SetShowing(false)
            MakeLayer(view)
        end
        local want = layer ~= nil and (always or (IsKeyDown('SHIFT') and IsKeyDown('CONTROL'))) and true or false
        if want ~= showing then SetShowing(want) end
        if layer and not showing and not engine then
            local made = table.getn(labels)
            for i = made + 1, math.min(MaxLabels, made + MakeAhead) do Label(i) end
        end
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
-- [ui3] the Options' rows as last read, and reading them now (for the tests)
function OptionsNow() ReadOptions() fresh = true return opts end
-- how often the labels were worked out and laid, and what the last working-out took (for the tests)
function Stats() return stats end
function LabelsMade() return table.getn(labels) end
-- the labels on the screen now: { text, x, y (its middle, in the screen's pixels), mass, at = { x, y, z } } each
function Laid()
    local out = {}
    if engine then
        local ok, drawn = pcall(function() return layerView:WorldLabelsDrawn() end)
        if showing and ok and drawn then
            for _, d in drawn do
                local s = shown[laidCount - d.i + 1]  -- ([ui3] handed over the biggest last)
                if s then
                    table.insert(out, { text = d.text, x = d.x, y = d.y, mass = s[1], at = { s[2], s[3], s[4] },
                        color = ColorOf(s[1], Whole(s)), size = SizeOf(s[1], opts.size), h = d.y1 - d.y0, w = d.x1 - d.x0 })
                end
            end
        end
        return out
    end
    for i, l in labels do
        local s = shown[i]
        if l.on and s and l.x then
            table.insert(out, { text = l.text:GetText(), x = l.x + l.w / 2, y = l.y + l.h / 2, mass = s[1], at = { s[2], s[3], s[4] } })
        end
    end
    return out
end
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
