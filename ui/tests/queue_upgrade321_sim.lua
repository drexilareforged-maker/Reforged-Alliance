-- TEST ONLY (queue_upgrade321.lua): the factories build at once and are paid
ForkThread(function()
    while true do
        WaitSeconds(0.5)
        for _, b in ArmyBrains do
            b:GiveResource('MASS', 4000) b:GiveResource('ENERGY', 60000)
            for _, u in b:GetListOfUnits(categories.FACTORY, false) or {} do u:SetBuildRate(3000) end
        end
    end
end)
