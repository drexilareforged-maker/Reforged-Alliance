-- (ours, 2026-12-27; Discord bug-reports 1586755259739672761: "the mark left on the ground by a nuke explosion shifts away from the
-- epicentre") the marks a UEF nuke lays, laid by hand at eight headings on flat ground, then one real nuke of each faction
Callbacks.Nuke160 = function(data)
    ForkThread(function()
        local a = data.a
        local home = GetArmyBrain(a):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local spots = {}
        for r = 60, 420, 10 do for k = 0, 23 do
            local x, z = home[1] + r * math.cos(k * 0.2618), home[3] + r * math.sin(k * 0.2618)
            if table.getn(spots) < 12 and x > 60 and z > 60 and x < ScenarioInfo.size[1] - 60 and z < ScenarioInfo.size[2] - 60 then
                local h, ok = GetTerrainHeight(x, z), true
                for dx = -30, 30, 10 do for dz = -30, 30, 10 do
                    if GetSurfaceHeight(x + dx, z + dz) - GetTerrainHeight(x + dx, z + dz) > 0.05 or math.abs(GetTerrainHeight(x + dx, z + dz) - h) > 3 then ok = false end
                end end
                for _, s in spots do if VDist2(s[1], s[3], x, z) < 75 then ok = false end end
                if ok then table.insert(spots, { x, h, z }) end
            end
        end end
        LOG('TEST spots ' .. table.getn(spots))
        local shots = {}
        for i = 1, math.min(8, table.getn(spots) - 4) do
            local p, o = spots[i + 4], (i - 1) * 0.7854
            CreateDecal(p, o, 'Crater01_albedo', '', 'Albedo', 50, 50, 1200, 0, a)
            CreateDecal(p, o, 'Crater01_normals', '', 'Normals', 50, 50, 1200, 0, a)
            CreateDecal(p, o, 'nuke_scorch_003_albedo', '', 'Albedo', 60, 60, 1200, 0, a)
            table.insert(shots, { name = 'laid' .. i, x = p[1], y = p[2], z = p[3] })
        end
        WaitSeconds(1)
        Sync.Nuke160 = shots
        WaitSeconds(12)
        for i, id in { 'ueb2305', 'uab2305', 'urb2305', 'xsb2305' } do
            local aim, id = spots[i], id
            if aim then
                local x, z = home[1] - 20 + 12 * i, home[3] + 20
                local u = CreateUnitHPR(id, a, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                WaitTicks(5)
                u:GiveNukeSiloAmmo(1)
                local weapon = u:GetWeapon(1)
                local shoot = weapon.CreateProjectile
                weapon.CreateProjectile = function(self, muzzle)
                    local p = shoot(self, muzzle)
                    if p then
                        ForkThread(function()
                            local q
                            while not p:BeenDestroyed() do q = table.copy(p:GetPosition()) WaitTicks(1) end
                            LOG(string.format('TEST %s aimed %.1f %.1f, last seen %.1f %.1f', id, aim[1], aim[3], q[1], q[3]))
                            Sync.Nuke160Hit = { name = id, x = q[1], y = q[2], z = q[3] }
                        end)
                    end
                    return p
                end
                IssueNuke({ u }, aim)
            end
        end
        WaitSeconds(75)
        Sync.Nuke160Done = true
    end)
end
