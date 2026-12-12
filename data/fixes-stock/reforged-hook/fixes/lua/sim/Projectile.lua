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
do
    local ProjectileBeforeFixes = Projectile
    local Shields = nil
    local UnitHits = { Unit = true, UnitAir = true, UnitUnderwater = true, Shield = true }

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

    Projectile = Class(ProjectileBeforeFixes) {
        OnImpact = function(self, targetType, targetEntity)
            self.ReforgedSplashShift = SplashShift(self, targetType, targetEntity)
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
            if not shift then
                return ProjectileBeforeFixes.DoDamage(self, instigator, damageData, targetEntity)
            end
            self.ReforgedSplashShift = nil
            local p = self:GetPosition()
            local at = Vector(p[1] + shift[1], p[2] + shift[2], p[3] + shift[3])
            self.GetPosition = function() return at end
            ProjectileBeforeFixes.DoDamage(self, instigator, damageData, targetEntity)
            self.GetPosition = nil
        end,
    }
end
