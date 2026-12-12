-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-522) Reforged games only (a Reforged hook, package
-- "fixes"). The Megalith's death thread deals its own area damage (DamageArea, the blueprint's death weapon values)
-- whatever its state, so one killed while it was still being built set off the full blast in the base or factory that
-- built it. Here the blast is dealt only by a Megalith at least 99 % built. The death thread
-- looks DamageArea up in this script's own module, so the module gets its own DamageArea, which holds back the dying
-- unit's blast below that share and passes everything else to the engine's.
do
    local DamageAreaOfGame = DamageArea
    local built = 0.99
    DamageArea = function(instigator, position, radius, damage, kind, friendly)
        if type(instigator) == 'table' and instigator.GetFractionComplete and instigator.BeenDestroyed
            and not instigator:BeenDestroyed() and instigator:GetFractionComplete() < built then
            return
        end
        return DamageAreaOfGame(instigator, position, radius, damage, kind, friendly)
    end
end

-- [fixes] (2026-12-11, builder bugs2, fifth shift; clean-room sim.md F-sim-572) The Megalith's sonar worked on land as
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
    XRL0403 = TypeClass
end
