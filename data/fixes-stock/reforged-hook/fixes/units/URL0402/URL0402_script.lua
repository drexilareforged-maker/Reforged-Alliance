-- [fixes] (2026-12-11, builder bugs2, fifth shift; clean-room sim.md F-sim-572) Reforged games only (a Reforged hook,
-- package "fixes": joined to the end of /units/URL0402/URL0402_script.lua). The Monkeylord's sonar worked on land as
-- well as on the sea floor. Here it is off on land and on on the sea floor, by a reason of its own in our intel
-- switches (/lua/sim/Unit.lua of the package "intel"), so the energy stall and the toggles still count as before.
do
    local Before = TypeClass

    TypeClass = Class(Before) {
        OnStopBeingBuilt = function(self, builder, layer)
            Before.OnStopBeingBuilt(self, builder, layer)
            if self.Dead then return end
            self.FixesLayerReady = true
            self:FixesLayerSonar(self:GetCurrentLayer())
        end,

        OnLayerChange = function(self, new, old)
            Before.OnLayerChange(self, new, old)
            if self.Dead or not self.FixesLayerReady then return end
            self:FixesLayerSonar(new)
        end,

        -- sonar off on land, on elsewhere (once each way)
        FixesLayerSonar = function(self, layer)
            local off = layer == 'Land'
            if off == (self.FixesSonarOffLand or false) then return end
            self.FixesSonarOffLand = off
            if self.DisableUnitIntel then
                if off then self:DisableUnitIntel('Sonar', 'layer') else self:EnableUnitIntel('Sonar', 'layer') end
            elseif off then
                self:DisableIntel('Sonar')
            else
                self:EnableIntel('Sonar')
            end
        end,
    }
    URL0402 = TypeClass
end
