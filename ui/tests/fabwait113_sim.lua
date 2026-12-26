-- (ours, 2026-12-26; TODO 113) test callback Fab113: three tier 2 fabricators; the army's energy emptied, then filled
Callbacks.Fab113 = function(data)
    local A = GetArmyBrain(data.a)
    if data.op == 'make' then
        local h = A:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local ids = {}
        for i = 1, 3 do ids[i] = CreateUnitHPR('ueb1104', data.a, h[1] + 14 + i * 4, GetTerrainHeight(h[1] + 14 + i * 4, h[3]), h[3], 0, 0, 0):GetEntityId() end
        Sync.Fab113 = ids
    else
        FAB113 = data.op
        ForkThread(function() while FAB113 == data.op do
            if data.op == 'rich' then A:GiveResource('ENERGY', 100000) else A:TakeResource('ENERGY', A:GetEconomyStored('ENERGY')) end
            WaitTicks(1) end end)
    end
end
