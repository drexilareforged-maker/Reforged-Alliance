-- [reforged-weapons] (2026-12-11, builder tgt) Speed when submerged, package "units-subspeed": joined to the end of
-- this unit's script in a Reforged game only. The Seraphim destroyer takes its Physics.SubSpeedMultiplier the moment it
-- is finished, whatever its vertical state (it dives at once: the original's script orders the dive there); after that
-- the package's Unit.lua sets it at each dive and back to 1 at the surface.
-- (wrapped under its own name, so a later hook package that wraps XSS0201 builds on this one)
do
    local XSS0201BeforeSubSpeed = XSS0201

    XSS0201 = Class(XSS0201BeforeSubSpeed) {
        OnStopBeingBuilt = function(self, builder, layer)
            XSS0201BeforeSubSpeed.OnStopBeingBuilt(self, builder, layer)
            local ph = self:GetBlueprint().Physics
            local m = ph and ph.SubSpeedMultiplier
            if type(m) == 'number' and not self.Dead and not self:BeenDestroyed() then self:SetSpeedMult(m) end
        end,
    }
end
TypeClass = XSS0201
