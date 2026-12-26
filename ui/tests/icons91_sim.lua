-- (ours, 2026-12-26; TODO 91) test callback Icons91: the units whose symbols changed, beside the ones they were taken for
Callbacks.Icons91 = function(data)
    ForkThread(function()
        local at = GetArmyBrain(data.a):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        for i, id in data.ids do
            local x, z = at[1] - 40 + math.mod(i - 1, 5) * 18, at[3] - 34 + math.floor((i - 1) / 5) * 18
            CreateUnitHPR(id, data.a, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
        end
        WaitTicks(5)
        Sync.Icons91 = at
    end)
end
