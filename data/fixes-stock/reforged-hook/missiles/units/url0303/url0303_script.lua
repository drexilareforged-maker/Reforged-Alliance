-- [reforged-weapons] (2026-12-11, builder bal) The Loyalist's missile redirect is its weapon MissileRedirect now
-- (clean-room sim.md F-sim-362; the package's /lua/sim/Unit.lua), a Reforged hook (package "missiles": joined to the end
-- of this unit's script in a Reforged game only). The original's redirect sphere (made when the unit is finished) is
-- not made any more: the unit's finish is its base class's, and it notes it is complete (UnitComplete), as the
-- original did.
do
    local Base = TypeClass
    local Parent = import('/lua/cybranunits.lua').CWalkingLandUnit
    TypeClass = Class(Base) {
        OnStopBeingBuilt = function(self, builder, layer)
            Parent.OnStopBeingBuilt(self, builder, layer)
            self.UnitComplete = true
        end,
    }
end
