-- TEST ONLY (r111, "transports don't drop engineers on water near a shore"): one transport at a time is sent
-- (IssueTransportUnload) to a point in the water 2 to 30 from a shore, at up to 8 shores from a flat beach to a steep bank:
-- the engineers of the four factions, a hover tank, a plain land tank, engineers together with a land tank.
--   Reforged: whatever stands on water comes down in the water at the point asked for; the land tank goes to dry ground.
--   Vanilla: the original's rule, a transport lands on dry ground only: near a shore everything comes down on the land.
--   Both: nobody is lost, nobody stays aboard.
-- Runs after fixes_kit_sim.lua, sent by fixes_run.lua (run_test -Callbacks -SimTest). SCMP_009.
local KINDS = {
    { tr = 'uea0107', bp = 'uel0105', n = 4 },
    { tr = 'uaa0104', bp = 'ual0105', n = 6 },
    { tr = 'ura0107', bp = 'url0105', n = 4 },
    { tr = 'xsa0107', bp = 'xsl0105', n = 4 },
    { tr = 'xsa0107', bp = 'xsl0203', n = 2 },
    { tr = 'uea0107', bp = 'uel0201', n = 4, dry = true },
    { tr = 'uea0104', bp = 'uel0105', n = 4, tank = 'uel0201', tanks = 2 },
}
local DIST = { 2, 4, 6, 9, 13, 20, 30 }
local function Depth(x, z) return GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) end
local function ToLand(x, z, far)
    local best = 1e9
    for dx = -far, far do for dz = -far, far do
        local d = dx * dx + dz * dz
        if d < best and Depth(x + dx, z + dz) <= 0 then best = d end
    end end
    return math.sqrt(best)
end
-- shores round the commander, at least 75 apart, the flattest first; each with a point in the water for every distance
local function Shores(T, size)
    local L, o = {}, T.origin
    for k = 0, 95 do
        local cx, cz = math.cos(k * math.pi / 48), math.sin(k * math.pi / 48)
        for r = 20, 420 do
            local x, z = o[1] + r * cx, o[3] + r * cz
            if x < 60 or z < 60 or x > size - 60 or z > size - 60 then break end
            if Depth(x, z) > 0 and Depth(x - cx * 2, z - cz * 2) <= 0 then
                local gx = GetTerrainHeight(x - 6, z) - GetTerrainHeight(x + 6, z)
                local gz = GetTerrainHeight(x, z - 6) - GetTerrainHeight(x, z + 6)
                local n = math.sqrt(gx * gx + gz * gz)
                if n > 0.2 then
                    local P, good = {}, true
                    for i, d in DIST do
                        local px, pz = math.floor(x + gx / n * (d + 0.5)) + 0.5, math.floor(z + gz / n * (d + 0.5)) + 0.5
                        local land = ToLand(px, pz, d + 4)
                        if land < d * 0.6 or Depth(px, pz) <= 0 then good = false break end
                        P[i] = { x = px, z = pz, land = land, depth = Depth(px, pz) }
                    end
                    if good then table.insert(L, { P = P, x = x, z = z }) end
                end
                break
            end
        end
    end
    table.sort(L, function(a, b) return a.P[3].depth < b.P[3].depth end)
    local pick = {}
    for _, a in L do
        local ok = table.getn(pick) < 8
        for _, b in pick do if VDist2(a.x, a.z, b.x, b.z) < 75 then ok = false end end
        if ok then table.insert(pick, a) end
    end
    return pick
end
local function One(T, K, P, slot)
    local bx, bz = -44 + slot * 17, -45
    if slot > 3 then bx, bz = bx - 68, 7 end
    local t = T.spawn(K.tr, bx, bz)
    t:SetCanTakeDamage(false) t:SetCanBeKilled(false)
    local riders, loaded = {}, {}
    for i = 1, K.n + (K.tanks or 0) do
        local u = T.spawn(i <= K.n and K.bp or K.tank, bx - 5 + math.mod(i, 4) * 3, bz + 6 + math.floor(i / 4) * 3)
        u:SetCanTakeDamage(false)
        table.insert(riders, u)
    end
    WaitSeconds(1)
    IssueTransportLoad(riders, t)
    T.waitFor(function() return table.getn(t:GetCargo() or {}) >= table.getn(riders) end, 45)
    for _, u in riders do if u:IsUnitState('Attached') then table.insert(loaded, u) end end
    IssueClearCommands({ t })
    IssueTransportUnload({ t }, { P.x, GetSurfaceHeight(P.x, P.z), P.z })
    WaitTicks(2)
    T.waitFor(function() return table.getn(t:GetCommandQueue() or {}) == 0 end, 150)
    WaitSeconds(5)
    -- right: down, alive, and on the ground its kind and the rules ask for
    local right, s = 0, ''
    for _, u in loaded do
        if T.gone(u) then s = s .. ' LOST'
        elseif u:IsUnitState('Attached') then s = s .. ' ABOARD'
        else
            local p = u:GetPosition()
            local wet, d = Depth(p[1], p[3]) > 0, VDist2(p[1], p[3], P.x, P.z)
            s = s .. string.format(' %s %s %.0f', u:GetUnitId(), wet and 'wet' or 'dry', d)
            local ok
            if not T.reforged or K.dry or u:GetUnitId() == K.tank then ok = Depth(p[1], p[3]) < 0.25  -- (a tank wades a little)
            elseif K.tank then ok = true  -- (with a land tank aboard, a place for all of them near by is taken first)
            else ok = d <= 8 and (wet or P.land < 4) end  -- (right at the waterline some stand on the beach)
            if ok then right = right + 1 end
        end
    end
    T.check(string.format('%s %s in %s, point %.1f from land, %.1f deep:%s', T.reforged and 'Reforged' or 'Vanilla',
        K.tank and K.bp .. ' + ' .. K.tank or K.bp, K.tr, P.land, P.depth, s), right > 0 and right == table.getn(loaded), true)
    T.clear(riders) T.clear({ t })
end
FixTests['r111 drop shore'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
    local L = Shores(T, ScenarioInfo.size[1])
    T.check('at least 5 shores to drop at', table.getn(L) >= 5, true)
    for round = 0, 6 do
        local busy = 0
        for i, S in L do
            busy = busy + 1
            local K, P, slot = KINDS[math.mod(round + i, 7) + 1], S.P[math.mod(round * 2 + i, 7) + 1], i - 1
            ForkThread(function() One(T, K, P, slot) busy = busy - 1 end)
        end
        T.waitFor(function() return busy == 0 end, 280)
        T.check('round ' .. round .. ' over', busy, 0)
    end
end
