-- [reforged-weapons] (2026-12-11, builder bal) The reload lock of missile and torpedo defences (clean-room sim.md
-- F-sim-608, rule 4), a Reforged hook (package "reloadlock": joined to the end of /lua/sim/weapon.lua only in a Reforged
-- game, after the "overcharge" package's). A defence weapon that keeps its lock while it reloads would hold one of the
-- few shooter-cap slots of the missile or torpedo it aimed at. The balance table marks these weapons with the field
-- ReforgedOffWhileReloading (true); after each shot such a weapon is
--   - switched off for (the whole ticks of its reload interval, 10 / its rate of fire, less 1) ticks, when that is more
--     than 4 ticks, then switched on again; or, for the weapons of the units in Mild below (the table's milder
--     variant),
--   - made to drop its target 5 ticks after the shot (it takes a new one by its own rules).
-- The hook is on Weapon.DoOnFireBuffs, which the game's own firing state runs once after every salvo of every weapon class
-- (beam weapons and the redirector's made class too). A weapon the game's scripts or an upgrade switch on or off while
-- the lock holds keeps the last wish: SetEnabled(true) waits for the lock's end, SetEnabled(false) stands.
do
    local WeaponBeforeLock = Weapon

    local MinOffTicks = 4
    local DropTicks = 5
    local Mild = { uas0201 = true, ues0302 = true, urs0302 = true, xes0307 = true, xsb2205 = true, xss0302 = true,
                   xss0303 = true }

    local function Alive(w)
        if w:BeenDestroyed() then return false end
        local u = w.unit
        return u and not u:BeenDestroyed() and not u.Dead
    end

    local function LockThread(self, ticks)
        WaitTicks(ticks)
        self.ReforgedLocked = nil
        if Alive(self) and self.ReforgedWantOn ~= false then
            WeaponBeforeLock.SetEnabled(self, true)
        end
    end

    local function DropThread(self)
        WaitTicks(DropTicks)
        if Alive(self) then self:ResetTarget() end
    end

    Weapon = Class(WeaponBeforeLock) {
        SetEnabled = function(self, on)
            self.ReforgedWantOn = on and true or false
            if on and self.ReforgedLocked then return end
            return WeaponBeforeLock.SetEnabled(self, on)
        end,

        ChangeRateOfFire = function(self, rate)
            self.ReforgedRate = rate
            return WeaponBeforeLock.ChangeRateOfFire(self, rate)
        end,

        DoOnFireBuffs = function(self)
            WeaponBeforeLock.DoOnFireBuffs(self)
            local bp = self:GetBlueprint()
            if not bp.ReforgedOffWhileReloading or self.ReforgedLocked then return end
            local rate = self.ReforgedRate or bp.RateOfFire or 0
            if rate <= 0 then return end
            local ticks = math.floor(10 / rate + 0.0001) - 1
            if ticks <= MinOffTicks then return end
            if Mild[self.unit:GetUnitId()] then
                self:ForkThread(DropThread)
            else
                self.ReforgedLocked = true
                WeaponBeforeLock.SetEnabled(self, false)
                self:ForkThread(LockThread, ticks)
            end
        end,
    }
end
