-- TEST ONLY: units that swim or hover near a shore are fetched by a transport (the load order), at up to 8 shores, the
-- steepest first, 2 to 30 from the land.
--   Reforged: the transport comes to them: all aboard within 25 s, and hardly one had to swim far.
--   Vanilla: the original's rule (a pickup is a landing on dry ground): only noted.
--   Both: nobody is lost; a plain tank on dry land is fetched as ever.
-- Runs after fixes_kit_sim.lua, sent by fixes_run.lua (run_test -Callbacks -SimTest). SCMP_009.
local KINDS = {
    { tr = 'uea0107', bp = 'uel0105', n = 5 },
    { tr = 'uaa0107', bp = 'ual0105', n = 5 },
    { tr = 'ura0107', bp = 'url0105', n = 5 },
    { tr = 'xsa0107', bp = 'xsl0105', n = 5 },
    { tr = 'xsa0104', bp = 'xsl0203', n = 4 },
    { tr = 'uea0104', bp = 'uel0203', n = 4 },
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
    table.sort(L, function(a, b) return a.P[3].depth > b.P[3].depth end)
    local pick = {}
    for _, a in L do
        local ok = table.getn(pick) < 8
        for _, b in pick do if VDist2(a.x, a.z, b.x, b.z) < 75 then ok = false end end
        if ok then table.insert(pick, a) end
    end
    return pick
end
local function Fetch(T, K, P, what)
    local riders, at = {}, {}
    for i = 1, K.n do
        local u = T.spawnAt(K.bp, P.x + math.mod(i, 3) * 1.5 - 1.5, P.z + math.floor(i / 3) * 1.5 - 1.5)
        u:SetCanTakeDamage(false)
        table.insert(riders, u)
    end
    local t = T.spawnAt(K.tr, P.x + 30, P.z + 30)
    t:SetCanTakeDamage(false) t:SetCanBeKilled(false)
    WaitSeconds(2)
    for i, u in riders do at[i] = T.gone(u) and { 0, 0, 0 } or table.copy(u:GetPosition()) end
    local from, swam, last = GetGameTick(), 0, {}
    IssueTransportLoad(riders, t)
    local function aboard()
        local n = 0
        for i, u in riders do
            if not T.gone(u) then
                if u:IsUnitState('Attached') then n = n + 1 else last[i] = table.copy(u:GetPosition()) end
            end
        end
        return n
    end
    T.waitFor(function() return aboard() == K.n end, 60)
    local n, lost = aboard(), 0
    for i, u in riders do
        if T.gone(u) then lost = lost + 1 elseif last[i] then swam = math.max(swam, VDist2(last[i][1], last[i][3], at[i][1], at[i][3])) end
    end
    local s = (GetGameTick() - from) / 10
    local line = string.format('%s %s by %s, %.1f from land, %.1f deep: %d of %d aboard after %.1f s, the farthest went %.1f, %d lost',
        T.reforged and 'Reforged' or 'Vanilla', what or K.bp, K.tr, P.land, P.depth, n, K.n, s, swam, lost)
    if T.reforged or what then T.check(line, lost == 0 and n == K.n and s <= 25 and swam <= 14, true) else T.check(line, lost, 0) end
    T.clear(riders) T.clear({ t })
end
FixTests['pickup 374'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
    local L = Shores(T, ScenarioInfo.size[1])
    T.check('at least 5 shores', table.getn(L) >= 5, true)
    for round = 0, 6 do
        local busy = 0
        for i, S in L do
            busy = busy + 1
            local K, P = KINDS[math.mod(round + i, 6) + 1], S.P[math.mod(round * 2 + i, 7) + 1]
            ForkThread(function() Fetch(T, K, P) busy = busy - 1 end)
        end
        busy = busy + 1
        ForkThread(function()
            Fetch(T, { tr = 'uea0107', bp = 'uel0201', n = 5 }, { x = T.origin[1] - 20, z = T.origin[3] + 14, land = 0, depth = 0 }, 'tanks on land')
            busy = busy - 1
        end)
        T.waitFor(function() return busy == 0 end, 90)
        T.check('round ' .. round .. ' over', busy, 0)
    end
end
