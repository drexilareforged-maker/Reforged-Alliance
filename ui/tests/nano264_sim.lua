
-- (for nano264.lua, TODO 264) resources for the upgrade, and a fast commander
Callbacks.Nano264 = function(data)
    local b = GetArmyBrain(1)
    b:GiveStorage('Mass', 200000) b:GiveStorage('Energy', 2000000)
    for _, u in b:GetListOfUnits(categories.COMMAND, false) or {} do u:SetBuildRate(300) end
    ForkThread(function() while true do b:GiveResource('Mass', 100000) b:GiveResource('Energy', 1000000) WaitTicks(1) end end)
end
