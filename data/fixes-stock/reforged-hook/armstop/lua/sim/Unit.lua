-- [supcom-fork] (2026-12-12, builder fact) Builders stop moving when they start to build (the clean-room notes
-- F-sim-300). A Reforged hook (package "armstop": joined to the end of /lua/sim/Unit.lua only in a Reforged game,
-- after the packages before it in name order). When a unit's arm is made ready for a build, repair, reclaim or
-- capture while the unit is still moving, its navigator's move is aborted, so it works standing where it is; its next
-- order moves it again. The original left the stop to the engine, and a move the order did not replace (one given to
-- the navigator alone, or one left by an order the engine turned down) kept the unit sliding while it built.
do
    local Before = Unit

    Unit = Class(Before) {
        OnPrepareArmToBuild = function(self)
            local r = Before.OnPrepareArmToBuild(self)
            if not self.Dead and self:IsMoving() then
                local nav = self:GetNavigator()
                if nav then nav:AbortMove() end
            end
            return r
        end,
    }
end
