
-- (test only; TODO 256) four tanks, each with the same four moves
Callbacks.Keys256 = function(data)
    local units = {}
    for i = 1, 4 do table.insert(units, CreateUnitHPR('uel0201', data.army, data.x + 8 + i * 3, GetTerrainHeight(data.x, data.z), data.z + 14, 0, 0, 0)) end
    for i = 1, 4 do IssueMove(units, { data.x + 10 + i * 12, 0, data.z + 60 }) end
end
