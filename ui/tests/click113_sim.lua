-- (ours, 2026-12-26; TODO 113) test callback Click113: things on the bottom of the sea and an engineer over them; their places go to the interface
Callbacks.Click113 = function(data)
    ForkThread(function()
        local a, b = data.a, data.b
        local A = GetArmyBrain(a)
        ForkThread(function() while true do A:GiveResource('ENERGY', 1000000) WaitTicks(5) end end)
        local home = A:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local site
        for r = 40, 420, 10 do for k = 0, 23 do
            local x, z = home[1] + r * math.cos(k * 0.2618), home[3] + r * math.sin(k * 0.2618)
            if not site and x > 60 and z > 60 and x < 964 and z < 964 then
                local ok = true
                for dx = -30, 30, 6 do for dz = -30, 30, 6 do local deep = GetSurfaceHeight(x + dx, z + dz) - GetTerrainHeight(x + dx, z + dz) if (data.land and (deep > 0 or math.abs(GetTerrainHeight(x + dx, z + dz) - GetTerrainHeight(x, z)) > 2)) or (not data.land and deep < 4) then ok = false end end end
                if ok then site = { math.floor(x), 0, math.floor(z) } end
            end
        end end
        local function at(dx, dz) return site[1] + dx, GetTerrainHeight(site[1] + dx, site[3] + dz), site[3] + dz end
        local out = { site = { site[1], GetSurfaceHeight(site[1], site[3]), site[3] }, depth = GetSurfaceHeight(site[1], site[3]) - GetTerrainHeight(site[1], site[3]) }
        local units = {}
        local function put(name, id, who, dx, dz, wreck)
            local x, y, z = at(dx, dz)
            local u = CreateUnitHPR(id, who, x, y, z, 0, 0, 0)
            WaitTicks(5)
            if u.SetFireState then u:SetFireState(1) end
            if not wreck then table.insert(units, u) end
            if wreck then local w = u:CreateWreckageProp(0) u:Destroy() u = w end
            local p = u:GetPosition()
            table.insert(out, { name = name, x = p[1], y = p[2], z = p[3] })
        end
        SetAlliance(a, b, 'Enemy')
        put('wreck of a tank', 'url0203', b, -14, -10, true)
        put('wreck of a heavy tank', 'uel0303', b, 0, -14, true)
        put('own extractor', 'ueb1103', a, 14, -10)
        put('enemy extractor', 'ueb1103', b, -14, 10)
        put('own amphibious tank', 'url0203', a, 14, 10)
        put('enemy amphibious tank', 'url0203', b, 0, 14)
        local x, y, z = at(0, 0)
        CreateUnitHPR('ual0309', a, x, y, z, 0, 0, 0)
        WaitTicks(20)
        for _, u in units do if not u:IsDead() and u.GetCurrentLayer then
            local b = u:GetBlip(a)
            local p = u:GetPosition()
            LOG('TEST sight ' .. u:GetUnitId() .. ' army ' .. u:GetArmy() .. ' layer ' .. u:GetCurrentLayer() .. ' y ' .. string.format('%.1f', p[2]) .. ' blip ' .. tostring(b ~= nil)
                .. ' seen now ' .. tostring(b and b:IsSeenNow(a)) .. ' ever ' .. tostring(b and b:IsSeenEver(a)) .. ' radar ' .. tostring(b and b:IsOnRadar(a)) .. ' sonar ' .. tostring(b and b:IsOnSonar(a)))
        end end
        Sync.Click113 = out
    end)
end
