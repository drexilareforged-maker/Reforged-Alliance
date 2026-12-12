-- [reforged-weapons] (2026-12-11, builder tgt) Damage over time with an impact hit (clean-room sim.md F-sim-346), a
-- Reforged hook (package "weapons-dot": joined to the end of /lua/sim/weapon.lua after the packages before it in name
-- order; only in a Reforged game).
--
--   The damage table a weapon hands its shells carries two weapon blueprint fields (both optional):
--     ReforgedInitialDamage    damage added to the impact hit (default 0);
--     ReforgedDelayFirstPulse  true: the impact deals only the initial damage and every DoTPulses pulse comes later.
--   The package's Projectile.lua passes them on to child shells and deals them.
do
    local WeaponBeforeDot = Weapon

    Weapon = Class(WeaponBeforeDot) {
        GetDamageTable = function(self)
            local t = WeaponBeforeDot.GetDamageTable(self)
            local bp = self:GetBlueprint()
            t.ReforgedInitialDamage = bp.ReforgedInitialDamage
            t.ReforgedDelayFirstPulse = bp.ReforgedDelayFirstPulse
            return t
        end,
    }
end
