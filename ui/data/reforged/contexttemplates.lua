-- Reforged's context templates (ours, 2026-12-11; task AQ item 4, built from the plain-words description in
-- the clean-room notes ui-p1.md F-ui-004). With builders selected, one key (Key Bindings: "Cycle the build templates
-- that fit what is under the mouse"; its key is the hotkey presets') steps through ready-made build templates that fit
-- what is under the mouse; each press shows the next one as the game's build preview (a build template on the
-- cursor), a left click places it with the game's own build orders. The list:
--   1. a structure: the one being placed in build mode; if none, the build-menu button under the mouse; if none, the
--      player's own structure under the mouse (then "another of this structure" comes first). Every template below
--      whose trigger fits it follows (placed round it; in build mode or from a button with the structure itself in
--      the middle);
--   2. else the mouse: over a mass deposit the extractor templates, over a hydrocarbon deposit the hydrocarbon plant,
--      elsewhere the defences (the interface cannot tell land from water: both the land and the water ones are
--      offered, the preview shows which can stand).
-- Sorted by a fixed order number; each press the next, round again; "(i/n) Name" in the notice area; the list is
-- made again once build mode ends (a placing click without Shift, a right click, Escape). A template some piece of
-- which the selection cannot build is left out (the extractor in the middle is the best one it can build); every unit
-- is the first selected unit's faction's. While the mouse is over the structure or deposit the template is for, the
-- preview stays on it, so a click anywhere on it places the ring exactly round it. A Vanilla game has none of this.

local CM = import('/lua/ui/game/commandmode.lua')

local function Vanilla()
    return import('/moho64ui/reforged/mode.lua').Vanilla()
end

-- (for the tests) the last press's notice text (false before the first)
Last = false

-- ---- the pieces and the templates --------------------------------------------------------------------------------

-- each piece as the UEF's unit; the others' by their prefix
local Piece = {
    mex1 = 'ueb1103', mex2 = 'ueb1202', mex3 = 'ueb1302', hydro = 'ueb1102', storage = 'ueb1106', fab = 'ueb1104',
    power1 = 'ueb1101', power3 = 'ueb1301', pd = 'ueb2101', wall = 'ueb5101', aa = 'ueb2104', torpedo = 'ueb2109',
    air3support = 'zeb9602',
}
local Prefix = { UEF = { 'ue', 'ze' }, AEON = { 'ua', 'za' }, CYBRAN = { 'ur', 'zr' }, SERAPHIM = { 'xs', 'zs' } }

local Sides2 = { { -2, 0 }, { 2, 0 }, { 0, -2 }, { 0, 2 } }
local Corners2 = { { -2, -2 }, { 2, -2 }, { -2, 2 }, { 2, 2 } }
local Outer4 = { { -4, 0 }, { 4, 0 }, { 0, -4 }, { 0, 4 } }
local Ring1 = { { -1, -1 }, { 0, -1 }, { 1, -1 }, { -1, 0 }, { 1, 0 }, { -1, 1 }, { 0, 1 }, { 1, 1 } }
local Ring12 = { { -2, -4 }, { 0, -4 }, { 2, -4 }, { -2, 4 }, { 0, 4 }, { 2, 4 }, { -4, -2 }, { -4, 0 }, { -4, 2 }, { 4, -2 }, { 4, 0 }, { 4, 2 } }
local Far8 = { { -8, 0 }, { 8, 0 }, { 0, -8 }, { 0, 8 } }
local Corners8 = { { -8, -8 }, { 8, -8 }, { -8, 8 }, { 8, 8 } }

-- every one of the categories named (up to four) in the set
local function Has(c, a, b, d, e)
    for _, k in { a, b, d, e } do
        if not c[k] then return false end
    end
    return true
end

