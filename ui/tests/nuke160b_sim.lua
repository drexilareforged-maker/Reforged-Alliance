-- (ours, 2026-12-27; TODO 160) one strategic missile of the faction in the option Nuke160, on flat ground
Callbacks.Nuke160 = function(data)
    ForkThread(function()
        local a, id = data.a, ScenarioInfo.Options.Nuke160
        local home = GetArmyBrain(a):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local aim
        for r = 90, 420, 10 do for k = 0, 23 do
            local x, z = home[1] + r * math.cos(k * 0.2618), home[3] + r * math.sin(k * 0.2618)
            if not aim and x > 60 and z > 60 and x < ScenarioInfo.size[1] - 60 and z < ScenarioInfo.size[2] - 60 then
                local h, ok = GetTerrainHeight(x, z), true
                for dx = -30, 30, 10 do for dz = -30, 30, 10 do
                    if GetSurfaceHeight(x + dx, z + dz) - GetTerrainHeight(x + dx, z + dz) > 0.05 or math.abs(GetTerrainHeight(x + dx, z + dz) - h) > 3 then ok = false end
                end end
                if ok then aim = { x, h, z } end
            end
        end end
        local x, z = home[1], home[3] + 20
        local u = CreateUnitHPR(id, a, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        WaitTicks(5)
        u:GiveNukeSiloAmmo(1)
        local weapon = u:GetWeapon(1)
        local shoot = weapon.CreateProjectile
        weapon.CreateProjectile = function(self, muzzle)
            local p = shoot(self, muzzle)
            if p then ForkThread(function()
                local q
                while not p:BeenDestroyed() do q = table.copy(p:GetPosition()) WaitTicks(1) end
                LOG(string.format('TEST %s aimed %.1f %.1f, last seen %.1f %.1f %.1f', id, aim[1], aim[3], q[1], q[2], q[3]))
                Sync.Nuke160Hit = { name = id .. (ScenarioInfo.Options.ReforgedMode == 'vanilla' and 'v' or ''), x = q[1], y = GetTerrainHeight(q[1], q[3]), z = q[3] }
            end) end
            return p
        end
        IssueNuke({ u }, aim)
    end)
end
