-- (ours, 2026-12-26; TODO 113) test callback Reclaim113: engineers of each kind reclaim things under water: wrecks, own and enemy units
Callbacks.Reclaim113 = function(data)
    ForkThread(function()
        local a, b = data.a, data.b
        local A = GetArmyBrain(a)
        ForkThread(function() while true do A:GiveResource('ENERGY', 1000000) WaitTicks(5) end end)
        local home = A:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local sites, best = {}, nil
        for r = 40, 420, 14 do for k = 0, 23 do
            local x, z = home[1] + r * math.cos(k * 0.2618), home[3] + r * math.sin(k * 0.2618)
            if x > 40 and z > 40 and x < 984 and z < 984 then
                local g, s, flat = GetTerrainHeight(x, z), GetSurfaceHeight(x, z), true
                for dx = -14, 14, 7 do for dz = -14, 14, 7 do if GetSurfaceHeight(x + dx, z + dz) - GetTerrainHeight(x + dx, z + dz) < 3 then flat = false end end end
                for _, o in sites do if VDist2(x, z, o[1], o[3]) < 34 then flat = false end end
                if flat then table.insert(sites, { x, g, z }) end
            end
        end end
        LOG("TEST note: water sites " .. table.getn(sites))
        local i = 0
        local function wreck(id, s) local u = CreateUnitHPR(id, b, s[1], s[2], s[3], 0, 0, 0) WaitTicks(3) local w = u:CreateWreckageProp(0) u:Destroy() return w end
        local things = {
            { 'wreck of a tank', function(s) return wreck('url0203', s) end },
            { 'wreck of a destroyer', function(s) return wreck('ues0201', s) end },
            { 'enemy amphibious tank', function(s) return CreateUnitHPR('url0203', b, s[1], s[2], s[3], 0, 0, 0) end },
            { 'own amphibious tank', function(s) return CreateUnitHPR('url0203', a, s[1], s[2], s[3], 0, 0, 0) end },
            { 'own submarine', function(s) return CreateUnitHPR('ues0203', a, s[1], s[2] + 1, s[3], 0, 0, 0) end },
            { 'enemy submarine', function(s) return CreateUnitHPR('ues0203', b, s[1], s[2] + 1, s[3], 0, 0, 0) end },
            { 'enemy sonar', function(s) return CreateUnitHPR('ueb3102', b, s[1], s[2], s[3], 0, 0, 0) end },
            { 'own extractor on the bottom', function(s) return CreateUnitHPR('ueb1103', a, s[1], s[2], s[3], 0, 0, 0) end },
        }
        for _, e in { 'uel0105', 'ual0105', 'uel0309', 'uel0001' } do
            for _, th in things do
                i = i + 1
                local s = sites[i]
                if not s then LOG("TEST note: no more sites") break end
                local e, th = e, th   -- (Lua 5.0 shares a loop's variables between its turns)
                ForkThread(function()
                    local t = th[2](s)
                    local eng = CreateUnitHPR(e, a, s[1] - 6, s[2], s[3], 0, 0, 0)
                    WaitTicks(30)
                    if not t or t:BeenDestroyed() then LOG("TEST note: " .. e .. ' ' .. th[1] .. ': the target is not there') return end
                    if t.SetFireState then t:SetFireState(1) end
                    t:SetMaxHealth(t:GetMaxHealth())
                    IssueClearCommands({ eng }) if IsUnit(t) then IssueStop({ t }) IssueClearCommands({ t }) end
                    IssueReclaim({ eng }, t)
                    local began
                    for w = 1, 1500 do
                        if t:BeenDestroyed() or eng:BeenDestroyed() then break end
                        if not began and eng:IsUnitState('Reclaiming') then began = w end
                        WaitTicks(1)
                    end
                    LOG("TEST reclaim " .. e .. ' (' .. (eng:BeenDestroyed() and 'gone' or eng:GetCurrentLayer()) .. ') ' .. th[1] .. (IsUnit(t) and not t:BeenDestroyed() and (' [' .. t:GetCurrentLayer() .. ']') or '') .. ': ' .. (t:BeenDestroyed() and 'reclaimed' or 'NOT reclaimed') .. ', began ' .. tostring(began))
                end)
            end
        end
        WaitTicks(1600)
        Sync.Reclaim113Done = true
    end)
end
