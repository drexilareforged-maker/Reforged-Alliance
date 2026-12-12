-- [reforged-weapons] (2026-12-11, builder tgt) The Mercy's missile (daa0206; clarifications.md Reader R-q3, Q14),
-- package "weapons-mercy": joined to the end of this shell's script in a Reforged game only.
--   1 tick after it is made the missile still releases 8 small missiles (AIFGuidedMissile02), 45 degrees apart, at
--   speed 20, each for a ground point on a circle of 0.7 x its damage radius about its target point. They carry no
--   damage (their own hook: a sound, a flash and a vision marker where they land). The missile itself is no longer
--   removed and its damage is no longer divided by 8: it flies on at its target and deals the whole weapon's damage
--   where it strikes (with the balance's 350 in 3.5, 6 pulses over 4 s: one area hit and 5 pulses, through the
--   weapons-dot package). proj.ReforgedChildren: the 8 small missiles.
-- (wrapped under its own name, so a later hook package that wraps AIFGuidedMissile builds on this one)
do
    local AIFGuidedMissileBeforeMercy = AIFGuidedMissile
    local RandF = import('/lua/utilities.lua').GetRandomFloat
    local Templates = import('/lua/EffectTemplates.lua')
    local CHILD = '/projectiles/AIFGuidedMissile02/AIFGuidedMissile02_proj.bp'

    local function Finite(x) return x == x and x > -1e30 and x < 1e30 end

    AIFGuidedMissile = Class(AIFGuidedMissileBeforeMercy) {
        SplitThread = function(self)
            local army = self:GetArmy()
            for _, v in Templates.AMercyGuidedMissileSplit do CreateEmitterOnEntity(self, army, v) end
            WaitSeconds(0.1)
            if self:BeenDestroyed() then return end
            local vx, vy, vz = self:GetVelocity()
            local count = 8
            local step = 2 * math.pi / count
            local start = RandF(0, step)
            local t = self:GetCurrentTargetPosition()
            local aim = t and Finite(t[1]) and Finite(t[3])
            local radius = 0.7 * ((self.DamageData and self.DamageData.DamageRadius) or 0)
            self.ReforgedChildren = {}
            for i = 0, count - 1 do
                local a = start + i * step
                local s, c = math.sin(a), math.cos(a)
                local child = self:CreateChildProjectile(CHILD)
                if child then
                    child:SetVelocity(vx + s * 0.4, vy * 0.8, vz + c * 0.4)
                    child:SetVelocity(20)
                    if aim then
                        local x, z = t[1] + s * radius, t[3] + c * radius
                        child:SetNewTargetGround({ x, GetSurfaceHeight(x, z), z })
                    end
                    table.insert(self.ReforgedChildren, child)
                end
            end
        end,
    }
end
TypeClass = AIFGuidedMissile
