-- [reforged-weapons] (2026-12-11, builder tgt) Torpedo decoys: enemies only, limited catches (clean-room sim.md
-- F-sim-361, its decoy half; balance.md 4.3 "torpedo defence counts"), a Reforged hook (package "weapons-decoys": joined
-- to the end of /lua/defaultantiprojectile.lua; only in a Reforged game).
--
--   A depth-charge decoy (DepthCharge, the sphere an anti-torpedo charge carries) turns onto its charge only TORPEDO
--   shells of an army that is an enemy of its own (the original: any other army, allies included), and at most
--   ReforgedDecoyCap of them (the weapon's ReforgedMaxTorpedoes, set on the charge by the package's defaultweapons.lua;
--   3 when the weapon has none). A torpedo turned by any decoy is not caught again and does not count twice.
--   The Aeon flares (the Flare class here) are not this package's.
do
    local DepthChargeBeforeDecoys = DepthCharge
    local Has = EntityCategoryContains

    DepthCharge = Class(DepthChargeBeforeDecoys) {
        OnCreate = function(self, spec)
            DepthChargeBeforeDecoys.OnCreate(self, spec)
            local owner = spec.Owner
            self.ReforgedCap = (owner and owner.ReforgedDecoyCap) or 3
            self.ReforgedCaught = 0
        end,

        OnCollisionCheck = function(self, other)
            if self.ReforgedCaught < self.ReforgedCap and not other.ReforgedDecoyed and Has(categories.TORPEDO, other)
                and IsEnemy(self:GetArmy(), other:GetArmy()) then
                other.ReforgedDecoyed = true
                self.ReforgedCaught = self.ReforgedCaught + 1
                other:SetNewTarget(self.Owner)
            end
            return false
        end,
    }
end