-- Templates round a structure: when(categories set, id) says whether it fits; ring = { {piece, offsets}, ... }
local OnStructure = {
    { order = 100, name = "Storages", ring = { { 'storage', Sides2 } },
      when = function(c) return Has(c, 'MASSEXTRACTION', 'STRUCTURE') end },
    { order = 101, name = "Storages and fabricators", ring = { { 'storage', Sides2 }, { 'fab', Corners2 }, { 'fab', Outer4 } },
      when = function(c) return Has(c, 'MASSEXTRACTION', 'STRUCTURE') and (c.TECH2 or c.TECH3) end },
    { order = 100, name = "Power generators", ring = { { 'power1', Sides2 } },
      when = function(c) return c.STRUCTURE and (c.RADAR or c.OMNI) end },
    { order = 100, name = "Power generators", ring = { { 'power1', Sides2 } },
      when = function(c) return Has(c, 'STRUCTURE', 'ARTILLERY', 'TECH2') end },
    { order = 100, name = "Power generators", ring = { { 'power1', Sides2 } },
      when = function(c) return Has(c, 'STRUCTURE', 'TACTICALMISSILEPLATFORM', 'TECH2') end },
    { order = 100, name = "Power generators", ring = { { 'power1', Sides2 } },
      when = function(c) return Has(c, 'STRUCTURE', 'ENERGYSTORAGE', 'TECH1') end },
    { order = 100, name = "Power generators", ring = { { 'power1', Ring12 } },
      when = function(c) return Has(c, 'STRUCTURE', 'OPTICS') end },
    { order = 100, name = "Storages", ring = { { 'storage', Ring12 } },
      when = function(c) return Has(c, 'STRUCTURE', 'MASSFABRICATION', 'TECH3') end },
    { order = 100, name = "Power generators", ring = { { 'power3', Far8 } },
      when = function(c, id, bp)
          local size = bp.Footprint and math.max(bp.Footprint.SizeX or 0, bp.Footprint.SizeZ or 0) or 0
          return Has(c, 'STRUCTURE', 'ARTILLERY') and (c.TECH3 or c.EXPERIMENTAL) and id ~= 'xab2307' and size < 20
      end },
    { order = 100, name = "Power generators",
      ring = { { 'power3', { { 9, -1 }, { 1, 9 }, { -9, 1 }, { -1, -9 } } }, { 'power1', { { 6, 4 }, { -4, 6 }, { -6, -4 }, { 4, -6 } } } },
      when = function(c, id) return id == 'xab2307' end },
    { order = 100, name = "Walls", ring = { { 'wall', Ring1 } },
      when = function(c) return Has(c, 'STRUCTURE', 'DIRECTFIRE', 'TECH1') end },
    { order = 100, name = "Air grid", ring = { { 'air3support', Corners8 }, { 'power3', Far8 } },
      when = function(c) return Has(c, 'STRUCTURE', 'FACTORY', 'AIR', 'TECH3') end },
}

-- Templates from the mouse: centre = the middle piece ('mex': the best extractor the selection can build)
local OnMass = {
    { order = 100, name = "Extractor", centre = 'mex' },
    { order = 102, name = "Extractor and storages", centre = 'mex', ring = { { 'storage', Sides2 } } },
    { order = 103, name = "Extractor, storages and fabricators", centre = 'mex', ring = { { 'storage', Sides2 }, { 'fab', Corners2 }, { 'fab', Outer4 } } },
}
local OnHydro = {
    { order = 100, name = "Hydrocarbon", centre = 'hydro' },
}
local OnGround = {
    { order = 10, name = "Point defense", centre = 'pd', ring = { { 'wall', Ring1 } } },
    { order = 10, name = "Torpedo defense", centre = 'torpedo' },
    { order = 11, name = "Anti-air defense", centre = 'aa' },
}

-- ---- helpers ----------------------------------------------------------------------------------------------------

local function Bp(id) return id and __blueprints[id] end

local function Cats(id)
    local set = {}
    for _, c in (Bp(id) and Bp(id).Categories) or {} do set[c] = true end
    return set
