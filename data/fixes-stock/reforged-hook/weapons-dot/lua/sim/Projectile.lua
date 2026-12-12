-- [reforged-weapons] (2026-12-11, builder tgt) Damage over time with an impact hit and an optional delayed first pulse
-- (clean-room sim.md F-sim-346), a Reforged hook (package "weapons-dot": joined to the end of /lua/sim/Projectile.lua
-- after the packages before it in name order; only in a Reforged game).
--
--   A shell's impact deals Damage + the weapon's ReforgedInitialDamage at once (only the initial damage when
--   ReforgedDelayFirstPulse is set). With DoTTime > 0, DoTPulses - 1 further pulses of Damage follow (all DoTPulses with
--   the delay flag), DoTTime / their number apart, so the last one lands DoTTime after the impact (the package's
--   defaultdamage.lua thread). Area pulses strike the impact's centre (the "fixes" package's led centre when it moved
--   it, ReforgedSplashShift); single-target pulses follow the struck unit and stop when it is gone. Without the two
--   fields the total is the original's (DoTPulses x Damage). The impact hit goes through the shell's DoDamage as before
--   (splash centre, tree felling and the rest of the packages before this one), as a hit without damage over time.
--   Child shells (PassDamageData) keep the two fields. A delay flag on a weapon without DoTTime is ignored.
--   Used by the Mercy's poison (daa0206), the Janus and Scorcher napalm (dea0202, uea0103) and the Ahwassa (xsa0402).
do
    local ProjectileBeforeDot = Projectile
    local DefaultDamage = import('/lua/sim/defaultdamage.lua')

    Projectile = Class(ProjectileBeforeDot) {
        PassDamageData = function(self, damageData)
            ProjectileBeforeDot.PassDamageData(self, damageData)
            self.DamageData.ReforgedInitialDamage = damageData.ReforgedInitialDamage
            self.DamageData.ReforgedDelayFirstPulse = damageData.ReforgedDelayFirstPulse
        end,

        DoDamage = function(self, instigator, damageData, targetEntity)
            local dot = damageData.DoTTime
            local hasDot = dot and dot > 0
            local initial = damageData.ReforgedInitialDamage or 0
            if not hasDot and initial == 0 then
                return ProjectileBeforeDot.DoDamage(self, instigator, damageData, targetEntity)
            end
            local damage = damageData.DamageAmount or 0
            local delay = hasDot and damageData.ReforgedDelayFirstPulse == true
            local radius = damageData.DamageRadius
            -- (the impact's centre, read before the hit: the "fixes" package clears its shift in its DoDamage)
            local p = self:GetPosition()
            local shift = self.ReforgedSplashShift
            local at = shift and Vector(p[1] + shift[1], p[2] + shift[2], p[3] + shift[3]) or Vector(p[1], p[2], p[3])
            local impact = delay and initial or (damage + initial)
            if impact > 0 then
                local once = table.copy(damageData)
                once.DamageAmount = impact
                once.DoTTime = nil
                once.DoTPulses = nil
                once.ReforgedInitialDamage = nil
                once.ReforgedDelayFirstPulse = nil
                ProjectileBeforeDot.DoDamage(self, instigator, once, targetEntity)
            end
            if not hasDot or damage <= 0 then return end
            local count = (damageData.DoTPulses or 1) - (delay and 0 or 1)
            if count < 1 then return end
            -- (the pulses are counted from this tick, the impact's)
            local start = GetGameTick()
            if radius and radius > 0 then
                ForkThread(DefaultDamage.AreaDoTThread, instigator, at, count, dot / count, radius, damage,
                    damageData.DamageType, damageData.DamageFriendly, start)
            elseif targetEntity then
                ForkThread(DefaultDamage.UnitDoTThread, instigator, targetEntity, count, dot / count, damage,
                    damageData.DamageType, damageData.DamageFriendly, start)
            end
        end,
    }
end
