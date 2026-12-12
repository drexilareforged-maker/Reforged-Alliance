-- [reforged-weapons] (2026-12-11, builder tgt) The reload across a change of hands and the buffed rate of fire
-- (clean-room sim.md F-sim-341, 342), a Reforged hook (package "weapons-cycle": joined to the end of
-- /lua/sim/weapon.lua after the packages before it in name order, the "reloadlock" package's among them; only in a
-- Reforged game).
--
--   F-sim-341 ReforgedHandoverPause switches a weapon off for one reload (1 / its blueprint's RateOfFire seconds) and
--             then on again (the package's lua/SimUtils.lua calls it for every weapon of a unit given to another
--             army). A weapon the game's scripts switch on or off meanwhile keeps the last wish: SetEnabled(true)
--             waits for the pause's end, SetEnabled(false) stands; one whose unit is dead is let through at once (a
--             death weapon fired as its unit dies).
--   F-sim-342 The weapon's rate of fire after buffs (ChangeRateOfFire, which the buff code calls) is kept as
--             ReforgedRateNow, and the recoil's return speed follows it (the blueprint's own RackRecoilReturnSpeed,
--             when it has one, stays). The energy drain that follows it is the package's lua/sim/defaultweapons.lua.
do
    local WeaponBeforeCycle = Weapon

    local function Alive(w)
        if w:BeenDestroyed() then return false end
        local u = w.unit
        return u and not u:BeenDestroyed() and not u.Dead
    end

    -- a weapon an enhancement enables, on a unit without that enhancement
    local function Unearned(w, bp)
        local need = bp.EnabledByEnhancement
        if not need then return false end
        local list = SimUnitEnhancements and SimUnitEnhancements[w.unit:GetEntityId()]
        for _, v in list or {} do
            if v == need then return false end
        end
        return true
    end

    local function PauseThread(self, seconds)
        WaitSeconds(seconds)
        self.ReforgedHandPause = nil
        if Alive(self) and self.ReforgedHandOn ~= false then
            WeaponBeforeCycle.SetEnabled(self, true)
        end
    end

    Weapon = Class(WeaponBeforeCycle) {
        SetEnabled = function(self, on)
            self.ReforgedHandOn = on and true or false
            if on and self.ReforgedHandPause then
                if Alive(self) then return end
                self.ReforgedHandPause = nil
            end
            return WeaponBeforeCycle.SetEnabled(self, on)
        end,

        ReforgedHandoverPause = function(self)
            if self.ReforgedHandPause or not Alive(self) then return end
            local bp = self:GetBlueprint()
            local rate = bp.RateOfFire or 0
            if rate <= 0 or bp.Label == 'DeathWeapon' or bp.FireOnDeath or Unearned(self, bp) then return end
            self.ReforgedHandPause = true
            WeaponBeforeCycle.SetEnabled(self, false)
            self:ForkThread(PauseThread, 1 / rate)
        end,

        ChangeRateOfFire = function(self, rate)
            self.ReforgedRateNow = rate
            local bp = self:GetBlueprint()
            if rate and rate > 0 and self.RackRecoilReturnSpeed and not bp.RackRecoilReturnSpeed
                and (bp.RackRecoilDistance or 0) ~= 0 then
                local dist = bp.RackRecoilDistance
                local tp = bp.RackBones and bp.RackBones[1] and bp.RackBones[1].TelescopeRecoilDistance
                if tp and math.abs(tp) > math.abs(dist) then dist = tp end
                local t = 1 / rate - (bp.MuzzleChargeDelay or 0)
                if t > 0 then self.RackRecoilReturnSpeed = math.abs(dist / t) * 1.25 end
            end
            return WeaponBeforeCycle.ChangeRateOfFire(self, rate)
        end,
    }
end
