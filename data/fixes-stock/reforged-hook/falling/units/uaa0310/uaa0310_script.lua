-- [reforged-weapons] (2026-12-11, builder tgt) F-sim-369 (clean-room sim.md group D), package "falling": joined to the
-- end of this unit's script in a Reforged game only. The CZAR's bones touching the terrain as it dies deal no damage
-- of their own any more (the original's 1000 in radius 5 at each of eight bones): its single crash
-- (/lua/defaultunits.lua ReforgedCrashImpact, the DeathImpact weapon's damage) is the first touch while it falls.
-- The explosions and debris stay.
-- (wrapped under its own name, so a later hook package that wraps UAA0310 builds on this one)
do
    local UAA0310BeforeFalling = UAA0310
    local explosion = import('/lua/defaultexplosions.lua')

    UAA0310 = Class(UAA0310BeforeFalling) {
        OnAnimTerrainCollision = function(self, bone, x, y, z)
            explosion.CreateDefaultHitExplosionAtBone(self, bone, 5.0)
            explosion.CreateDebrisProjectiles(self, explosion.GetAverageBoundingXYZRadius(self), { self:GetUnitSizes() })
            if self.ReforgedFalling then self:ReforgedCrashImpact('Terrain') end
        end,
    }
end
TypeClass = UAA0310
