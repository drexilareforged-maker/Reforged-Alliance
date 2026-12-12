-- [reforged-rules] (2026-12-11, builder fact) F-sim-385 the Mercy (clean-room sim.md group D), package
-- "unit-abilities": joined to the end of this unit's script in a Reforged game only. Its suicide weapon is armed only
-- while it is attacking, patrolling, guarding, being captured or being reclaimed, checked every (the weapon's
-- TargetCheckInterval x 10 + 1) ticks (at most every 11: the original's interval is 999999 s).
do
    local Base = TypeClass
    local UnitModule = import('/lua/sim/Unit.lua')
    local Armed = { 'Attacking', 'Patrolling', 'Guarding', 'BeingCaptured', 'BeingReclaimed' }
    TypeClass = Class(Base) {
        OnStopBeingBuilt = function(self, builder, layer)
            Base.OnStopBeingBuilt(self, builder, layer)
            local interval = 1
            for _, w in self:GetBlueprint().Weapon or {} do
                if w.Label == 'Suicide' and w.TargetCheckInterval then interval = w.TargetCheckInterval end
            end
            UnitModule.ReforgedSuicideArming(self, 'Suicide', Armed, math.min(math.floor(interval * 10) + 1, 11))
        end,
    }
end
