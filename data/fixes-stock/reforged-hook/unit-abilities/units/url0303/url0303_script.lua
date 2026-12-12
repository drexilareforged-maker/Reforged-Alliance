-- [reforged-rules] (2026-12-11, builder fact) F-sim-385 the Loyalist's stun on death (clean-room sim.md group D;
-- clarifications.md section 6), package "unit-abilities": joined to the end of this unit's script in a Reforged game
-- only. Its death replaces the original's (an on-death buff and an EMP blast): after the unit's own death handling, a
-- red flash and no damage; every unit within a 3D sphere of the radius (the DamageRadius of a weapon labelled
-- DeathStun, else 10) that is MOBILE but not EXPERIMENTAL or COMMAND, not flying, and of neither its own nor an
-- allied army (neutral armies too), is stunned for 1.5 s.
do
    local Base = TypeClass
    local Parent = import('/lua/cybranunits.lua').CWalkingLandUnit
    local UnitModule = import('/lua/sim/Unit.lua')
    TypeClass = Class(Base) {
        OnKilled = function(self, instigator, kind, overkillRatio)
            Parent.OnKilled(self, instigator, kind, overkillRatio)
            CreateLightParticle(self, -1, -1, 24, 62, 'flare_lens_add_02', 'ramp_red_10')
            local radius = 10
            for _, w in self:GetBlueprint().Weapon or {} do
                if w.Label == 'DeathStun' and w.DamageRadius then radius = w.DamageRadius end
            end
            UnitModule.ReforgedDeathStun(self, radius, 1.5, categories.MOBILE,
                categories.EXPERIMENTAL + categories.COMMAND)
        end,
    }
end
