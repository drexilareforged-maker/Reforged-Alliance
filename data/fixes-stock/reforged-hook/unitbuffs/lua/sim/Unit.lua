-- [supcom-fork] (2026-12-12, builder fact) Stun immunity (the clean-room notes F-sim-334, clarifications.md R-q5
-- Q26b d). A Reforged hook (package "unitbuffs": joined to the end of /lua/sim/Unit.lua only in a Reforged game). A
-- unit whose script sets the field ImmuneToStun (a field on the unit, not in a blueprint; no unit of the game sets it,
-- it is there for mods) cannot be stunned: its SetStunned does nothing, which is also what the stun effect of a buff
-- calls, so that does nothing to it either.
do
    local Before = Unit

    Unit = Class(Before) {
        SetStunned = function(self, time, instigator)
            if self.ImmuneToStun then return end
            return Before.SetStunned(self, time, instigator)
        end,
    }
end
