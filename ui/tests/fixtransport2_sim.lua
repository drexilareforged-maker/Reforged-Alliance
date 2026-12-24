-- TEST ONLY (builder fix-transport): several transports to one point in the water, chosen cargo only, a plain land unit's
-- transport over the middle of the lake, orders queued after the unload, a ferry to a point in the water, a ring of
-- buildings. Runs after fixes_kit_sim.lua. SCMP_009.
local function Load(T, tr, list, bx, bz)
    local t = T.spawn(tr, bx, bz)
    t:SetCanTakeDamage(false) t:SetCanBeKilled(false)
    local r = {}
    for i, bp in list do
        local u = T.spawn(bp, bx - 5 + math.mod(i, 4) * 3, bz + 6 + math.floor(i / 4) * 3)
        u:SetCanTakeDamage(false)
        table.insert(r, u)
    end
    WaitSeconds(2)
    IssueTransportLoad(r, t)
    for i = 1, 60 do
        WaitSeconds(1)
        if table.getn(t:GetCargo() or {}) >= table.getn(r) then break end
    end
    IssueClearCommands({ t })
    return t, r
end
local function Say(T, what, t, r, x, z)
    local s = ''
    for _, u in r do
        if T.gone(u) then s = s .. ' LOST' else
        local p = u:GetPosition()
        s = s .. string.format(' %s %s %.0f', u:GetUnitId(), u:IsUnitState('Attached') and 'ABOARD' or u:GetCurrentLayer(), VDist2(p[1], p[3], x, z))
        end
    end
    local p = t:GetPosition()
    LOG(string.format('XP %s: transport %.1f from the point, aboard %d;%s', what, VDist2(p[1], p[3], x, z), table.getn(t:GetCargo() or {}), s))
end
local function Done(T, list, sec)
    T.waitFor(function()
        for _, t in list do if table.getn(t:GetCommandQueue() or {}) > 0 then return false end end
        return true
    end, sec)
    WaitSeconds(6)
end
local E, K = 'uel0105', 'uel0201'
local DEEP, FAR = { 735.5, 0, 395.5 }, { 417.5, 0, 278.5 }
FixTests['transport 2 several'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
    local ts, rs = {}, {}
    for k = 1, 4 do ts[k], rs[k] = Load(T, 'uea0104', { E, E, E, E }, -45 + k * 20, -30) end
    IssueTransportUnload(ts, DEEP)
    Done(T, ts, 60)
    for k = 1, 4 do Say(T, 'four to one point, ' .. k, ts[k], rs[k], DEEP[1], DEEP[3]) end
    for k = 1, 4 do T.clear(rs[k]) end T.clear(ts)
end
FixTests['transport 3 chosen'] = function(T)
    local t, r = Load(T, 'uea0104', { E, E, K, K }, -20, -30)
    IssueTransportUnloadSpecific({ t }, categories.uel0105, DEEP)
    Done(T, { t }, 60)
    Say(T, 'chosen engineers only (deep)', t, r, DEEP[1], DEEP[3])
    IssueTransportUnload({ t }, FAR)
    IssueMove({ t }, { T.origin[1], 0, T.origin[3] - 40 })
    Done(T, { t }, 120)
    Say(T, 'then the tanks to the middle of the lake, with a Move after it', t, r, FAR[1], FAR[3])
    T.clear(r) T.clear({ t })
end
FixTests['transport 4 ring'] = function(T)
    local t, r = Load(T, 'uea0104', { K, K, K, K, K, K }, -20, -30)
    local x, z = 672.5, 386.5
    local w = {}
    for dx = -8, 8, 2 do for dz = -8, 8, 2 do
        table.insert(w, CreateUnitHPR('ueb5101', T.army, x + dx, GetTerrainHeight(x + dx, z + dz), z + dz, 0, 0, 0))
    end end
    WaitSeconds(1)
    IssueTransportUnload({ t }, { x, 0, z })
    Done(T, { t }, 60)
    Say(T, 'a field of walls', t, r, x, z)
    T.clear(r) T.clear({ t }) T.clear(w)
end
FixTests['transport 5 ferry'] = function(T)
    local t = T.spawn('uea0104', -20, -30)
    t:SetCanTakeDamage(false) t:SetCanBeKilled(false)
    local a = { T.origin[1] - 20, 0, T.origin[3] - 15 }
    IssueFerry({ t }, a)
    IssueFerry({ t }, DEEP)
    WaitSeconds(5)
    local beacon = nil
    for _, b in ArmyBrains[T.army]:GetListOfUnits(categories.FERRYBEACON, false) or {} do
        local p = b:GetPosition()
        if VDist2(p[1], p[3], a[1], a[3]) < 5 then beacon = b end
    end
    local r = {}
    for i = 1, 4 do table.insert(r, T.spawn(E, -28 + i * 3, -8)) end
    WaitSeconds(1)
    if beacon then IssueTransportLoad(r, beacon) else T.note('XP no ferry beacon') end
    WaitSeconds(70)
    Say(T, 'ferry to deep water', t, r, DEEP[1], DEEP[3])
    T.clear(r) T.clear({ t })
end
