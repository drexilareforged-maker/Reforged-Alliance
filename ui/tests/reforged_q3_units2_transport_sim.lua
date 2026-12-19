-- TEST ONLY (builder units2, 2026-12-19): PR-85, "transports cannot drop all of their units". Appended after
-- reforged_q3_kit_sim.lua by the test runner (-SimTest). Each faction's tier 1 and tier 2 air transport is filled to its
-- small-unit capacity with that faction's tier 1 land units (made, told to board), then given a ground unload order
-- (IssueTransportUnload): (1) on open flat land, (2) among buildings (a ring of power generators round the spot, 4 apart
-- from it), (3) on the steepest slope found near the base. After the order is done and 6 s more the units still inside are
-- counted. A pass = nothing left inside (the original game's engine rule: cargo stays only where its footprint does not
-- fit under the transport, see work/handoff/nukes.md). Also the unload with the transport told to land first is not used.
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

local Factions = {
    uef = { t1 = 'uea0107', t2 = 'uea0104', small = 'uel0201', med = 'uel0202', big = 'uel0303' },
    aeon = { t1 = 'uaa0107', t2 = 'uaa0104', small = 'ual0201', med = 'ual0202', big = 'ual0303' },
    cybran = { t1 = 'ura0107', t2 = 'ura0104', small = 'url0107', med = 'url0202', big = 'url0303' },
    seraphim = { t1 = 'xsa0107', t2 = 'xsa0104', small = 'xsl0201', med = 'xsl0202', big = 'xsl0303' },
}

local function Flat(T, x, z) return GetTerrainHeight(T.origin[1] + x, T.origin[3] + z) end

-- the steepest place in a ring of candidate spots round the base (height range within 12 of the spot), on land
local function Steepest(T)
    local best, bx, bz = 0, nil, nil
    for dx = -150, 150, 10 do
        for dz = -150, 150, 10 do
            local x, z = T.origin[1] + dx, T.origin[3] + dz
            if x > 20 and z > 20 and math.abs(dx) + math.abs(dz) > 60 and GetSurfaceHeight(x, z) <= GetTerrainHeight(x, z) + 0.1 then
                local hi, lo = -1e9, 1e9
                local water = false
                for ax = -10, 10, 5 do
                    for az = -10, 10, 5 do
                        local h = GetTerrainHeight(x + ax, z + az)
                        if GetSurfaceHeight(x + ax, z + az) > h + 0.1 then water = true end
                        if h > hi then hi = h end
                        if h < lo then lo = h end
                    end
                end
                if not water and hi - lo > best and hi - lo < 14 then best, bx, bz = hi - lo, dx, dz end
            end
        end
    end
    return bx, bz, best
end

local function Case(T, fac, tier, where, tx, tz)
    local F = Factions[fac]
    local id = F[tier]
    local bp = __blueprints[id]
    if not bp then T.note('no blueprint ' .. id) return end
    local cap = (bp.Transport and bp.Transport.Class1Capacity) or 6
    local brain = ArmyBrains[T.army]
    local name = string.format('%s %s (%s) %s', fac, tier, id, where)
    -- the transport at a spot on flat ground (the base's own side), its cargo beside it
    local bx, bz = -60, 40
    local tr = T.spawn(id, bx, bz)
    local riders = {}
    for i = 1, cap do
        local u = T.spawn(F.small, bx + 8 + math.mod(i, 3) * 4, bz - 8 + math.floor(i / 3) * 4)
        if u then table.insert(riders, u) end
    end
    WaitSeconds(2)
    IssueTransportLoad(riders, tr)
    T.waitFor(function() return table.getn(tr:GetCargo() or {}) >= table.getn(riders) end, 90)
    local n = table.getn(tr:GetCargo() or {})
    -- the obstacles
    local walls = {}
    if where == 'among buildings' then
        for k = 0, 7 do
            local a = k * 0.785
            local wx, wz = T.origin[1] + tx + 5 * math.cos(a), T.origin[3] + tz + 5 * math.sin(a)
            local w = CreateUnitHPR('ueb1101', T.enemy, wx, GetTerrainHeight(wx, wz), wz, 0, 0, 0)
            if w then table.insert(walls, w) end
        end
        WaitSeconds(2)
    end
    local spot = { T.origin[1] + tx, GetTerrainHeight(T.origin[1] + tx, T.origin[3] + tz), T.origin[3] + tz }
    IssueTransportUnload({ tr }, spot)
    local done = T.waitFor(function() return table.getn(tr:GetCommandQueue() or {}) == 0 end, 90)
    WaitSeconds(6)
    local left = table.getn(tr:GetCargo() or {})
    local on = 0
    for _, u in riders do if Alive(u) and not u:IsUnitState('Attached') then on = on + 1 end end
    T.note(string.format('%s: loaded %d of %d, order %s, inside after: %d, on the ground: %d', name, n, table.getn(riders), done and 'done' or 'NOT done', left, on))
    T.check(name .. ': all ' .. n .. ' loaded units dropped', left, 0)
    T.clear(riders)
    T.clear(walls)
    T.clear({ tr })
    WaitSeconds(2)
end

local function RunAll(T, fac)
    local sx, sz, sl = Steepest(T)
    T.note('steepest spot near the base: ' .. tostring(sx) .. ', ' .. tostring(sz) .. ' range ' .. tostring(sl))
    for _, tier in { 't1', 't2' } do
        Case(T, fac, tier, 'on flat land', 40, 40)
        Case(T, fac, tier, 'among buildings', 40, 80)
        if sx then Case(T, fac, tier, 'on a slope', sx, sz) end
    end
end

Q3Tests['units2 transport 0 safe'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
end
Q3Tests['units2 transport 1 uef'] = function(T) RunAll(T, 'uef') end
Q3Tests['units2 transport 2 aeon'] = function(T) RunAll(T, 'aeon') end
Q3Tests['units2 transport 3 cybran'] = function(T) RunAll(T, 'cybran') end
Q3Tests['units2 transport 4 seraphim'] = function(T) RunAll(T, 'seraphim') end
