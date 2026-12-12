-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-540, 541) Reforged games only (a Reforged hook, package
-- "fixes": joined to the end of /lua/sim/defaultweapons.lua after the packages before it in name order). The weapon
-- classes of every faction are made from this module's DefaultProjectileWeapon after it loads, so the class below
-- takes its place; the beam class's own charge calls this module's DefaultProjectileWeapon by name, so it gets it too.
--
-- F-sim-540: a weapon that charges from the economy (EnergyRequired and EnergyDrainPerSecond) begins its charge in its
-- idle state, which runs from the unit's creation: a structure or unit still being built drew the charge from its
-- army's economy. Here the charge waits while the unit is not finished (the weapon is marked ReforgedDrainHeld); the
-- unit starts it when it is finished (lua/sim/Unit.lua of this package, OnStopBeingBuilt).
--
-- F-sim-541: an overcharge weapon cannot fire while its unit's overcharge is paused (the pause after each overcharge
-- shot). The engine's overcharge order waits while the weapon cannot fire, then fires once and ends; the commander's
-- overcharge skipped its shot in the pause, so of several overcharge orders queued only the first fired. Now each
-- queued order waits out the pause and fires.
do
    local WeaponBeforeFixes = DefaultProjectileWeapon

    DefaultProjectileWeapon = Class(WeaponBeforeFixes) {
        StartEconomyDrain = function(self)
            local u = self.unit
            if u and not u:BeenDestroyed() and (u:GetFractionComplete() < 1 or u:IsUnitState('BeingBuilt')) then
                self.ReforgedDrainHeld = true
                return
            end
            return WeaponBeforeFixes.StartEconomyDrain(self)
        end,

        CanWeaponFire = function(self)
            local u = self.unit
            if u and not u.Dead and not u:BeenDestroyed() and u.IsOverchargePaused
                and self:GetBlueprint().OverChargeWeapon and u:IsOverchargePaused() then
                return false
            end
            return WeaponBeforeFixes.CanWeaponFire(self)
        end,
    }
end
