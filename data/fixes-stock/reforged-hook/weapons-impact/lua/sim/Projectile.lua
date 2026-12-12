-- [reforged-weapons] (2026-12-11, builder tgt) Impact bookkeeping (clean-room sim.md F-sim-358), a Reforged hook
-- (package "weapons-impact": joined to the end of /lua/sim/Projectile.lua after the packages before it in name order;
-- only in a Reforged game).
--
--   * Interceptor credit: a shell killed by damage (its OnKilled from OnDamage) adds 1 to the KILLS of the unit that
--     killed it (a missile defense's kill count rises with each missile it shoots down; no veterancy from it).
--   * Reports for an AI: the shell's launcher, if it still exists and has a method ReforgedOnShellEvent, hears
--     ('intercepted', shell, killer) when the shell is killed, and ('impact', shell, targetType) when a TACTICAL or
--     STRATEGIC missile strikes the ground or a shield. Nothing has such a method yet.
--   Already so without this package: the splash centre moved on by one tick of the struck unit's velocity (the "fixes"
--   package's F-sim-601); child shells take their parent's launcher (the engine's CreateChildProjectile); a shell not
--   destroyed on impact lives on only when it struck an anti-missile shell (the original's).
do
    local Before = Projectile
    local Has = EntityCategoryContains
    local Reported = { Terrain = true, Shield = true }

    local function Tell(launcher, kind, a, b)
        if launcher and not launcher:BeenDestroyed() and launcher.ReforgedOnShellEvent then
            launcher:ReforgedOnShellEvent(kind, a, b)
        end
    end

    Projectile = Class(Before) {
        OnKilled = function(self, instigator, type, overkillRatio)
            if not self.ReforgedCounted and instigator and IsUnit(instigator) and not instigator:BeenDestroyed() then
                self.ReforgedCounted = true
                local kills = instigator:GetStat('KILLS', 0)
                instigator:SetStat('KILLS', ((kills and kills.Value) or 0) + 1)
                Tell(self:GetLauncher(), 'intercepted', self, instigator)
            end
            return Before.OnKilled(self, instigator, type, overkillRatio)
        end,

        OnImpact = function(self, targetType, targetEntity)
            if Reported[targetType] and (Has(categories.TACTICAL, self) or Has(categories.STRATEGIC, self)) then
                Tell(self:GetLauncher(), 'impact', self, targetType)
            end
            return Before.OnImpact(self, targetType, targetEntity)
        end,
    }
end
