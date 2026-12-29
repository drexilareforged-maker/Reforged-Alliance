
-- (test only; TODO 256) four UEF support commanders, and upgrades that take a few seconds each
Callbacks.Upgrades256 = function(data)
    local brain = ArmyBrains[data.army]
    brain:GiveStorage('MASS', 900000) brain:GiveStorage('ENERGY', 9000000)
    for i = 1, 4 do CreateUnitHPR('uel0301', data.army, data.x - 14 + i * 5, GetTerrainHeight(data.x, data.z + 12), data.z + 12, 0, 0, 0) end
    ForkThread(function()
        while true do
            brain:GiveResource('MASS', 900000) brain:GiveResource('ENERGY', 9000000)
            WaitTicks(5)
        end
    end)
    for _, u in brain:GetListOfUnits(categories.COMMAND + categories.SUBCOMMANDER, false) do u:SetBuildRate(EntityCategoryContains(categories.COMMAND, u) and 120 or 400) end
end
