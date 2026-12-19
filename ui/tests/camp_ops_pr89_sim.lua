-- [camp3] TEST ONLY: sim side of camp3 runs (appended to a scratch SimCallbacks.lua, never shipped).
-- Camp3 {what='list'|'kill'|'status'|'expect'|'protect', tag=...}
do
    local Camp3Before = DoCallback
    local function Seraph()
        for _, b in ArmyBrains do if b.Name == 'Seraphim' then return b end end
    end
    local function Status(tag)
        local o = ScenarioInfo.M1P1
        if o then
            local t = o.Target or o.Tgt
            LOG(string.format('C3 %s tick %d M1P1 active=%s complete=%s mission=%s', tag, GetGameTick(), tostring(o.Active), tostring(o.Complete), tostring(ScenarioInfo.MissionNumber)))
            if t then LOG(string.format('C3 %s M1P1 target killed_or_captured=%s total=%s', tag, tostring(t.killed_or_captured), tostring(t.total))) end
        else LOG('C3 ' .. tag .. ' no M1P1 yet, mission=' .. tostring(ScenarioInfo.MissionNumber)) end
    end
    function DoCallback(name, data, units)
        if name ~= 'Camp3' then return Camp3Before(name, data, units) end
        local what, tag = data.what, tostring(data.tag)
        local b = Seraph()
        if what == 'list' then
            for _, u in b:GetListOfUnits(categories.FACTORY + (categories.TECH3 * categories.ECONOMIC), false) do
                local p = u:GetPosition()
                LOG(string.format('C3 %s fac %s dead=%s untargetable=%s mobile=%s pos=%.0f,%.0f', tag, u:GetUnitId(), tostring(u:IsDead()),
                    tostring(EntityCategoryContains(categories.UNTARGETABLE, u)), tostring(EntityCategoryContains(categories.MOBILE, u)), p[1], p[3]))
            end
            for _, u in b:GetListOfUnits(categories.FACTORY * categories.MOBILE, false) do
                LOG(string.format('C3 %s mobilefac %s dead=%s', tag, u:GetUnitId(), tostring(u:IsDead())))
            end
        elseif what == 'kill' then
            -- as a player could: every unit he can target (not the hidden helpers)
            local n, h = 0, 0
            for _, u in b:GetListOfUnits(categories.ALLUNITS, false) do
                if not EntityCategoryContains(categories.UNTARGETABLE, u) then u:Kill() n = n + 1 else h = h + 1 end
            end
            LOG(string.format('C3 %s killed %d targetable units, left %d untargetable', tag, n, h))
        elseif what == 'expect' then
            -- the mission went on: its first objective complete, the second mission begun (and, in X1CA_006, Fletcher made)
            local function check(w, got, want)
                if got == want then LOG('TEST ok   ' .. w)
                else LOG('TEST FAIL ' .. w .. ': got ' .. tostring(got) .. ', want ' .. tostring(want)) end
            end
            check('the first objective is complete', ScenarioInfo.M1P1 and ScenarioInfo.M1P1.Complete or false, true)
            check('the second mission has begun', ScenarioInfo.MissionNumber, 2)
            -- (X1CA_006: Fletcher made with his enhancements, then the second mission's cutscene played and its objectives set)
            if data.fletcher then check('the second mission\'s objectives are set (its cutscene ran)', ScenarioInfo.M2P1 ~= nil, true) end
        elseif what == 'protect' then
            for _, b2 in ArmyBrains do
                if b2.Name == 'Player' then
                    for _, u in b2:GetListOfUnits(categories.COMMAND, false) do u:SetCanTakeDamage(false) u:SetCanBeKilled(false) end
                end
            end
        end
        Status(tag)
    end
end
