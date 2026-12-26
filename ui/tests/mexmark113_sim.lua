-- (ours, 2026-12-26; TODO 113) test callback Mex113: finished extractors on the two mass points nearest the commander
Callbacks.Mex113 = function(data)
    local A = GetArmyBrain(data.a)
    local home = A:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
    local list = {}
    for _, m in import('/lua/sim/ScenarioUtilities.lua').GetMarkers() do
        if m.type == 'Mass' then table.insert(list, { m.position[1], m.position[2], m.position[3], d = VDist2(home[1], home[3], m.position[1], m.position[3]) }) end
    end
    table.sort(list, function(a, b) return a.d < b.d end)
    for i = 1, 2 do CreateUnitHPR('ueb1103', data.a, list[i][1], list[i][2], list[i][3], 0, 0, 0) end
    Sync.Mex113 = { list[1], list[2], list[3], list[4] }
end
