-- (TEST ONLY) the simulation's part of scoretable298.lua: Test298Defeat { army } defeats that army the way the game's victory script does
do
    local DoCallbackBefore298 = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'Test298Defeat' then return DoCallbackBefore298(name, data, units) end
        ArmyBrains[data.army]:OnDefeat()
    end
end
