-- [reforged-weapons] (2026-12-11, builder tgt) Speed when submerged (clean-room balance.md: the Seraphim destroyer
-- xss0201 0.9 and the mobile sonar xsb3202 0.6; clarifications.md Reader R-q3, Q15), a Reforged hook (package
-- "units-subspeed": joined to the end of /lua/sim/Unit.lua after the packages before it in name order; only in a
-- Reforged game).
--
--   A unit whose blueprint has Physics.SubSpeedMultiplier takes that speed multiplier when the engine reports the
--   vertical motion Down (it starts to dive) and goes back to 1 at Top (fully surfaced); Up and Bottom change nothing,
--   so the slow speed holds from the start of the dive until the surface is reached. The engine applies a multiplier
--   below 1 as the original's engine does. Units without the field are not touched. (The destroyer's own hook in
--   this package also sets the multiplier the moment it is finished.)
do
    local UnitBeforeSubSpeed = Unit

    Unit = Class(UnitBeforeSubSpeed) {
        OnMotionVertEventChange = function(self, new, old)
            UnitBeforeSubSpeed.OnMotionVertEventChange(self, new, old)
            if new ~= 'Down' and new ~= 'Top' then return end
            local ph = self:GetBlueprint().Physics
            local m = ph and ph.SubSpeedMultiplier
            if type(m) ~= 'number' or self.Dead or self:BeenDestroyed() then return end
            if new == 'Down' then
                self:SetSpeedMult(m)
            else
                self:SetSpeedMult(1)
            end
        end,
    }
end
