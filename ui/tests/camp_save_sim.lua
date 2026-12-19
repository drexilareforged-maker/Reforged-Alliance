
-- [campsave] (2026-12-14) TEST ONLY: the simulation's side of camp_save.lua (joined to a scratch copy of the fixes'
-- SimCallbacks.lua, never shipped). CampSaveState {tag}: the operation's state as "CSSTATE <tag> ..." lines.
do
    local CampSaveBefore = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'CampSaveState' then return CampSaveBefore(name, data, units) end
        local tag = type(data) == 'table' and tostring(data.tag) or '?'
        LOG('CSSTATE ' .. tag .. ' tick ' .. GetGameTick() .. ' mission ' .. tostring(ScenarioInfo.MissionNumber))
        for i, b in ArmyBrains do
            local n = table.getn(b:GetListOfUnits(categories.ALLUNITS, false) or {})
            LOG('CSSTATE ' .. tag .. ' army ' .. i .. ' ' .. tostring(b.Name) .. ' units ' .. n .. ' defeated ' .. tostring(b:IsDefeated()))
        end
        local objs = {}
        for k, v in ScenarioInfo do
            if type(v) == 'table' and rawget(v, 'Active') ~= nil and rawget(v, 'Complete') ~= nil then
                table.insert(objs, tostring(k) .. '=' .. (v.Complete and 'done' or (v.Active and 'active' or 'off')))
            end
        end
        table.sort(objs)
        LOG('CSSTATE ' .. tag .. ' objectives ' .. table.concat(objs, ' '))
    end
end
-- CampForce2 (X1CA_002): the first mission's goal reached as the player would (the Order's attack and base of mission 1
-- killed, as builder camp's op2m2), the commander kept alive so that the operation runs on
do
    local CampForceBefore = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'CampForce2' then return CampForceBefore(name, data, units) end
        for _, b in ArmyBrains do
            if b.Name == 'Player' then
                for _, u in b:GetListOfUnits(categories.COMMAND, false) do u:SetCanTakeDamage(false) u:SetCanBeKilled(false) end
            end
        end
        ForkThread(function()
            while (ScenarioInfo.MissionNumber or 1) < 2 do
                for _, list in {ScenarioInfo.M1OrderAttack or {}, ScenarioInfo.M1P1Units or {}} do
                    for _, u in list do
                        if u and not u:IsDead() then u:Kill() end
                    end
                end
                WaitSeconds(10)
                if (ScenarioInfo.MissionNumber or 1) < 2 and not ScenarioInfo.CampIntro2 then
                    ScenarioInfo.CampIntro2 = true
                    ScenarioInfo.M1S1 = ScenarioInfo.M1S1 or {Active = false}
                    ScenarioInfo.Env.IntroMission2()
                    LOG('CSSTATE IntroMission2 called')
                end
            end
            LOG(string.format('CSSTATE mission 2 at tick %d', GetGameTick()))
        end)
    end
end
