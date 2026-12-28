local Panels1Tanks = {}
Callbacks.Panels1 = function(data)
    local x, z = GetArmyBrain(1):GetArmyStartPos()
    for i = 1, 3 do
        local u = CreateUnitHPR('uel0201', 1, x + 6 * i, GetSurfaceHeight(x + 6 * i, z + 10), z + 10, 0, 0, 0)
        table.insert(Panels1Tanks, u)
    end
end
Callbacks.Panels1Kill = function(data) Panels1Tanks[3]:Kill() end
