-- Reforged AI: what an army knows of the enemy, kept as a map (ours, 2026-12-01; requested: choices scored against a
-- threat map). Written for this project; nothing of it comes from another AI.
--
-- It plays fair: it is made only of the enemy units the engine hands the brain, and the engine hands a brain only the
-- units it holds intel of (sim/ai_brain.cpp UnitsAroundPoint: its own, or ones it holds a blip of). What was seen is
-- remembered where it was seen: a building until one of ours stands there again and it is not there; a moving unit
-- the same, and its weight halves every half minute unseen, and it is forgotten after a minute and a half.
--
-- The map is cells of 32. Each cell holds, as the mass the units there cost times their health left:
--   land   what fights on the ground: mobile land and naval units but engineers, and commanders
--   guns   ground defences (point defence and artillery buildings)
--   aa     whatever shoots at aircraft
--   air    their aircraft (fighters, bombers, gunships; not scouts nor transports)
--   eco    what their economy is: engineers, extractors, power, factories, fabricators (as targets: an engineer counts
--          150, an extractor 100 and up)
-- Every list it goes through is an array in a fixed order (entity ids), so every player's simulation and every replay
-- make the same map.

local kCell = 32
local kHalfLife = 300      -- ticks: a moving unit unseen weighs half after this
local kForget = 900        -- ticks: a moving unit unseen this long is forgotten
local kLookRadius = 22     -- one of ours this near where something was seen, and it isn't seen: it is not there

