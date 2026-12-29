-- (ours, 2026-12-29; TODO 127's rest) test callback Intel127: a radar, an omni and a mobile stealth unit; the army's energy filled, emptied, or emptied
-- for 0.8 s in every 5 ('short')
Callbacks.Intel127 = function(data)
    local A, op = GetArmyBrain(data.a), data.op
    if op == 'make' then
        local h = A:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local ids = {} INTEL127U = {}
        for i, bp in { 'ueb3101', 'ueb3104', 'url0306' } do
            local x = h[1] + 10 + i * 6
            local u = CreateUnitHPR(bp, data.a, x, GetTerrainHeight(x, h[3]), h[3], 0, 0, 0)
            ids[i] = u:GetEntityId() INTEL127U[i] = u
        end
        Sync.Intel127 = ids
    elseif op == 'off' or op == 'on' then
        for i, u in INTEL127U do u:SetScriptBit(i == 3 and 'RULEUTC_StealthToggle' or 'RULEUTC_IntelToggle', op == 'off') end
    else
        INTEL127 = op
        ForkThread(function() local t = 0 while INTEL127 == op do
            if op == 'rich' or (op == 'short' and math.mod(t, 50) >= 8) then A:GiveResource('ENERGY', 100000) else A:TakeResource('ENERGY', A:GetEconomyStored('ENERGY')) end
            t = t + 1 WaitTicks(1) end end)
    end
end
