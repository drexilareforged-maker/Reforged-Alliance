-- (ours, 2026-12-27; TODO 159, Discord bug-reports 1586754582510305311: "the Aeon ACU shot doesn't emerge from the weapon itself, but
-- from a point further out") a commander (option Shot159, a blueprint) fires at a tank that cannot die, on flat ground
Callbacks.Shot159 = function(data)
    ForkThread(function()
        local a, bp = data.a, ScenarioInfo.Options.Shot159
        local home = GetArmyBrain(a):GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local at
        for r = 40, 420, 10 do for k = 0, 23 do
            local x, z = home[1] + r * math.cos(k * 0.2618), home[3] + r * math.sin(k * 0.2618)
            if not at and x > 60 and z > 60 and x < ScenarioInfo.size[1] - 60 and z < ScenarioInfo.size[2] - 60 then
                local h, ok = GetTerrainHeight(x, z), true
                for dx = -4, 24, 4 do for dz = -8, 8, 4 do
                    if GetSurfaceHeight(x + dx, z + dz) - GetTerrainHeight(x + dx, z + dz) > 0.05 or math.abs(GetTerrainHeight(x + dx, z + dz) - h) > 1.5 then ok = false end
                end end
                if ok then at = { x, h, z } end
            end
        end end
        if not at then LOG('TEST FAIL no flat place') Sync.Shot159Done = true return end
        for _, t in GetReclaimablesInRect(Rect(at[1] - 12, at[3] - 14, at[1] + 26, at[3] + 24)) or {} do if not IsUnit(t) then t:Destroy() end end
        local u = CreateUnitHPR(bp, a, at[1], at[2], at[3], 0, 1.5708, 0)
        local foe = CreateUnitHPR('uel0303', data.b, at[1] + 19, GetTerrainHeight(at[1] + 19, at[3]), at[3], 0, 0, 0)
        foe:SetCanTakeDamage(false) foe:SetCanBeKilled(false) foe:SetImmobile(true)
        for i = 1, foe:GetWeaponCount() do foe:GetWeapon(i):SetEnabled(false) end
        local w = u:GetWeapon(1)
        local make, n = w.CreateProjectile, 0
        w.CreateProjectile = function(self, muzzle)
            local p = make(self, muzzle)
            if p and n < 8 then
                n = n + 1
                local k, m = n, u:GetPosition(muzzle)
                local q = p:GetPosition()
                LOG(string.format('TEST shot %d muzzle %s %.2f %.2f %.2f, made at %.2f %.2f %.2f, tick %d', k, muzzle, m[1] - at[1], m[2] - at[2], m[3] - at[3], q[1] - at[1], q[2] - at[2], q[3] - at[3], GetGameTick()))
                ForkThread(function()
                    for i = 1, 4 do WaitTicks(1) if p:BeenDestroyed() then break end local q = p:GetPosition() LOG(string.format('TEST shot %d after %d: %.2f %.2f %.2f', k, i, q[1] - at[1], q[2] - at[2], q[3] - at[3])) end
                end)
                Sync.Shot159 = k
            end
            return p
        end
        WaitSeconds(3)
        Sync.Shot159At = { x = at[1], y = at[2], z = at[3] }
        WaitSeconds(1)
        IssueAttack({ u }, foe)
    end)
end