local function Cats()
    local none = categories.ALLUNITS - categories.ALLUNITS
    local c = setmetatable({}, { __index = function(_, name) return categories[name] or none end })
    return {
        all = c.ALLUNITS - c.WALL,
        land = (c.MOBILE * (c.LAND + c.NAVAL) - c.ENGINEER) + c.COMMAND,
        guns = c.STRUCTURE * c.DEFENSE * (c.DIRECTFIRE + c.INDIRECTFIRE),
        aa = c.ANTIAIR - c.WALL,
        -- (round 4: armed transports count, the UEF's tier-2 gunship among them; unarmed aircraft are left out in Classify)
        air = c.MOBILE * c.AIR - c.SCOUT - c.POD,
        engineer = c.MOBILE * c.ENGINEER - c.COMMAND,
        eco = c.STRUCTURE * (c.MASSEXTRACTION + c.ENERGYPRODUCTION + c.FACTORY + c.MASSFABRICATION),
        mex = c.STRUCTURE * c.MASSEXTRACTION,
        mobile = c.MOBILE,
        command = c.COMMAND,
    }
end

local function Mass(u)
    local bp = u:GetBlueprint()
    return (bp and bp.Economy and bp.Economy.BuildCostMass) or 0
end

-- what a unit is, read once when it is first seen
local function Classify(T, u)
    local C = T.cats
    local m = { unit = u, mobile = EntityCategoryContains(C.mobile, u) }
    local mass = math.max(10, Mass(u))
    if EntityCategoryContains(C.command, u) then
        mass = 2000
        m.command = true
    end
    if EntityCategoryContains(C.land, u) then m.land = mass end
    if EntityCategoryContains(C.guns, u) then m.guns = mass end
    if EntityCategoryContains(C.aa, u) then m.aa = mass end
    if EntityCategoryContains(C.air, u) then
        local bp = u:GetBlueprint()
        if bp and bp.Weapon and bp.Weapon[1] then m.air = mass end
    end
    if EntityCategoryContains(C.engineer, u) then m.eco = 150
    elseif EntityCategoryContains(C.mex, u) then m.eco = math.max(100, mass)
    elseif EntityCategoryContains(C.eco, u) then m.eco = math.max(50, mass * 0.5) end
    -- (round 2: what the type does, read off its blueprint when it is first seen, for the battle predictor; the
    -- unit itself is not read again while unseen: its health is the share last seen)
    if T.statsFn then m.stats = T.statsFn(u) end
    m.naval = EntityCategoryContains(categories.NAVAL, u) or nil
    -- (round 6 step A: its type, and whether it is a scout, for the extractor builders' danger)
    m.uid = u:GetUnitId()
    m.scout = EntityCategoryContains(categories.SCOUT, u) or nil
    -- (bp19: what can hit a submarine: a weapon, not a countermeasure, whose targets include the sub layer)
    do
        local bp = u:GetBlueprint()
        for _, wp in ((bp and bp.Weapon) or {}) do
            if wp.RangeCategory ~= 'UWRC_Countermeasure' and (wp.Damage or 0) > 0 then
                for _, v in (wp.FireTargetLayerCapsTable or {}) do
                    if type(v) == 'string' and string.find(v, 'Sub', 1, true) then m.antiSub = mass end
                end
            end
        end
    end
    m.id = u:GetEntityId()
    m.army = u:GetArmy()
    return m
end

function New(brain, mapW, mapH)
    local T = {
        brain = brain, cats = Cats(), cell = kCell,
        fast = rawget(_G, 'ReforgedFast'),   -- (Sum and Along in C++, sim/reforged_ai.cpp, the same arithmetic; nil: the Lua below)
        nx = math.ceil(mapW / kCell), nz = math.ceil(mapH / kCell),
        cx = mapW / 2, cz = mapH / 2, radius = math.sqrt(mapW * mapW + mapH * mapH) / 2 + 16,
        mem = {}, order = {}, tick = -1,
        land = {}, guns = {}, aa = {}, air = {}, eco = {},
        hot = {},   -- the cells with anything in them, in index order
        seen = 0, remembered = 0,
    }
    return T
end

local function Index(T, x, z)
    local i = math.floor(x / kCell)
    local k = math.floor(z / kCell)
    if i < 0 then i = 0 elseif i >= T.nx then i = T.nx - 1 end
    if k < 0 then k = 0 elseif k >= T.nz then k = T.nz - 1 end
    return i * T.nz + k + 1, i, k
end

-- (round 2) the cell of a place, for command.lua's enemy groups
function CellIndex(T, x, z) return Index(T, x, z) end

-- (r22Dead, 2026-12-29) an army is out, as everyone is told, and the rule of who gets its units was in the lobby for all to read.
-- Nobody gets them: what is remembered of it goes (its launchers and guns stayed on the map to the end of the game, for the
-- commander's place, the siege and the forecast). An ally of it gets them ('allies' all, 'partial' the buildings): the same units
-- stand where they stood and are remembered as that ally's, a moving one until it was not seen for kForget as ever. The engine
-- makes a new unit of each, with a new id: the first of the kind that comes in sight (a building: at the place) takes the
-- remembered one's place. (All of it went at first: in xa_g1t 149 units went over at 36:35, and army 4's count of what
-- they had fell from 14,918 to nothing while the units were still there.)
-- T.fell[i]: false, its army is gone; else the ally who has it
local function Key(m)
    if m.mobile then return m.uid end
    return m.uid .. ':' .. math.floor(m.x) .. ':' .. math.floor(m.z)
end

local function Falls(T)
    T.fell = T.fell or {}
    for i, b in ipairs(ArmyBrains) do
        if T.fell[i] == nil and b:IsDefeated() then
            local opt = ScenarioInfo.Options or {}
            local rule = opt.ReforgedMode ~= 'vanilla' and not b.ReforgedRecalled and opt.ReforgedShare
            local heir
            if rule == 'allies' or rule == 'partial' then
                for k, o in ipairs(ArmyBrains) do
                    if k ~= i and IsAlly(i, k) and not ArmyIsCivilian(k) and not o:IsDefeated() then heir = k break end
                end
            end
            T.fell[i] = heir and rule == 'allies' and heir or false
            local list = {}
            for n, id in T.order do
                local m = T.mem[id]
                if m.army == i then
                    if heir and (rule == 'allies' or not m.mobile or m.eco) and not m.command then
                        m.army = heir
                        table.insert(list, { id = id, n = n, tick = m.tick })
                    else m.lost = true end
                end
            end
            table.sort(list, function(a, c)
                if a.tick ~= c.tick then return a.tick > c.tick end
                return a.n < c.n
            end)
            T.passed = T.passed or {}
            for _, it in list do
                local key = Key(T.mem[it.id])
                T.passed[key] = T.passed[key] or {}
                table.insert(T.passed[key], it.id)
            end
        end
    end
end

-- a unit seen for the first time: is it one of those handed over? Then the remembered one goes
local function Passed(T, m)
    local key = Key(m)
    local list = T.passed[key]
    if not list then return end
    local k = 1
    while list[k] do
        local o = T.mem[list[k]]
        local his = o and not o.lost and (o.army == m.army or IsAlly(o.army, m.army))
        if his then o.lost = true end
        -- (one already forgotten goes from the list too)
        if his or not o or o.lost then table.remove(list, k) else k = k + 1 end
        if his then break end
    end
    if not list[1] then T.passed[key] = nil end
end

function Update(T)
    local tick = GetGameTick()
    T.tick = tick
    local brain = T.brain
    local seen = brain:GetUnitsAroundPoint(T.cats.all, { T.cx, 0, T.cz }, T.radius, 'Enemy') or {}
    local now = {}
    if T.forget then Falls(T) end
    for _, u in seen do
        if not u.Dead and not u:BeenDestroyed() then
            local id = u:GetEntityId()
            now[id] = true
            local m = T.mem[id]
            if not m then
                m = Classify(T, u)
                T.mem[id] = m
                table.insert(T.order, id)
            end
            local x, _, z = u:GetPositionXYZ()
            -- (round 4: when it last moved, for the volley at a commander standing still)
            if (not m.x) or math.abs(m.x - x) + math.abs(m.z - z) > 3 then m.moved = tick end
            m.x, m.z = x, z
            if T.passed and not m.tick then Passed(T, m) end
            m.hp = u:GetHealth() / math.max(1, u:GetMaxHealth())
            m.tick = tick
        end
    end
    -- forget what is no longer there: looked at and gone, or a moving unit long unseen
    local kept = {}
    for _, id in T.order do
        local m = T.mem[id]
        local drop = false
        if not now[id] then
            if m.lost then
                drop = true
            elseif m.mobile and tick - m.tick > kForget then
                drop = true
            elseif (brain:GetNumUnitsAroundPoint(categories.ALLUNITS - categories.WALL, { m.x, 0, m.z }, kLookRadius, 'Ally') or 0) > 0 then
                drop = true
            end
        end
        if drop then T.mem[id] = nil else table.insert(kept, id) end
    end
    T.order = kept
    -- the cells
    local land, guns, aa, air, eco = {}, {}, {}, {}, {}
    local hot, mark = {}, {}
    local n = 0
    for _, id in T.order do
        local m = T.mem[id]
        local w = m.hp or 1
        if m.mobile and m.tick < tick then w = w * math.pow(0.5, (tick - m.tick) / kHalfLife) end
        local i = Index(T, m.x, m.z)
        if m.land then land[i] = (land[i] or 0) + m.land * w end
        if m.guns then guns[i] = (guns[i] or 0) + m.guns * w end
        if m.aa then aa[i] = (aa[i] or 0) + m.aa * w end
        if m.air then air[i] = (air[i] or 0) + m.air * w end
        if m.eco then eco[i] = (eco[i] or 0) + m.eco * w end
        if not mark[i] then mark[i] = true table.insert(hot, i) end
        if m.tick == tick then n = n + 1 end
    end
    table.sort(hot)
    T.land, T.guns, T.aa, T.air, T.eco, T.hot = land, guns, aa, air, eco, hot
    T.seen, T.remembered = n, table.getn(T.order)
end

-- the centre of cell i
function CellCentre(T, i)
    local k = math.mod(i - 1, T.nz)
    local c = (i - 1 - k) / T.nz
    return (c + 0.5) * kCell, (k + 0.5) * kCell
end

-- the sum of a layer ("land", "guns", ... or a list of them) over the cells whose centre lies within r of (x, z)
function Sum(T, layers, x, z, r)
    if T.fast then return T.fast.ThreatSum(T, layers, x, z, r) end
    if type(layers) == 'string' then layers = { layers } end
    local s = 0
    local reach = r + kCell * 0.5
    local i0, i1 = math.max(0, math.floor((x - reach) / kCell)), math.min(T.nx - 1, math.floor((x + reach) / kCell))
    local k0, k1 = math.max(0, math.floor((z - reach) / kCell)), math.min(T.nz - 1, math.floor((z + reach) / kCell))
    for i = i0, i1 do
        for k = k0, k1 do
            local px, pz = (i + 0.5) * kCell, (k + 0.5) * kCell
            local dx, dz = px - x, pz - z
            if dx * dx + dz * dz <= reach * reach then
                local idx = i * T.nz + k + 1
                for _, l in layers do s = s + (T[l][idx] or 0) end
            end
        end
    end
    return s
end

-- the most of a layer met on the way from (x0, z0) to (x1, z1), looked at every cell's length within r of the line
function Along(T, layers, x0, z0, x1, z1, r)
    if T.fast then return T.fast.ThreatAlong(T, layers, x0, z0, x1, z1, r) end
    local dx, dz = x1 - x0, z1 - z0
    local d = math.sqrt(dx * dx + dz * dz)
    local steps = math.max(1, math.ceil(d / kCell))
    local most = 0
    for s = 0, steps do
        local f = s / steps
        local v = Sum(T, layers, x0 + dx * f, z0 + dz * f, r)
        if v > most then most = v end
    end
    return most
end

-- the cells with anything of a layer in them: { {i, x, z, v}, ... } in index order
function Cells(T, layer, least)
    local out = {}
    local g = T[layer]
    for _, i in T.hot do
        local v = g[i]
        if v and v > (least or 0) then
            local x, z = CellCentre(T, i)
            table.insert(out, { i = i, x = x, z = z, v = v })
        end
    end
    return out
end

-- the remembered units of a kind near a place, in id order: { {id, unit, x, z, ...}, ... } (the units' own tables)
function Near(T, field, x, z, r)
    local out = {}
    for _, id in T.order do
        local m = T.mem[id]
        if m[field] then
            local dx, dz = m.x - x, m.z - z
            if dx * dx + dz * dz <= r * r then table.insert(out, m) end
        end
    end
    return out
end
