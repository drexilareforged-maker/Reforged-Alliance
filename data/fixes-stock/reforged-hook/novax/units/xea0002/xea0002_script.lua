-- [reforged-rules] (2026-12-11, builder fact) F-sim-383 (clean-room sim.md group D), package "novax": joined to the
-- end of this unit's script in a Reforged game only. The Novax satellite, built by its centre (this package's
-- xeb2402 script). The game's own class wrapped under its own name.
--   * Area damage hurts it (strategic missiles, artillery splash); it stays untargetable (its blueprint's categories).
--     The game's own made it take no damage at all.
--   * Killed, it no longer kills its centre: it tells its centre, which orders a new one. Destroyed, the same.
--   * Killed while it stands still, it drifts as it falls, a random way (the synced random numbers) and speed, until
--     it is down.
--   * Killed on its cradle (finished, not yet launched), it is let go first, so it falls.
-- (The centre is kept as ReforgedCentre, not the game's Parent field: the game's TransferUnitsOwnership will not give
-- a unit that has one, and the satellite goes along with its centre.)
do
    local TAirUnit = import('/lua/terranunits.lua').TAirUnit
    local Base = XEA0002

    XEA0002 = Class(Base) {
        OnDamage = function(self, instigator, amount, vector, damageType)
            return TAirUnit.OnDamage(self, instigator, amount, vector, damageType)
        end,

        ReforgedTellCentre = function(self)
            local c = self.ReforgedCentre
            if self.ReforgedToldCentre or self.ReforgedHandingOver or not c then return end
            self.ReforgedToldCentre = true
            if not c:BeenDestroyed() and c.ReforgedSatelliteLost then c:ReforgedSatelliteLost(self) end
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            if self.IsDying then return end
            self.IsDying = true
            local wep = self:GetWeaponByLabel('OrbitalDeathLaserWeapon')
            for _, v in (wep and wep.Beams) or {} do
                if v.Beam then v.Beam:Disable() end
            end
            if self:GetParent() ~= self then self:DetachFrom(true) end
            local vx, vy, vz = self:GetVelocity()
            local still = (vx or 0) * (vx or 0) + (vz or 0) * (vz or 0) < 0.05 * 0.05
            self:ReforgedTellCentre()
            TAirUnit.OnKilled(self, instigator, type, overkillRatio)
            if still and self:GetCurrentLayer() == 'Air' then self:ForkThread(self.ReforgedDriftThread) end
        end,

        -- a random heading and a speed of 0.2 to 0.5 a tick, kept while it falls through the air
        ReforgedDriftThread = function(self)
            local heading = Random() * 2 * math.pi
            local speed = 0.2 + Random() * 0.3
            local dx, dz = math.sin(heading) * speed, math.cos(heading) * speed
            local w, h = GetMapSize()
            for i = 1, 200 do
                if self:BeenDestroyed() or self:GetCurrentLayer() ~= 'Air' then return end
                local p = self:GetPosition()
                if p[2] <= GetSurfaceHeight(p[1], p[3]) + 1 then return end
                local x, z = p[1] + dx, p[3] + dz
                if x < 1 or z < 1 or x > w - 1 or z > h - 1 then return end  -- (not off the map)
                self:SetPosition(Vector(x, p[2], z), true)
                WaitTicks(1)
            end
        end,

        OnDestroy = function(self)
            self:ReforgedTellCentre()
            Base.OnDestroy(self)
        end,
    }
    TypeClass = XEA0002
end
