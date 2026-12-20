-- [supcom-fork] (2026-12-12, builder fact) Capturing and unfinished units (the clean-room notes F-sim-303,
-- clarifications R-q4 Q17 b). A Reforged hook (package "capture": joined to the end of /lua/sim/Unit.lua only in a
-- Reforged game, after the packages before it in name order).
--   * The engine asks the captor's GetCaptureCosts for the target and then for every unit attached to it, and adds the
--     results. An unfinished unit (a factory's unit on its pad, a transport's unfinished cargo) now adds nothing, so a
--     factory costs the same to capture whatever it was building; a target that is not a unit costs nothing too.
--   * The order's own target (the captor's focus) keeps the cost of the formula, finished or not: an unfinished unit
--     may be captured as before, at its blueprint's price (what the engine does with a zero-cost target of its own is
--     not settled, so none is given).
--   * Not here (the engine's): several captors of one target sharing the highest progress (the engine keeps each
--     captor's progress in its task; a script's SetWorkProgress only shows a value).
--   * (aibug1, 2026-12-19) A captor whose army has been defeated may still finish a capture in the moments after the
--     defeat (a survival map defeats every army at once; the units of a defeated army go on for a while). The game's
--     own OnCaptured then hands the target over with TransferUnitsOwnership, which gives nothing back for a defeated
--     receiver, and counts that nothing with table.getn: a script error ('bad argument #1 to getn (table expected,
--     got nil)', unit.lua line 598) each time. Now the target stays with its own army, as it did, and the captor's orders
--     are cleared: no script error. (A defeated army's AI may order the capture again until its units are gone; each
--     round ends the same way.)
do
    local Before = Unit

    Unit = Class(Before) {
        GetCaptureCosts = function(self, target)
            if not target or not IsUnit(target) then return 0, 0, 0 end
            if target:GetFractionComplete() < 1 and self:GetFocusUnit() ~= target then return 0, 0, 0 end
            return Before.GetCaptureCosts(self, target)
        end,

        OnCaptured = function(self, captor)
            if self and not self:IsDead() and captor and not captor:IsDead() then
                local brain = captor:GetAIBrain()
                if brain and brain:IsDefeated() then
                    IssueClearCommands({ captor })
                    return
                end
            end
            return Before.OnCaptured(self, captor)
        end,
    }
end
