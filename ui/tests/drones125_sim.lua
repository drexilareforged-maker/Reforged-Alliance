-- (ours, 2026-12-26; TODO 125) a Cybran engineer builds very slowly at the given place, so its drones can be looked at
Callbacks.Drones125 = function(data)
    ForkThread(function()
        local e = CreateUnitHPR('url0309', data.a, data.x, GetTerrainHeight(data.x, data.z), data.z, 0, 0, 0)
        WaitTicks(5)
        e:SetBuildRate(0.05)
        IssueBuildMobile({ e }, { data.x + 7, GetTerrainHeight(data.x + 7, data.z), data.z }, 'urb1101', {})
        WaitTicks(80)
        LOG("TEST note: drones " .. table.getn(GetArmyBrain(data.a):GetListOfUnits(categories.ura0001, false) or {}))
    end)
end
