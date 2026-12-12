-- [fixes] (2026-12-11, builder bugs2, fifth shift; clean-room sim.md F-sim-553) Reforged games only (a Reforged hook,
-- package "fixes": joined to the end of /lua/cybranunits.lua). A Megalith's egg hatches its unit the moment it is
-- finished, then opens, sinks and goes; meanwhile it could still be reclaimed for its full value, or killed for a
-- wreck, on top of the unit it had already given. Here a hatched egg cannot be reclaimed and leaves no wreck.
do
    local Before = CConstructionEggUnit

    CConstructionEggUnit = Class(Before) {
        OnStopBeingBuilt = function(self, builder, layer)
            self.FixesHatched = true
            self:SetReclaimable(false)
            return Before.OnStopBeingBuilt(self, builder, layer)
        end,

        CreateWreckage = function(self, overkillRatio)
            if self.FixesHatched then return end
            return Before.CreateWreckage(self, overkillRatio)
        end,
    }
end
