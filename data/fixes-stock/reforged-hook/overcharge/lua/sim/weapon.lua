-- [reforged-rules] (2026-12-11, builder bal) Automatic overcharge's part of the weapons (clean-room F-sim-214), a
-- Reforged hook (package "overcharge": joined to the end of /lua/sim/weapon.lua only in a Reforged game, after the
-- "balance" package's):
--   - every weapon notes whether it is on (self.ReforgedOn), which the automatic overcharge reads of the manual one;
--   - a change of the manual overcharge's range (an upgrade's ChangeMaxRadius) changes the automatic one's too: to the
--     same range, or back to its own when the manual one goes back to its own (self.ReforgedRadius: the range now).
do
    local WeaponBeforeAutoOC = Weapon

    Weapon = Class(WeaponBeforeAutoOC) {
        SetEnabled = function(self, on)
            self.ReforgedOn = on and true or false
            return WeaponBeforeAutoOC.SetEnabled(self, on)
        end,

        ChangeMaxRadius = function(self, radius)
            local r = WeaponBeforeAutoOC.ChangeMaxRadius(self, radius)
            self.ReforgedRadius = radius
            local bp = self:GetBlueprint()
            if bp.Label == 'OverCharge' and self.unit then
                local auto = self.unit:GetWeaponByLabel('AutoOverCharge')
                if auto and auto ~= self then
                    if radius == bp.MaxRadius then
                        auto:ChangeMaxRadius(auto:GetBlueprint().MaxRadius)
                    else
                        auto:ChangeMaxRadius(radius)
                    end
                end
            end
            return r
        end,
    }
end
