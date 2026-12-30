-- Reforged Survival (ours, 2026-12-29; TODO 270): an enemy that hits a bubble shield of the player's does harm (rsurv_mode.lua StandStill;
-- the units themselves and personal shields: lua/sim/Unit.lua of this package). The mode off: nothing changes.
do
    local function Harmed(base)
        return Class(base) {
            OnDamage = function(self, instigator, amount, vector, type)
                if instigator and instigator.ReforgedWave and amount > 0 and self.Owner and not self.Owner.ReforgedWave then instigator.rsHarm = GetGameTick() end
                return base.OnDamage(self, instigator, amount, vector, type)
            end,
        }
    end

    Shield = Harmed(Shield)
    AntiArtilleryShield = Harmed(AntiArtilleryShield)
end
