-- [reforged-rules] (2026-12-11, builder fact) F-sim-388 (clean-room sim.md group D), package "unit-modes": joined to
-- the end of this unit's script in a Reforged game only. The Salem's stay-in-water switch (the weapon toggle, bit 1;
-- its blueprint half: rules/55-unit-modes.lua). The game's own class wrapped under its own name; its walking, its
-- transform (immobile meanwhile, the land speed, the collision box of each mode) and its deaths stay as they were.
--   * On: the unit moves on its water-only alternate footprint (the engine's ForceAltFootprint), so it keeps to
--     water deep enough for it and goes around land. Off: it walks onto land again as before.
--   * A player's Salem finished on the water starts with it on; an AI's, and one finished on land, with it off.
--   * Turned on while the unit is on land, it is cleared at once.
--   * Its sonar works on the water only: off on land (a reason of its own in our intel switches, /lua/sim/Unit.lua of
--     the package "intel"), back when it is on the water again.
do
    local Base = URS0201

    URS0201 = Class(Base) {
        OnStopBeingBuilt = function(self, builder, layer)
            Base.OnStopBeingBuilt(self, builder, layer)
            -- (the layer's sonar from now on: a layer change while it was made, before the game's own start of its
            -- intel here, is not counted)
            self.ReforgedLayerReady = true
            self:ReforgedLayerSonar(self:GetCurrentLayer())
            local brain = self:GetAIBrain()
            if brain and brain.BrainType == 'Human' and self:GetCurrentLayer() == 'Water' then
                self:SetScriptBit('RULEUTC_WeaponToggle', true)
            end
        end,

        OnScriptBitSet = function(self, bit)
            Base.OnScriptBitSet(self, bit)
            if bit ~= 1 then return end
            if self:GetCurrentLayer() == 'Land' then
                self:SetScriptBit('RULEUTC_WeaponToggle', false)
                return
            end
            self:ForceAltFootprint(true)
        end,

        OnScriptBitClear = function(self, bit)
            Base.OnScriptBitClear(self, bit)
            if bit ~= 1 then return end
            self:ForceAltFootprint(false)
        end,

        OnLayerChange = function(self, new, old)
            Base.OnLayerChange(self, new, old)
            if self.Dead or not self.ReforgedLayerReady then return end
            self:ReforgedLayerSonar(new)
        end,

        -- sonar off on land, on elsewhere (once each way)
        ReforgedLayerSonar = function(self, layer)
            local off = layer == 'Land'
            if off == (self.ReforgedSonarOffLand or false) then return end
            self.ReforgedSonarOffLand = off
            if self.DisableUnitIntel then
                if off then self:DisableUnitIntel('Sonar', 'layer') else self:EnableUnitIntel('Sonar', 'layer') end
            elseif off then
                self:DisableIntel('Sonar')
            else
                self:EnableIntel('Sonar')
            end
        end,
    }
    TypeClass = URS0201
end
