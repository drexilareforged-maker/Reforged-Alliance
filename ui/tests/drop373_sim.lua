-- TEST ONLY: a building begun under units that a transport is letting down. 12 places; at each the engineer gets its order
-- a little later in the descent (every 3 ticks), so that it falls before, in and after the moment the cargo is let go.
--   Reforged: nobody dies, all are down in the end, and the building is begun.
--   Vanilla: the original's rule (what comes down on a building is killed): noted; some must die, or the scene tests nothing.
-- Runs after fixes_kit_sim.lua, sent by fixes_run.lua (run_test -Callbacks -SimTest). SCMP_009.
local function Sites(T, n)
    local b, o, L = ArmyBrains[T.army], T.origin, {}
    for r = 30, 260, 6 do
        for k = 0, 47 do
            local x, z = math.floor(o[1] + r * math.cos(k * math.pi / 24)) + 0.5, math.floor(o[3] + r * math.sin(k * math.pi / 24)) + 0.5
            local ok = table.getn(L) < n and x > 60 and z > 60 and x < ScenarioInfo.size[1] - 60 and z < ScenarioInfo.size[2] - 60
            for _, p in L do if VDist2(p[1], p[2], x, z) < 45 then ok = false end end
            for _, d in { { 0, 0 }, { 8, 0 }, { -8, 0 }, { 0, 8 }, { 0, -8 } } do
                if ok and not b:CanBuildStructureAt('ueb0101', { x + d[1], GetSurfaceHeight(x + d[1], z + d[2]), z + d[2] }) then ok = false end
            end
            if ok then table.insert(L, { x, z }) end
        end
    end
    return L
end
local CARGO = { { 'xsa0107', 'xsl0201', 6, 1 }, { 'uea0104', 'uel0001', 1, 1 }, { 'uea0107', 'uel0201', 6, 2 } }
local function One(T, P, k, tally)
    local C = CARGO[math.mod(k, 3) + 1]
    local t, riders = T.spawnAt(C[1], P[1] - 25, P[2] - 25, C[4]), {}
    t:SetCanTakeDamage(false) t:SetCanBeKilled(false)
    for i = 1, C[3] do table.insert(riders, T.spawnAt(C[2], P[1] - 30 + math.mod(i, 3) * 3, P[2] - 18 + math.floor(i / 3) * 3, C[4])) end
    -- a building crew of the first army, at the edge of the site
    local eng = T.spawnAt('uel0301', P[1] + 9, P[2] + 3)
    eng:SetCanTakeDamage(false)
    WaitSeconds(1)
    IssueTransportLoad(riders, t)
    T.waitFor(function() return table.getn(t:GetCargo() or {}) >= C[3] end, 45)
    local n = table.getn(t:GetCargo() or {})
    IssueClearCommands({ t })
    IssueTransportUnload({ t }, { P[1], GetSurfaceHeight(P[1], P[2]), P[2] })
    T.waitFor(function() local p = t:GetPosition() return VDist2(p[1], p[3], P[1], P[2]) < 3 and p[2] - GetSurfaceHeight(p[1], p[3]) < 9 end, 60)
    WaitTicks(1 + 3 * math.floor(k / 3))
    IssueBuildMobile({ eng }, { P[1], GetSurfaceHeight(P[1], P[2]), P[2] }, 'ueb0101', {})
    local began
    for i = 1, 300 do
        if not began and eng:GetFocusUnit() then began = i end
        WaitTicks(1)
    end
    if not began and eng:GetFocusUnit() then began = 300 end
    local down, lost, aboard = 0, 0, 0
    for _, u in riders do
        if T.gone(u) then lost = lost + 1 elseif u:IsUnitState('Attached') then aboard = aboard + 1 else down = down + 1 end
    end
    tally.lost = tally.lost + lost
    local line = string.format('%s place %d, %s (army %d), order %d ticks into the descent: %d loaded, %d down, %d lost, %d aboard, building begun after %s ticks',
        T.reforged and 'Reforged' or 'Vanilla', k + 1, C[2], C[4], 1 + 3 * math.floor(k / 3), n, down, lost, aboard, tostring(began))
    if T.reforged then T.check(line, n == C[3] and down == C[3] and (began ~= nil or C[4] ~= 1), true) else T.check(line, n, C[3]) end
    T.clear(riders) T.clear({ t, eng })
    T.clear(GetUnitsInRect(Rect(P[1] - 12, P[2] - 12, P[1] + 12, P[2] + 12)))  -- (the building, done or not)
end
FixTests['drop 373'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
    SetAlliance(1, 2, 'Ally')  -- (the second army's cargo is not shot at)
    local L, tally, busy = Sites(T, 12), { lost = 0 }, 0
    T.check('12 places', table.getn(L), 12)
    for round = 0, 1 do
        for i, P in L do
            busy = busy + 1
            local k, p = i - 1 + round * 12, P
            ForkThread(function() One(T, p, k, tally) busy = busy - 1 end)
        end
        T.waitFor(function() return busy == 0 end, 150)
        T.check('round ' .. round .. ' over', busy, 0)
        WaitSeconds(2)
    end
    if T.reforged then T.check('nobody killed by a building', tally.lost, 0) else T.check('Vanilla: some are killed by the building (' .. tally.lost .. ')', tally.lost > 0, true) end
end
