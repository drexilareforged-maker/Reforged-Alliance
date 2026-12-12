-- [reforged-weapons] (2026-12-11, builder tgt) The hidden shells of the falling package (clean-room sim.md F-sim-368,
-- 370, 373), a Reforged hook (package "falling": joined to the end of /lua/sim/Projectile.lua, only in a Reforged
-- game). Their blueprints are data/fixes-stock/rules/62-falling.lua's; the package's defaultunits.lua and sim/Unit.lua
-- make them.
--   ReforgedCrashCollider  follows a falling aircraft (its ReforgedUnit). The first bubble shield it meets
--     (lua/shield.lua of this package says which) goes to the aircraft (ReforgedShieldHit); once the aircraft rides
--     on it, its reaching the ground or the water is the aircraft's crash (ReforgedCrashImpact).
--   ReforgedSinker  carries a unit down to the sea floor; it stops where it meets the ground (ReforgedLanded).
--   Both meet no unit, shell or beam and take no damage. Every shell lets through a shell with ReforgedPassesUnits.
do
    local ProjectileBeforeFalling = Projectile

    Projectile = Class(ProjectileBeforeFalling) {
        OnCollisionCheck = function(self, other)
            if other.ReforgedPassesUnits then return false end
            return ProjectileBeforeFalling.OnCollisionCheck(self, other)
        end,
    }

    local function Hidden(own)
        own.ReforgedPassesUnits = true
        own.OnCollisionCheck = function(self, other) return false end
        own.OnCollisionCheckWeapon = function(self, firingWeapon) return false end
        own.OnDamage = function(self, instigator, amount, vector, damageType) end
        return Class(Projectile)(own)
    end

    ReforgedCrashCollider = Hidden {
        ReforgedCrashCollider = true,

        OnImpact = function(self, targetType, targetEntity)
            local u = self.ReforgedUnit
            if u and u:BeenDestroyed() then u = nil end
            local riding = u and u.ReforgedRiding == self
            if targetType == 'Shield' then
                if u and targetEntity then u:ReforgedShieldHit(self, targetEntity) end
            elseif targetType == 'Terrain' or targetType == 'Water' then
                if riding then u:ReforgedCrashImpact(targetType) end
                if not self:BeenDestroyed() then self:Destroy() end
            elseif targetType == 'Air' or targetType == 'Underwater' then
                -- (its lifetime is over: one riding ends its fall where it is)
                if riding then u:ReforgedCrashImpact('Terrain') end
                if not self:BeenDestroyed() then self:Destroy() end
            end
        end,
    }

    ReforgedSinker = Hidden {
        OnImpact = function(self, targetType, targetEntity)
            if targetType == 'Terrain' then
                self.ReforgedLanded = true
                self:SetVelocity(0, 0, 0)
                self:SetBallisticAcceleration(0)
            end
        end,
    }
end
