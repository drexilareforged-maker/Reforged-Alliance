-- [reforged-rules] (2026-12-11, builder fact) F-sim-389 (clean-room sim.md group D), package "unit-abilities": joined to
-- the end of this unit's script in a Reforged game only. Its radar stealth (RULEUTC_StealthToggle) starts off for a human player and on
-- for an AI (/lua/sim/Unit.lua ReforgedIntelToggleStart; a unit without that button is left as it is).
do
    local Base = TypeClass
    TypeClass = Class(Base) {
        OnStopBeingBuilt = function(self, builder, layer)
            Base.OnStopBeingBuilt(self, builder, layer)
            import('/lua/sim/Unit.lua').ReforgedIntelToggleStart(self, 'RULEUTC_StealthToggle')
        end,
    }
end
