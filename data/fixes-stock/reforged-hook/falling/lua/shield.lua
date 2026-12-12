-- [reforged-weapons] (2026-12-11, builder tgt) Which shields a falling aircraft meets (clean-room sim.md F-sim-370), a
-- Reforged hook (package "falling": joined to the end of /lua/shield.lua, only in a Reforged game). The aircraft's
-- hidden crash collider (the package's /lua/sim/Projectile.lua) meets a shield only when all of these hold:
--   - the shield is a bubble (not a personal shield: ReforgedPersonal or an owner's shield mesh);
--   - the aircraft has met no shield yet and has not crashed;
--   - the collider is moving into the shield, not out of it (an aircraft that dies inside a bubble falls through it).
-- Every other shell is asked as before.
do
    local function CrashMeets(shield, c)
        local u = c.ReforgedUnit
        if not u or u:BeenDestroyed() or u.ReforgedImpacted or u.ReforgedShieldDone then return false end
        if shield.ReforgedPersonal or shield.OwnerShieldMesh then return false end
        local sp, p = shield:GetPosition(), c:GetPosition()
        local vx, vy, vz = c:GetVelocity()
        return (p[1] - sp[1]) * vx + (p[2] - sp[2]) * vy + (p[3] - sp[3]) * vz < 0
    end

    local function CrashAware(base)
        return Class(base) {
            OnCollisionCheck = function(self, other)
                if other.ReforgedCrashCollider then return CrashMeets(self, other) end
                return base.OnCollisionCheck(self, other)
            end,
        }
    end

    Shield = CrashAware(Shield)
    UnitShield = CrashAware(UnitShield)
    AntiArtilleryShield = CrashAware(AntiArtilleryShield)
end
