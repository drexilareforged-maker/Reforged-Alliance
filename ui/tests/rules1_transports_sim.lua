-- TEST ONLY (builder rules1, transports, 2026-12-19): "u cant drop not all units" (Discord 16.12 #8), both readings.
-- (a) every transport of the four factions (tier 1, tier 2, the heavy one), filled with a MIX of land units (large, medium,
-- small seats; a SACU among the large), is given a ground unload (IssueTransportUnload) on open flat land, on the steepest
-- slope near the base, in a tight ring of buildings and at the shore. When the order is over (and 6 s more) the units still
-- aboard are counted: a pass = none. (b) [dropped] the unload of the chosen cargo only (IssueTransportUnloadSpecific by category, the
-- order the stream's TransportUnloadSpecificUnits makes): the chosen kind goes down, the other cargo stays aboard.
-- (the interface's choosing by the panel's buttons is ui/tests/rules1_transports_ui.lua)
-- Appended after reforged_q3_kit_sim.lua by the test runner (-SimTest).
local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

local Fac = {
    uef = { tr = { 'uea0107', 'uea0104' }, S = 'uel0201', M = 'uel0202', L = 'uel0303', X = 'uel0301' },
    aeon = { tr = { 'uaa0107', 'uaa0104' }, S = 'ual0201', M = 'ual0202', L = 'ual0303', X = 'ual0301' },
    cybran = { tr = { 'ura0107', 'ura0104' }, S = 'url0107', M = 'url0202', L = 'url0303', X = 'url0301' },
    seraphim = { tr = { 'xsa0107', 'xsa0104', 'xea0306' }, S = 'xsl0201', M = 'xsl0202', L = 'xsl0303', X = 'xsl0301' },
}

local function Steepest(T)
    local best, bx, bz = 0, nil, nil
    for dx = -150, 150, 10 do
        for dz = -150, 150, 10 do
            local x, z = T.origin[1] + dx, T.origin[3] + dz
            if x > 20 and z > 20 and math.abs(dx) + math.abs(dz) > 60 and GetSurfaceHeight(x, z) <= GetTerrainHeight(x, z) + 0.1 then
                local hi, lo, water = -1e9, 1e9, false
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

-- a dry spot about 3 from the water's edge
local function Shore(T)
    for dx = -200, 200, 5 do
        for dz = -200, 200, 5 do
            local x, z = T.origin[1] + dx, T.origin[3] + dz
            if x > 20 and z > 20 and math.abs(dx) + math.abs(dz) > 50 and GetSurfaceHeight(x, z) <= GetTerrainHeight(x, z) + 0.05
                and GetTerrainHeight(x, z) > GetSurfaceHeight(x + 4, z) - 0.3 then
                local wet = (GetSurfaceHeight(x + 4, z) > GetTerrainHeight(x + 4, z) + 0.5) or (GetSurfaceHeight(x - 4, z) > GetTerrainHeight(x - 4, z) + 0.5)
                    or (GetSurfaceHeight(x, z + 4) > GetTerrainHeight(x, z + 4) + 0.5) or (GetSurfaceHeight(x, z - 4) > GetTerrainHeight(x, z - 4) + 0.5)
                if wet then return dx, dz end
            end
        end
    end
    return nil
end

-- the middle of deep water (a drop point nobody can stand on)
local function Lake(T)
    for dx = -250, 250, 10 do
        for dz = -250, 250, 10 do
            local x, z = T.origin[1] + dx, T.origin[3] + dz
            if x > 30 and z > 30 and GetSurfaceHeight(x, z) > GetTerrainHeight(x, z) + 6
                and GetSurfaceHeight(x + 12, z) > GetTerrainHeight(x + 12, z) + 6 and GetSurfaceHeight(x - 12, z) > GetTerrainHeight(x - 12, z) + 6 then
                return dx, dz
            end
        end
    end
    return nil
end

local function Fill(T, fac, trId, where, tx, tz, smallFirst, smallsOnly)
    local F = Fac[fac]
    local bp = __blueprints[trId]
    if not bp then T.note('no blueprint ' .. trId) return end
    local tr = bp.Transport or {}
    local nS, nM, nL = tr.ReforgedSmallSeats or 6, tr.ReforgedMediumSeats or 2, tr.ReforgedLargeSeats or 1
    local bx, bz = -60, 40
    local t = T.spawn(trId, bx, bz)
    -- [fix-camp2] the scene's transport cannot be shot: the enemy's ships (the test game's AI army) sailed up to the lake scene
    -- and killed the transport (xsa0104, xea0306) while it was loading, and GetCargo on the destroyed unit threw 'Game object
    -- has been destroyed' (the test stopped; the same game in Vanilla has no such ships). Hence also the guards below.
    if t then t:SetCanTakeDamage(false) t:SetCanBeKilled(false) end
    local riders = {}
    local function add(id, n, k)
        for i = 1, n do
            local u = T.spawn(id, bx + 8 + math.mod(table.getn(riders), 6) * 3.5, bz - 10 + math.floor(table.getn(riders) / 6) * 3.5)
            if u then table.insert(riders, u) end
        end
    end
    if smallsOnly then add(F.S, nS + 4)
    elseif smallFirst then add(F.S, nS) add(F.M, nM) add(F.L, nL) add(F.X, 1)
    else add(F.X, 1) add(F.L, nL) add(F.M, nM) add(F.S, nS) end
    local place = where
    where = where .. (smallsOnly and ' (smalls only)' or smallFirst and ' (small first)' or '')
    WaitSeconds(2)
    if T.gone(t) then T.check(fac .. ' ' .. trId .. ' ' .. where .. ': the transport is alive', false, true) T.clear(riders) return end
    IssueTransportLoad(riders, t)
    -- loaded when the count has not changed for 12 s (the riders walk to it one after another)
    local last, since = -1, 0
    for i = 1, 240 do
        WaitSeconds(1)
        local c = table.getn(t:GetCargo() or {})
        if c ~= last then last, since = c, 0 else since = since + 1 end
        if c >= table.getn(riders) or (c > 0 and since >= 12) then break end
    end
    local n = table.getn(t:GetCargo() or {})
    local walls = {}
    if place == 'tight ring' then
        for k = 0, 11 do
            local a = k * 0.5236
            local wx, wz = T.origin[1] + tx + 4 * math.cos(a), T.origin[3] + tz + 4 * math.sin(a)
            local w = CreateUnitHPR('ueb1101', T.enemy, wx, GetTerrainHeight(wx, wz), wz, 0, 0, 0)
            if w then table.insert(walls, w) end
        end
        WaitSeconds(2)
    end
    local spot = { T.origin[1] + tx, GetTerrainHeight(T.origin[1] + tx, T.origin[3] + tz), T.origin[3] + tz }
    IssueTransportUnload({ t }, spot)
    local done = T.waitFor(function() return table.getn(t:GetCommandQueue() or {}) == 0 end, 120)
    WaitSeconds(6)
    local left = table.getn(t:GetCargo() or {})
    local tp = t:GetPosition()
    local down, wet = 0, 0
    for _, u in riders do
        if Alive(u) and not u:IsUnitState('Attached') then
            down = down + 1
            local up = u:GetPosition()
            if GetSurfaceHeight(up[1], up[3]) > GetTerrainHeight(up[1], up[3]) + 0.3 then wet = wet + 1 end
        end
    end
    T.note(string.format('   transport at %.0f,%.0f (drop point %.0f,%.0f), %d on the ground, %d of those in water', tp[1], tp[3], T.origin[1] + tx, T.origin[3] + tz, down, wet))
    local name = string.format('%s %s %s', fac, trId, where)
    T.note(string.format('%s: loaded %d of %d, order %s, inside after: %d', name, n, table.getn(riders), done and 'done' or 'NOT done', left))
    T.check(name .. ': nothing left aboard (' .. n .. ' loaded)', left, 0)
    T.clear(riders) T.clear(walls) T.clear({ t })
    WaitSeconds(2)
end

local function RunAll(T, fac)
    local sx, sz = Steepest(T)
    local hx, hz = Shore(T)
    T.note('steepest ' .. tostring(sx) .. ',' .. tostring(sz) .. ' shore ' .. tostring(hx) .. ',' .. tostring(hz))
    local lx, lz = Lake(T)
    T.note('lake ' .. tostring(lx) .. ',' .. tostring(lz))
    for _, id in Fac[fac].tr do
        Fill(T, fac, id, 'flat', 40, 40)
        Fill(T, fac, id, 'tight ring', 40, 80, true)
        if sx then Fill(T, fac, id, 'slope', sx, sz, true) end
        if hx then Fill(T, fac, id, 'shore', hx, hz, true) end
        if lx then Fill(T, fac, id, 'lake', lx, lz, true) end
        if lx then Fill(T, fac, id, 'lake', lx, lz, true, true) end
    end
end

Q3Tests['rules1 transport 0 safe'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
end
Q3Tests['rules1 transport 1 uef'] = function(T) RunAll(T, 'uef') end
Q3Tests['rules1 transport 4 seraphim'] = function(T) RunAll(T, 'seraphim') end
