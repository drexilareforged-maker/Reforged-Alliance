-- [reforged-weapons] (2026-12-11, builder tgt) Impacts on dying units, and strategic missiles' damage rings
-- (clean-room sim.md F-sim-351, 348), a Reforged hook (package "damage": joined to the end of /lua/sim/Projectile.lua,
-- only in a Reforged game).
--
-- F-sim-351 An impact the engine registered on a unit with DisallowCollisions (a dying unit: the package's Unit.lua
--   sets it at death) does nothing: no damage, no effects, and the shell flies on. Every shell gets this guard as its
--   own OnImpact when it is made, ahead of its class's, so a class's own impact code (effects, explosion entities) does
--   not run either.
-- F-sim-348 A shell carrying rings (proj.ReforgedRings, the package's weapon.lua) applies them where it strikes, inner
--   ring first, unless what it struck is a shell (an interceptor): no rings then, as the original made no explosion.
--   - A ring with no total time is one instant hit: every unit whose position lies within the radius (the distance in
--     three dimensions), its own army's, allies' and the launcher's included, and every prop there, takes the damage
--     directly, one by one in the engine's order, so bubble shields between do not take it; then 1 point of Force over
--     the radius (trees fall).
--   - A ring with a total time keeps the original's slow ring: a disc of radius R / ticks, then every total / ticks
--     seconds a ring R / ticks wider, own and friendly damage on.
--   - Twice, 2 ticks apart, 1 point of Force over a ring out to 45 (trees fall).
--   The launcher is the damage's instigator while it stands (the shell when it does not); its own share it takes
--   without an instigator, since the engine spares an instigator's own hull.
do
    local ProjectileBeforeDamage = Projectile

    local AT_UNIT = { Unit = true, UnitAir = true, UnitUnderwater = true }

    local function GuardedImpact(self, targetType, targetEntity)
        if AT_UNIT[targetType] and targetEntity and targetEntity.DisallowCollisions then return end
        return getmetatable(self).OnImpact(self, targetType, targetEntity)
    end

    local function Standing(e) return e and not e:BeenDestroyed() and e or nil end

    local function InstantRing(inst, launcher, pos, ring, dtype)
        local r = ring.Radius
        if not r or r <= 0 then return end
        if ring.Damage > 0 then
            local list = GetReclaimablesInRect(pos[1] - r, pos[3] - r, pos[1] + r, pos[3] + r)
            local r2 = r * r
            for _, e in (list or {}) do
                if not e:BeenDestroyed() then
                    local p = e:GetPosition()
                    local dx, dy, dz = p[1] - pos[1], p[2] - pos[2], p[3] - pos[3]
                    if dx * dx + dy * dy + dz * dz <= r2 then
                        if IsUnit(e) then
                            if not e.Dead then Damage(e ~= launcher and inst or nil, pos, e, ring.Damage, dtype) end
                        elseif IsProp(e) then
                            Damage(inst, pos, e, ring.Damage, dtype)
                        end
                    end
                end
            end
        end
        DamageArea(Standing(inst), pos, r, 1, 'Force', true)
    end

    local function SlowRing(launcher, pos, ring, dtype)
        local ticks = math.max(1, ring.Ticks or 1)
        local width = ring.Radius / ticks
        local step = ring.Time / ticks
        if width <= 0 or ring.Damage <= 0 then return end
        DamageArea(Standing(launcher), pos, width, ring.Damage, dtype, true, true)
        WaitSeconds(step)
        for i = 2, ticks do
            DamageRing(Standing(launcher), pos, width * (i - 1), width * i, ring.Damage, dtype, true, true)
            WaitSeconds(step)
        end
    end

    local function Knockdown(pos)
        DamageRing(nil, pos, 0.1, 45, 1, 'Force', true)
        WaitTicks(2)
        DamageRing(nil, pos, 0.1, 45, 1, 'Force', true)
    end

    local function ApplyRings(self, rings)
        local pos = self:GetPosition()
        local launcher = Standing(self:GetLauncher())
        local inst = launcher or self
        for i = 1, 2 do
            local ring = rings[i]
            if ring.Time and ring.Time > 0 then
                ForkThread(SlowRing, launcher, pos, ring, rings.Type)
            else
                InstantRing(inst, launcher, pos, ring, rings.Type)
            end
        end
        ForkThread(Knockdown, pos)
    end

    Projectile = Class(ProjectileBeforeDamage) {
        OnCreate = function(self, inWater)
            ProjectileBeforeDamage.OnCreate(self, inWater)
            self.OnImpact = GuardedImpact
        end,

        OnImpact = function(self, targetType, targetEntity)
            local rings = self.ReforgedRings
            if rings then
                self.ReforgedRings = nil
                if targetType ~= 'Projectile' and targetType ~= 'ProjectileUnderwater' then ApplyRings(self, rings) end
            end
            return ProjectileBeforeDamage.OnImpact(self, targetType, targetEntity)
        end,
    }
end
