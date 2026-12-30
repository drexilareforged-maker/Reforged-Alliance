-- (ours, 2026-12-29; TODO 279) test callback Hidden279: enemy buildings nobody has seen on a hydrocarbon spot, a mass spot and an empty
-- field, one of the player's own and one of an ally's; an engineer near each hidden one. hidden279.lua asks and clicks.
local P, spots, fails = {}, {}, 0
local HID = { 'hydro', 'mass', 'field', 'hard', 'edge' }  -- (hard: may not be reclaimed; edge: a factory planned, the hidden generator under its far side)
local STANDS = { hydro = 'ueb1102', mass = 'ueb1103', field = 'ueb1101', hard = 'ueb1101', edge = 'ueb1101', own = 'ueb1101', ally = 'ueb1101' }
local function Check(what, ok, got) if not ok then fails = fails + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
local function Far(x, z, r)  -- (from every start and every place taken so far)
    for i = 1, table.getn(ArmyBrains) do local a, b = ArmyBrains[i]:GetArmyStartPos() if VDist2(a, b, x, z) < 75 then return false end end
    for _, p in P do if VDist2(p[1], p[3], x, z) < (r or 62) then return false end end
    return true
end
local function Free(id, x, z) return GetArmyBrain(2):CanBuildStructureAt(id, { x, GetSurfaceHeight(x, z), z }) end
local function Dry(x, z) return GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) < 0.01 end
local function Field()
    local w, h = GetMapSize()
    for x = 60, w - 60, 14 do for z = 60, h - 60, 14 do
        if Far(x, z) and Dry(x, z) and Dry(x + 26, z) and Free('ueb0101', x, z) and Free('ueb0101', x + 26, z) and Free('ueb0101', x + 13, z) then
            return { x + 0.5, GetTerrainHeight(x, z), z + 0.5 } end
    end end
end
local function Make(id, army, p) return CreateUnitHPR(id, army, p[1], p[2], p[3], 0, 0, 0) end
Callbacks.Hidden279 = function(data)
    local w = data.what
    if w == 'make' then
        ScenarioInfo.Options.Victory = 'sandbox'
        SetAlliance(1, 3, 'Ally') SetAlliance(1, 2, 'Enemy')
        for _, m in import('/lua/sim/ScenarioUtilities.lua').GetMarkers() do
            local k = m.type == 'Mass' and 'mass' or m.type == 'Hydrocarbon' and 'hydro'
            local x, z = m.position[1], m.position[3]
            if k and not P[k] and Far(x, z) and Dry(x, z) and Free(STANDS[k], x, z) and Free('ueb1101', x + 26, z) then P[k] = { x, m.position[2], z } end
        end
        for _, k in { 'field', 'hard', 'edge', 'own', 'ally' } do P[k] = Field() end
        for k, p in P do spots[k] = Make(STANDS[k], k == 'own' and 1 or k == 'ally' and 3 or 2, k == 'edge' and { p[1] - 3, p[2], p[3] } or p) end
        spots.hard:SetReclaimable(false)
        local free = {}
        for k, p in P do free[k] = Free(k == 'edge' and 'ueb0101' or STANDS[k], p[1], p[3]) or false end
        Sync.Hidden279 = { at = P, simfree = free }
    elseif w == 'scout' then
        for _, k in HID do P[k].eye = Make('ueb3101', 1, { P[k][1] + 9, P[k][2], P[k][3] + 9 }) end
    elseif w == 'unscout' then
        for _, k in HID do P[k].eye:Destroy() end
    elseif w == 'engineers' then
        ForkThread(function() while true do GetArmyBrain(1):GiveResource('MASS', 5000) GetArmyBrain(1):GiveResource('ENERGY', 100000) WaitTicks(1) end end)
        local ids = {}
        for _, k in HID do
            local p = P[k] p.eng = Make('uel0309', 1, { p[1] + 26, GetTerrainHeight(p[1] + 26, p[3]), p[3] }) ids[k] = p.eng:GetEntityId()
        end
        Sync.Hidden279Eng = ids
    elseif w == 'orders' then  -- (each has the player's order over the hidden building; a second one goes behind it)
        for _, k in HID do
            local p = P[k]
            local n = table.getn(p.eng:GetCommandQueue() or {})
            Check(k .. ': the click over the hidden building gives its order(s)', n == (k == 'field' and 2 or 1), n)
            p.next = { p[1] + 26.5, 0, p[3] + 4 } p.next[2] = GetTerrainHeight(p.next[1], p.next[3])
            if n > 0 then IssueBuildMobile({ p.eng }, p.next, 'ueb1101', {}) end
        end
        ForkThread(function()
            local t0, said = GetGameTick(), {}
            while GetGameTick() - t0 < 900 do
                WaitTicks(5)
                for _, k in HID do
                    local p, u = P[k], spots[k]
                    if u and u:BeenDestroyed() and not p.gone then p.gone = GetGameTick() - t0 end
                    if p.eng and not p.eng:BeenDestroyed() and not p.idle and table.getn(p.eng:GetCommandQueue() or {}) == 0 then p.idle = GetGameTick() - t0 end
                end
                if P.hydro.idle and P.mass.idle and P.field.idle and P.hard.idle and P.edge.idle then break end
            end
            for _, k in HID do
                local p, mine, second = P[k], 0, 0
                for _, u in GetUnitsInRect(Rect(p[1] - 1, p[3] - 1, p[1] + 1, p[3] + 1)) or {} do
                    if u:GetArmy() == 1 and EntityCategoryContains(categories.STRUCTURE, u) and u:GetFractionComplete() == 1
                        and VDist2(u:GetPosition()[1], u:GetPosition()[3], p[1], p[3]) < 1 then mine = mine + 1 end end
                for _, u in GetUnitsInRect(Rect(p.next[1] - 1, p.next[3] - 1, p.next[1] + 1, p.next[3] + 1)) or {} do
                    if u:GetArmy() == 1 and EntityCategoryContains(categories.STRUCTURE, u) and u:GetFractionComplete() == 1 then second = second + 1 end end
                Check(k .. ': the engineer ends his queue', p.idle ~= nil, p.idle and p.idle .. ' ticks' or 'still busy')
                Check(k .. ': the building ordered behind it stands', second == 1, second)
                if data.van or k == 'hard' then Check(k .. ': the order is given up, the enemy building stands', not p.gone and mine == 0, 'gone ' .. tostring(p.gone) .. ' mine ' .. mine)
                else Check(k .. ': Reforged: the enemy building is reclaimed, then his own built', p.gone and mine == 1, 'gone ' .. tostring(p.gone) .. ' mine ' .. mine) end
            end
            LOG('TEST done: ' .. fails .. ' failed in the simulation') Sync.Hidden279Done = true
        end)
    end
end
