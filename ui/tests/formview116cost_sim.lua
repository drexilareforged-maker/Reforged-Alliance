-- (ours, 2026-12-26; TODO 116) test callback FormView116Cost: some hundred units on open flat land
Callbacks.FormView116Cost = function(data)
    ForkThread(function()
        local A = GetArmyBrain(data.a)
        local home = A:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local site
        for r = 40, 420, 10 do for k = 0, 23 do
            local x, z = home[1] + r * math.cos(k * 0.2618), home[3] + r * math.sin(k * 0.2618)
            if not site and x > 70 and z > 70 and x < 954 and z < 954 then
                local y, ok = GetTerrainHeight(x, z), true
                for dx = -50, 50, 5 do for dz = -50, 50, 5 do
                    if math.abs(GetTerrainHeight(x + dx, z + dz) - y) > 1.5 or GetSurfaceHeight(x + dx, z + dz) > GetTerrainHeight(x + dx, z + dz) then ok = false end
                end end
                if ok then site = { math.floor(x), y, math.floor(z) } end
            end
        end end
        if not site then Sync.FormView116Cost = { none = true } return end
        local list = {}
        for _, t in data.kinds do for i = 1, t[2] do table.insert(list, t[1]) end end
        for i, id in list do
            local x, z = site[1] - 45 + math.mod(i, 30) * 3, site[3] - 45 + math.floor(i / 30) * 3
            CreateUnitHPR(id, data.a, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        end
        WaitTicks(20)
        Sync.FormView116Cost = { site = site, count = table.getn(list) }
    end)
end
