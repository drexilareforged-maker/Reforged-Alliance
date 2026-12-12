-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-502, F-sim-601) Reforged games only (a Reforged hook,
-- package "fixes": joined to the end of /lua/sim/Projectile.lua after the packages before it in name order). It wraps
-- what it finds; nothing of the base class is assigned.
--
-- A strategic missile that applies its own rings at its impact (the "damage" package's F-sim-348) deals them as a
-- strategic blast: through bubble shields, and into a shielded heavy transport and its cargo (lua/shield.lua of this
-- package, ReforgedNukeImpact). Every other impact runs as before.
--
-- F-sim-601: the engine finds a shell's hit in one tick and runs its impact in the next, by which time the unit it hit
-- has moved on by one tick; a shell with a splash then dealt it round the hit point the unit had left, so a fast plane
-- took no damage from a direct hit (spy planes flew through whole anti-air volleys). Here a splash shell that hit a
-- unit centres its splash where that unit is now: the hit point moved on by the unit's velocity of one tick; one that
-- hit a shield, by the velocity of the shield's owner. Shells without a splash (they damage what they hit) and hits on
-- the ground, the water or props are as before.
--
-- F-sim-538: every tactical missile made is noted (ReforgedTacticalMissiles) for the Aeon flare shell's watch.
--
-- F-sim-545: a shell with a splash (damage radius above 0) also knocks over the trees within 0.75 x its radius of where
-- it lands (the falling package's ReforgedKnockTrees: tree groups break up, trees fall away; no unit, wreck or shield
-- is touched). To save work it does so only when it lands farther from the last shell that felled trees than its own
-- radius, or on a 1 in 10 roll. A shell stopped by a shield fells nothing; one bursting higher over the ground than
-- that reach fells nothing, and one lower reaches as far on the ground as a sphere of that reach does.
do
    local ProjectileBeforeFixes = Projectile
    local Shields = nil
    local UnitHits = { Unit = true, UnitAir = true, UnitUnderwater = true, Shield = true }
    local Units = nil
    local LastFelled = nil

    local function FellTrees(self, instigator, data, pos)
        local radius = data and data.DamageRadius or 0
        if radius <= 0 or self.ReforgedImpactType == 'Shield' then return end
        local reach = 0.75 * radius
        local h = pos[2] - GetTerrainHeight(pos[1], pos[3])
        if h >= reach then return end
        if LastFelled then
            local dx, dz = pos[1] - LastFelled[1], pos[3] - LastFelled[2]
            if dx * dx + dz * dz <= radius * radius and Random() >= 0.1 then return end
        end
        LastFelled = { pos[1], pos[3] }
        if h > 0 then reach = math.sqrt(reach * reach - h * h) end
        Units = Units or import('/lua/sim/Unit.lua')
        if Units.ReforgedKnockTrees then
            if instigator and instigator.BeenDestroyed and instigator:BeenDestroyed() then instigator = nil end
            Units.ReforgedKnockTrees(instigator, { pos[1], pos[2], pos[3] }, reach)
        end
    end

    -- the one-tick move of what the shell hit, when its splash is to follow it (nil otherwise)
    local function SplashShift(self, targetType, targetEntity)
        local data = self.DamageData
        if not (data and (data.DamageRadius or 0) > 0 and UnitHits[targetType] and targetEntity) then return nil end
        local mover = targetEntity
        if targetType == 'Shield' then mover = targetEntity.Owner end
        if not mover or not IsUnit(mover) or mover:BeenDestroyed() then return nil end
        local vx, vy, vz = mover:GetVelocity()
        if vx == 0 and vy == 0 and vz == 0 then return nil end
        return { vx, vy, vz }
    end

    -- F-sim-538: the tactical missiles made so far, in the order they were made, for the Aeon flare shell's watch
    -- (/projectiles/AIMAntiMissile01 of this package). An array read in order; dead ones are dropped as it fills.
    ReforgedTacticalMissiles = { n = 0 }
    local Watched = categories.TACTICAL * categories.MISSILE - categories.STRATEGIC
    local WatchedBp = {}
    local Room = 64

    local function Track(proj)
        local bp = proj:GetBlueprint()
        local is = WatchedBp[bp]
        if is == nil then
            is = EntityCategoryContains(Watched, proj)
            WatchedBp[bp] = is
        end
        if not is then return end
        local list = ReforgedTacticalMissiles
        if list.n >= Room then
            local k = 0
            for i = 1, list.n do
                local m = list[i]
                if not m:BeenDestroyed() then
                    k = k + 1
                    list[k] = m
                end
            end
            for i = k + 1, list.n do list[i] = nil end
            list.n = k
            if k * 2 >= Room then Room = Room * 2 end
        end
        list.n = list.n + 1
        list[list.n] = proj
    end

    Projectile = Class(ProjectileBeforeFixes) {
        OnCreate = function(self, inWater)
            ProjectileBeforeFixes.OnCreate(self, inWater)
            Track(self)
        end,

        OnImpact = function(self, targetType, targetEntity)
            self.ReforgedSplashShift = SplashShift(self, targetType, targetEntity)
            self.ReforgedImpactType = targetType
            if not self.ReforgedRings then
                return ProjectileBeforeFixes.OnImpact(self, targetType, targetEntity)
            end
            Shields = Shields or import('/lua/shield.lua')
            return Shields.ReforgedNukeImpact(self, ProjectileBeforeFixes.OnImpact, targetType, targetEntity)
        end,

        -- (the original's DoDamage reads the splash centre from GetPosition: for this one call the shell answers
        -- with the moved centre)
        DoDamage = function(self, instigator, damageData, targetEntity)
            local shift = self.ReforgedSplashShift
            local p = self:GetPosition()
            if not shift then
                ProjectileBeforeFixes.DoDamage(self, instigator, damageData, targetEntity)
                FellTrees(self, instigator, damageData, p)
                return
            end
            self.ReforgedSplashShift = nil
            local at = Vector(p[1] + shift[1], p[2] + shift[2], p[3] + shift[3])
            self.GetPosition = function() return at end
            ProjectileBeforeFixes.DoDamage(self, instigator, damageData, targetEntity)
            self.GetPosition = nil
            FellTrees(self, instigator, damageData, at)
        end,
    }
end
