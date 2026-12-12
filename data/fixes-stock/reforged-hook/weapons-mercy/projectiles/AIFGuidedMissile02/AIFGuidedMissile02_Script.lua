-- [reforged-weapons] (2026-12-11, builder tgt) The Mercy's small missiles (clarifications.md Reader R-q3, Q14),
-- package "weapons-mercy": joined to the end of this shell's script in a Reforged game only. Made by the Mercy's
-- missile with no damage of their own, so where one lands there is only its sound and flash, and its army sees radius
-- 12 there for 10 seconds (a vision marker, proj.ReforgedVision). Then it is gone, as before.
-- (wrapped under its own name, so a later hook package that wraps AIFGuidedMissile02 builds on this one)
do
    local AIFGuidedMissile02BeforeMercy = AIFGuidedMissile02
    local VizMarker = nil

    AIFGuidedMissile02 = Class(AIFGuidedMissile02BeforeMercy) {
        OnImpact = function(self, targetType, targetEntity)
            if not self.ReforgedVision then
                local p = self:GetPosition()
                VizMarker = VizMarker or import('/lua/sim/VizMarker.lua').VizMarker
                self.ReforgedVision = VizMarker { X = p[1], Z = p[3], Radius = 12, LifeTime = 10, Army = self:GetArmy(),
                                                  Omni = false, Radar = false, Vision = true, WaterVision = false }
            end
            return AIFGuidedMissile02BeforeMercy.OnImpact(self, targetType, targetEntity)
        end,
    }
end
TypeClass = AIFGuidedMissile02
