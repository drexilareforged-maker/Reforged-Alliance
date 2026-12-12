-- [supcom-fork] (2026-12-11, builder fact) A factory killed while building (the clean-room notes F-sim-315). A Reforged
-- hook (package "unfinished": joined to the end of /lua/sim/Unit.lua only in a Reforged game, after the packages
-- before it in name order, so after "fixes", whose factory death lets go of the unfinished unit and kills it in the
-- factory's killer's name). Unit becomes a class of its own made from the one it finds.
--   * When a factory dies with a unit it has not finished, the factory's killer (a live unit of an enemy army) is
--     credited the unit's mass cost times its health share as veterancy (the balance's mass veterancy), as for a
--     mobile factory's unit (F-sim-375).
--   * Not when the unfinished unit itself was damaged by enemies: its own death then shares its worth among them (the
--     balance's rule), and the credit would count twice.
--   * The rest is done before this package: "fixes" lets the unit go (a ship sinks) and kills it, "wrecks" keeps its
--     death going, and the balance's wreck rule leaves a wreck when it was at least half built.
do
    local Before = Unit

    Unit = Class(Before) {
        OnKilled = function(self, instigator, type, overkillRatio)
            local worth = 0
            local u = self.UnitBeingBuilt
            if u and EntityCategoryContains(categories.FACTORY, self) and not u.Dead and not u:BeenDestroyed()
                and u:GetFractionComplete() < 1 and not u.ReforgedDamagers then
                local max = u:GetMaxHealth() or 0
                if max > 0 then worth = (u:GetBlueprint().Economy.BuildCostMass or 0) * (u:GetHealth() or 0) / max end
            end
            local r = Before.OnKilled(self, instigator, type, overkillRatio)
            if worth > 0 and instigator and IsUnit(instigator) and not instigator:BeenDestroyed() and not instigator.Dead
                and IsEnemy(self:GetArmy(), instigator:GetArmy()) and instigator.ReforgedAddVetMass then
                instigator:ReforgedAddVetMass(worth)
            end
            return r
        end,
    }
end
