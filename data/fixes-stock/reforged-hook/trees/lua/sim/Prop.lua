-- [supcom-fork] (2026-12-12, builder fact) Prop placement and reclaim time (the clean-room notes F-sim-321). A Reforged
-- hook (package "trees": joined to the end of /lua/sim/Prop.lua only in a Reforged game, after the engine's script
-- fixes and the packages before it in name order). Prop becomes a class of its own made from what it is, before
-- wreckage.lua and proptree.lua make Wreckage, Tree and TreeGroup from it, so they have it too.
--   * A prop made below the terrain is moved up onto it.
--   * Reclaim time: the prop's time multiplier x the larger of its maximum mass and maximum energy, / the
--     reclaimer's build rate / 10 seconds, at least 0.0001. The maximum values, not what is left, set the speed; the
--     amounts given are what the prop holds now. One multiplier: the prop's mass time multiplier (a wreck's two are
--     the same). The original took the larger of two times worked out from the values left.
--   * ReforgedReclaimLeft(prop): the part of the prop's value still there, health / max health x the part not yet
--     reclaimed (the engine's fraction). The tree groups' split (/lua/proptree.lua's hook) shares it out.
--   The prop's health (the larger of 50 and twice its mass) is the blueprint layer's (rules/64-prop-health.lua).
do
    function ReforgedReclaimLeft(prop)
        local max = prop:GetMaxHealth()
        local h = (max and max > 0) and math.min(1, math.max(0, prop:GetHealth() / max)) or 1
        local f = prop:GetFractionComplete()
        if type(f) ~= 'number' or f > 1 then f = 1 end
        if f < 0 then f = 0 end
        return h * f
    end

    local PropBeforeTrees = Prop
    Prop = Class(PropBeforeTrees) {
        OnCreate = function(self)
            PropBeforeTrees.OnCreate(self)
            if self:BeenDestroyed() then return end
            local x, y, z = self:GetPositionXYZ()
            local ground = GetTerrainHeight(x, z)
            if y < ground then
                self:SetPosition(Vector(x, ground, z), true)
                self.CachePosition = self:GetPosition()
            end
        end,

        GetReclaimCosts = function(self, reclaimer)
            local rate = reclaimer and reclaimer:GetBuildRate() or 0
            if not (rate > 0) then return PropBeforeTrees.GetReclaimCosts(self, reclaimer) end
            local most = math.max(self.MaxMassReclaim or 0, self.MaxEnergyReclaim or 0)
            local time = (self.ReclaimTimeMassMult or 1) * most / rate / 10
            if time < 0.0001 then time = 0.0001 end
            return time, self.EnergyReclaim or 0, self.MassReclaim or 0
        end,
    }
end
