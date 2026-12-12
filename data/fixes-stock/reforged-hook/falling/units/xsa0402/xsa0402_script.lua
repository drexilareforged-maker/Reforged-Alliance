-- [reforged-weapons] (2026-12-11, builder tgt) F-sim-369 (clean-room sim.md group D), package "falling": joined to the
-- end of this unit's script in a Reforged game only. The first of the Ahwassa's bones to touch the terrain while it
-- falls is its crash (/lua/defaultunits.lua ReforgedCrashImpact); each touch keeps its own damage and explosion, as
-- before (only the CZAR's are dropped).
-- (wrapped under its own name, so a later hook package that wraps XSA0402 builds on this one)
do
    local XSA0402BeforeFalling = XSA0402

    XSA0402 = Class(XSA0402BeforeFalling) {
        OnAnimTerrainCollision = function(self, bone, x, y, z)
            XSA0402BeforeFalling.OnAnimTerrainCollision(self, bone, x, y, z)
            if self.ReforgedFalling then self:ReforgedCrashImpact('Terrain') end
        end,
    }
end
TypeClass = XSA0402
