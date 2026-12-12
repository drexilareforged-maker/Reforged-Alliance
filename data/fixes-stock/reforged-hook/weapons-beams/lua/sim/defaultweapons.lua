-- [reforged-weapons] (2026-12-11, builder tgt) Continuous beams stop after losing their target (clean-room sim.md
-- F-sim-364), a Reforged hook (package "weapons-beams": joined to the end of /lua/sim/defaultweapons.lua after the
-- packages before it in name order; only in a Reforged game). The beam weapons of every faction are made from this
-- module's DefaultBeamWeapon after it loads, so the class below takes its place.
--
--   * A continuous beam (BeamLifetime 0) whose weapon has had no target for 11 ticks switches all its beams off; a
--     target in between keeps them on (the next shot switches them on again). The unit's Hold Fire counts as no
--     target. This takes the place of the original's hold-fire watcher, which switched the beam off within a second
--     of Hold Fire only: a beam whose target died stayed on until the weapon idled or packed.
--   * A beam with a positive BeamLifetime lasts that long and 1 tick more.
do
    local Base = DefaultBeamWeapon
    local LostTicks = 11

    local function AnyOn(self)
        for _, v in self.Beams or {} do
            if v.Beam and not v.Beam:BeenDestroyed() and v.Beam:IsEnabled() then return true end
        end
        return false
    end

    DefaultBeamWeapon = Class(Base) {
        -- (forked by the original's PlayFxBeamStart for a continuous beam, as self.HoldFireThread)
        WatchForHoldFire = function(self, beam)
            local lost = 0
            while true do
                WaitTicks(1)
                if self:BeenDestroyed() or not self.unit or self.unit.Dead or not AnyOn(self) then return end
                if self:WeaponHasTarget() and self.unit:GetFireState() ~= 1 then
                    lost = 0
                else
                    lost = lost + 1
                    if lost >= LostTicks then
                        if self.HoldFireThread == CurrentThread() then self.HoldFireThread = nil end
                        self:PlayFxBeamEnd()
                        return
                    end
                end
            end
        end,

        BeamLifetimeThread = function(self, beam, lifeTime)
            WaitSeconds(lifeTime)
            WaitTicks(1)
            self:PlayFxBeamEnd(beam)
        end,
    }
end