end

local function Faction(u)
    for _, f in { 'UEF', 'AEON', 'CYBRAN', 'SERAPHIM' } do
        if u:IsInCategory(f) then return f end
    end
    return 'UEF'
end

local function ForFaction(id, faction)
    local p = Prefix[faction] or Prefix.UEF
    local head = string.sub(id, 1, 2)
    if head == 'ue' then return p[1] .. string.sub(id, 3) end
    if head == 'ze' then return p[2] .. string.sub(id, 3) end
    return id
end

-- the footprint (without one: the unit's size rounded up, as the engine takes it)
local function Size(id)
    local bp = Bp(id) or {}
    local fp = bp.Footprint or {}
    local sx = (fp.SizeX and fp.SizeX > 0) and fp.SizeX or math.max(1, math.ceil(bp.SizeX or 1))
    local sz = (fp.SizeZ and fp.SizeZ > 0) and fp.SizeZ or math.max(1, math.ceil(bp.SizeZ or 1))
    return sx, sz
end

-- the middle of a building of `id` ordered at x, z, on its grid (as the simulation snaps it)
local function Snap(id, x, z)
    local sx, sz = Size(id)
    local function S(v, s)
        local o = v - s * 0.5
        local f = math.floor(o)
        local r = (o - f > 0.5 or (o - f == 0.5 and math.mod(f, 2) ~= 0)) and f + 1 or f
        return r + s * 0.5
    end
    return S(x, sx), S(z, sz)
end

-- ---- the state of a cycle -----------------------------------------------------------------------------------------

-- { list = {entries}, index, cx, cz (the middle the list is for), pin (how near the mouse keeps it on it), shown =
--   {cells} } while our template is in build mode; nil otherwise
local cycle = nil
local restarting = false
local hovered = nil

-- the build-menu button under the mouse (our hook of /lua/ui/game/construction.lua tells)
function Hover(id) hovered = id end

local function Buildable(selection)
    local set = {}
    local ok, _, _, cats = pcall(GetUnitCommandData, selection)
    if ok and cats then
        for _, id in EntityCategoryGetUnitList(cats) or {} do set[id] = true end
    end
    return set
end

-- the pieces of a template entry as { {id, x, z}, ... } (world middles), or nil when the selection cannot build one
local function Pieces(entry, faction, can, cx, cz, centreId)
    local out = {}
    if centreId then
        local x, z = Snap(centreId, cx, cz)
        table.insert(out, { centreId, x, z })
    end
    for _, r in entry.ring or {} do
        local id = ForFaction(Piece[r[1]], faction)
        if not Bp(id) or not can[id] then return nil end
        for _, o in r[2] do
            local x, z = Snap(id, cx + o[1], cz + o[2])
            table.insert(out, { id, x, z })
        end
    end
    if not out[1] then return nil end
    return out
end

-- the best extractor the selection can build, or nil
local function BestExtractor(faction, can)
    for _, k in { 'mex3', 'mex2', 'mex1' } do
        local id = ForFaction(Piece[k], faction)
        if Bp(id) and can[id] then return id end
    end
    return nil
end

-- the template table the engine takes, its pieces placed round the cell of `ax, az`
local function TemplateAt(pieces, ax, az)
    local bx, bz = math.floor(ax) + 0.5, math.floor(az) + 0.5
    local lo, hi = { 10000, 10000 }, { -10000, -10000 }
    local t = { 0, 0 }
    for i, p in pieces do
        local sx, sz = Size(p[1])
        lo[1], hi[1] = math.min(lo[1], p[2] - sx * 0.5), math.max(hi[1], p[2] + sx * 0.5)
        lo[2], hi[2] = math.min(lo[2], p[3] - sz * 0.5), math.max(hi[2], p[3] + sz * 0.5)
        table.insert(t, { p[1], i, p[2] - bx, p[3] - bz })
    end
    t[1], t[2] = hi[1] - lo[1], hi[2] - lo[2]
    return t
end

-- the list for what is under the mouse, the middle it is for and how near the mouse keeps the template on it
local function MakeList(selection)
    local faction = Faction(selection[1])
    local can = Buildable(selection)
    local list = {}
    local function Add(entry, pieces, single)
        table.insert(list, { order = entry.order, name = entry.name, pieces = pieces, single = single, seq = table.getn(list) })
    end
    local mouse = GetMouseWorldPos()
    -- 1. a structure: in build mode, the button under the mouse, the player's own under the mouse
    local mode = CM.GetCommandMode()
    local placing = (mode and mode[1] == 'build' and mode[2] and mode[2].name) or nil
    local structure, standing, sx, sz = nil, nil, nil, nil
    if placing and Bp(placing) then
        structure = placing
        sx, sz = Snap(placing, mouse[1], mouse[3])
    elseif hovered and Bp(hovered) and Cats(hovered).STRUCTURE then
        structure = hovered
        sx, sz = Snap(hovered, mouse[1], mouse[3])
    else
        local info = GetRolloverInfo()
        local u = info and info.userUnit
        if u and not u:IsDead() and u:GetArmy() == GetFocusArmy() and u:IsInCategory('STRUCTURE') then
            standing = u
            structure = u:GetBlueprint().BlueprintId
            local p = u:GetPosition()
            sx, sz = p[1], p[3]
        end
    end
    if structure then
        local c, bp = Cats(structure), Bp(structure)
        if standing and can[structure] then
            table.insert(list, { order = -1, name = "Another " .. LOC(bp.Description or structure), single = structure, seq = -1 })
        end
        for _, entry in OnStructure do
            if entry.when(c, structure, bp) then
                local pieces = Pieces(entry, faction, can, sx, sz, (not standing) and structure or nil)
                if pieces then Add(entry, pieces) end
            end
        end
        local fx, fz = Size(structure)
        table.sort(list, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.seq < b.seq end)
        return list, sx, sz, standing and (math.max(fx, fz) * 0.5 + 0.5) or 0
    end
    -- 2. the mouse: a deposit, or open ground
    local zoom = 0
    pcall(function() zoom = GetCamera('WorldCamera'):GetZoom() end)
    local radius = 2
    if zoom > 200 then radius = 2 * zoom * 0.005 end
    local function Nearest(kind, within)
        local best = nil
        for _, d in GetDepositsAroundPoint(mouse[1], mouse[3], within, kind) or {} do
            if not best or d.Dist < best.Dist then best = d end
        end
        return best
    end
    local mass, hydro = Nearest(1, radius), Nearest(2, radius + 2)
    if mass then
        local cx, cz = (mass.X1 + mass.X2) * 0.5, (mass.Z1 + mass.Z2) * 0.5
        local mex = BestExtractor(faction, can)
        if mex then
            for _, entry in OnMass do
                local pieces = Pieces(entry, faction, can, cx, cz, mex)
                if pieces then Add(entry, pieces, not entry.ring and mex or nil) end
            end
        end
        table.sort(list, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.seq < b.seq end)
        return list, cx, cz, radius
    end
    if hydro then
        local cx, cz = (hydro.X1 + hydro.X2) * 0.5, (hydro.Z1 + hydro.Z2) * 0.5
        local id = ForFaction(Piece.hydro, faction)
        if Bp(id) and can[id] then Add(OnHydro[1], { { id, cx, cz } }, id) end
        return list, cx, cz, radius + 2
    end
    for _, entry in OnGround do
        local id = ForFaction(Piece[entry.centre], faction)
        if Bp(id) and can[id] then
            local cx, cz = Snap(id, mouse[1], mouse[3])
            local pieces = Pieces(entry, faction, can, cx, cz, id)
            if pieces then Add(entry, pieces, not entry.ring and id or nil) end
        end
    end
    table.sort(list, function(a, b) if a.order ~= b.order then return a.order < b.order end return a.seq < b.seq end)
    return list, mouse[1], mouse[3], 0
end

local function Notice(text)
    Last = text
    pcall(function() import('/moho64ui/reforged/hud.lua').Notice(text, 'ffb8e0ff', 3) end)
end

-- the anchor the template is placed round: the mouse while it is near the middle, else the middle itself (the
-- template then follows the mouse as it stands round the middle)
local function Anchor()
    local m = GetMouseWorldPos()
    if cycle.pin > 0 then
        local dx, dz = m[1] - cycle.cx, m[3] - cycle.cz
        if math.abs(dx) <= cycle.pin and math.abs(dz) <= cycle.pin then return m[1], m[3] end
    end
    return cycle.cx, cycle.cz
end

local function Show()
    local e = cycle.list[cycle.index]
    restarting = true
    local ok, why = pcall(function()
        if e.single then
            ClearBuildTemplates()
            CM.StartCommandMode('build', { name = e.single })
            cycle.cell = nil
        else
            CM.StartCommandMode('build', { name = e.pieces[1][1] })
            local ax, az = Anchor()
            SetActiveBuildTemplate(TemplateAt(e.pieces, ax, az))
            cycle.cell = math.floor(ax) .. ',' .. math.floor(az)
        end
    end)
    restarting = false
    if not ok then WARN("Reforged context templates: " .. tostring(why)) end
    Notice(string.format("(%d/%d) %s", cycle.index, table.getn(cycle.list), e.name))
end

-- keeps the template on its structure or deposit while the mouse is over it (four checks a tenth of a second)
local function Keep(my)
    while cycle == my do
        WaitSeconds(0.025)
        if cycle ~= my then return end
        local e = my.list[my.index]
        if e and not e.single then
            local ok, why = pcall(function()
                local ax, az = Anchor()
                local cell = math.floor(ax) .. ',' .. math.floor(az)
                if cell ~= my.cell then
                    my.cell = cell
                    SetActiveBuildTemplate(TemplateAt(e.pieces, ax, az))
                end
            end)
            if not ok then
                WARN("Reforged context templates: keeping the template: " .. tostring(why))
                return
            end
        end
    end
end

-- build mode ended (placed without Shift, right click, Escape, another mode): the list goes
CM.AddEndBehavior(function(mode, data)
    if not restarting then cycle = nil end
end)

-- The key: the next template for what is under the mouse ([Q3-ui2] backwards: the one before, the last at first)
function Cycle(backwards)
    if Vanilla() then return end
    local selection = GetSelectedUnits()
    if not selection or not selection[1] then
        cycle = nil
        Notice("No templates available")
        return
    end
    local mode = CM.GetCommandMode()
    if cycle and mode and mode[1] == 'build' then
        local n = table.getn(cycle.list)
        if backwards then cycle.index = math.mod(cycle.index - 2 + n, n) + 1 else cycle.index = math.mod(cycle.index, n) + 1 end
        Show()
        return
    end
    local list, cx, cz, pin = MakeList(selection)
    if not list[1] then
        cycle = nil
        Notice("No templates available")
        return
    end
    local my = { list = list, index = backwards and table.getn(list) or 1, cx = cx, cz = cz, pin = pin }
    cycle = my
    Show()
    ForkThread(Keep, my)
end

-- (for the tests) the cycle: { n, index, name, cx, cz } or nil
function State()
    if not cycle then return nil end
    local e = cycle.list[cycle.index]
    return { n = table.getn(cycle.list), index = cycle.index, name = e and e.name, cx = cycle.cx, cz = cycle.cz, pieces = e and e.pieces, single = e and e.single }
end

-- (for the tests) the middle of a building of `id` ordered at x, z, as the simulation snaps it
function SnapFor(id, x, z) return Snap(id, x, z) end
