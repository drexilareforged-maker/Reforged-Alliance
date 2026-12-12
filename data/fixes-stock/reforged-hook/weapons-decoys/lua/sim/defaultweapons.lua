-- [reforged-weapons] (2026-12-11, builder tgt) Torpedo decoys (clean-room sim.md F-sim-361, its decoy half), a Reforged
-- hook (package "weapons-decoys": joined to the end of /lua/sim/defaultweapons.lua after the packages before it in name
-- order; only in a Reforged game).
--
--   A shell made by a weapon with a DepthCharge table carries ReforgedDecoyCap: the weapon's ReforgedMaxTorpedoes
--   (how many torpedoes one charge can turn), 3 when unset. The faction anti-torpedo weapons (TIFSmartCharge,
--   CIFSmartCharge, AIFSmartCharge) make their shell through this method and then give it its decoy, which reads the
--   number (the package's defaultantiprojectile.lua).
do
    local Base = DefaultProjectileWeapon

    DefaultProjectileWeapon = Class(Base) {
        CreateProjectileAtMuzzle = function(self, muzzle)
            local proj = Base.CreateProjectileAtMuzzle(self, muzzle)
            if proj and not proj:BeenDestroyed() then
                local bp = self:GetBlueprint()
                if bp.DepthCharge then proj.ReforgedDecoyCap = bp.ReforgedMaxTorpedoes or 3 end
            end
            return proj
        end,
    }
end
