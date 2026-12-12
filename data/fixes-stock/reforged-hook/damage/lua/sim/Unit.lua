-- [reforged-weapons] (2026-12-11, builder tgt) Dying units stop blocking shots (clean-room sim.md F-sim-351), a
-- Reforged hook (package "damage": joined to the end of /lua/sim/Unit.lua, only in a Reforged game). A unit sets its
-- DisallowCollisions at its death, every death (sinking ships and falling aircraft too): from then on shells and beams
-- pass through it (Unit.OnCollisionCheck / OnCollisionCheckWeapon, the original's test), and an impact already
-- registered on it does nothing (the package's Projectile.lua). The original set the flag only on units a Seraphim
-- factory was building.
do
    local UnitBeforeDamage = Unit

    Unit = Class(UnitBeforeDamage) {
        OnKilled = function(self, instigator, type, overkillRatio)
            self.DisallowCollisions = true
            return UnitBeforeDamage.OnKilled(self, instigator, type, overkillRatio)
        end,
    }
end
