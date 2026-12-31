
-- (r110-profile, 2026-12-30) TEST ONLY: the simulation's side of campaign_result.lua: the mission's own win or loss, called
do
    local CampResultBefore = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'CampResultEnd' then return CampResultBefore(name, data, units) end
        if data.how == 'guard' then  -- (nobody plays: the commander must live until the end is called)
            for _, u in ArmyBrains[1]:GetListOfUnits(categories.COMMAND, false) do u:SetCanTakeDamage(false) u:SetCanBeKilled(false) end
            return
        end
        local env = ScenarioInfo.Env
        LOG('CRSIM before: ended ' .. tostring(ScenarioInfo.OpEnded))
        ForkThread(function() WaitTicks(1) LOG('CRSIM a tick later: ended ' .. tostring(ScenarioInfo.OpEnded) .. ', complete ' .. tostring(ScenarioInfo.OpComplete)) end)
        ScenarioInfo.M2S1 = ScenarioInfo.M2S1 or {Active = false}  -- (X1CA_005's PlayerWin reads it: made in its second part)
        LOG('CRSIM ' .. tostring(data.how) .. ' at tick ' .. GetGameTick())
        if data.how == 'win' then ForkThread(env.PlayerWin) elseif env.PlayerLose then env.PlayerLose() else env.PlayerDeath(ScenarioInfo.PlayerCDR) end
    end
end
