Callbacks.Desc213 = function(data)
    local x, z = GetArmyBrain(1):GetArmyStartPos()
    for i, v in { { 'uel0101', 8 }, { 'uel0201', 16 }, { 'uea0101', 24 } } do
        local u = CreateUnitHPR(v[1], 1, x + v[2], GetSurfaceHeight(x + v[2], z + 8), z + 8, 0, 0, 0)
        IssueStop({ u })
    end
end
