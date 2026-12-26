-- (ours, 2026-12-26; TODO 112) test callback Nuke112: a strategic missile of each faction; every effect object its blast makes is followed
Callbacks.Nuke112 = function(data)
    ForkThread(function()
        local a = data.a
        local A = GetArmyBrain(a)
        local home = A:GetListOfUnits(categories.COMMAND, false)[1]:GetPosition()
        local out, make = {}, moho.projectile_methods.CreateProjectile
        local root, kin = nil, {}
        local function follow(p, name, r)
            kin[p] = r
            ForkThread(function()
                local n = 0
                while p and not p:BeenDestroyed() and n < 60 do
                    local q = p:GetPosition()
                    local vx, vy, vz = p:GetVelocity()
                    LOG(string.format('TEST obj %s %s t %.1f at %.1f %.1f %.1f v %.2f %.2f %.2f', r.name, name, n * 0.5, q[1] - r.x, q[2] - r.y, q[3] - r.z, vx * 10, vy * 10, vz * 10))
                    n = n + 1
                    WaitTicks(5)
                end
            end)
        end
        local wrap = function(self, bp, x, y, z, dx, dy, dz)
            local p = make(self, bp, x, y, z, dx, dy, dz)
            local id = string.lower(self:GetBlueprint().BlueprintId or '')
            local r = kin[self]
            if not r and self.Nuke112 then
                local q = self:GetPosition()
                local vx, vy, vz = self:GetVelocity()
                r = { name = self.Nuke112, x = q[1], y = q[2], z = q[3] }
                LOG(string.format('TEST impact %s at %.1f %.1f %.1f, aimed %.1f %.1f, v %.2f %.2f %.2f', r.name, q[1], q[2], q[3], self.Aim112[1], self.Aim112[3], vx * 10, vy * 10, vz * 10))
                Sync.Nuke112 = r
            end
            if r and p then local _, _, short = string.find(string.lower(bp), '([^/]+)_proj') follow(p, short or bp, r) end
            return p
        end
        local spots = {}
        for r = 90, 400, 10 do for k = 0, 11 do
            local x, z = home[1] + r * math.cos(k * 0.5236), home[3] + r * math.sin(k * 0.5236)
            if table.getn(spots) < 4 and x > 80 and z > 80 and x < 944 and z < 944 then
                local ok = GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) < 0.1
                for _, s in spots do if VDist2(s[1], s[3], x, z) < 100 then ok = false end end
                if ok then table.insert(spots, { x, GetTerrainHeight(x, z), z }) end
            end
        end end
        for i, id in { 'ueb2305', 'uab2305', 'urb2305', 'xsb2305' } do
            local name, aim = id, spots[i]
            local x, z = home[1] - 20 + 12 * i, home[3] + 20
            local u = CreateUnitHPR(id, a, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            WaitTicks(5)
            u:GiveNukeSiloAmmo(1)
            local weapon = u:GetWeapon(1)
            local shoot = weapon.CreateProjectile
            weapon.CreateProjectile = function(self, muzzle)
                local p = shoot(self, muzzle)
                if p then p.Nuke112 = name p.Aim112 = aim p.CreateProjectile = wrap end
                return p
            end
            IssueNuke({ u }, aim)
            WaitSeconds(38)
        end
        Sync.Nuke112Done = true
    end)
end
