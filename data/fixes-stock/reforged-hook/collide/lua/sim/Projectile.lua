-- [reforged-weapons] (2026-12-11, builder tgt) Shells meeting shells, beams meeting shells, and homing shells that lose
-- their target (clean-room sim.md F-sim-355, 357), a Reforged hook (package "collide": joined to the end of
-- /lua/sim/Projectile.lua, only in a Reforged game). It reads the two fields the package's weapon.lua gives every shell
-- a weapon makes: ReforgedWeapon (the weapon) and ReforgedTarget (its target then).
--
-- F-sim-355 Two shells meet (OnCollisionCheck, asked of the shell that is struck, with the one that moves):
--   - of one army: never;
--   - a TORPEDO meets only an ANTITORPEDO shell fired at it (its ReforgedTarget is that torpedo), or one it homes on
--     (a decoy turned it there);
--   - a TACTICAL or STRATEGIC missile meets only an ANTIMISSILE shell fired at it, or one it homes on (a flare turned
--     it there);
--   - any other two meet, allies' too, except that a shell marked to hit friends (ReforgedCollideFriendly, a
--     redirected missile) passes the shells of armies allied to it.
--   A beam meets a shell (OnCollisionCheckWeapon) unless the shell is of the beam's own army; a TACTICAL, STRATEGIC or
--   TORPEDO shell only by a beam of a Defense weapon whose target it is now. DoNotCollideList is no longer asked.
--   So one interceptor can stop only the missile it was fired at, and two defenses never spend two shots on one
--   missile by striking it in passing.
-- F-sim-357 A homing shell (TrackTarget, not ground-tracking) whose target is gone waits for the next tick; then, if
--   the weapon that fired it is still there and has a target, it takes that target and homes on; with none, its lifetime becomes
--   the blueprint's OnLostTargetLifetime (0.5 s when missing). Shell or weapon gone in the wait: nothing. With no
--   weapon at the loss (a shell made another way, or its unit dead), or when what it lost was not what it was fired
--   at (a flare or decoy had turned it, and that one is gone), the original's short lifetime at once.
do
    local ProjectileBeforeCollide = Projectile

    local Has = EntityCategoryContains
    local TORPEDO = categories.TORPEDO
    local ANTITORPEDO = categories.ANTITORPEDO
    local MISSILE = categories.TACTICAL + categories.STRATEGIC
    local ANTIMISSILE = categories.ANTIMISSILE
    local GUARDED = categories.TACTICAL + categories.STRATEGIC + categories.TORPEDO

    -- does `d`, an interceptor of the class `cat`, stop `m`: fired at it, or `m` now homes on it (a missile or torpedo
    -- a flare or decoy turned onto its interceptor, as the original's flares and decoys do)
    local function Stops(d, cat, m)
        return Has(cat, d) and (d.ReforgedTarget == m or m:GetTrackingTarget() == d)
    end

    local function Meet(a, b)
        local aArmy, bArmy = a:GetArmy(), b:GetArmy()
        if aArmy == bArmy then return false end
        local aT, bT = Has(TORPEDO, a), Has(TORPEDO, b)
        if aT or bT then
            return (aT and Stops(b, ANTITORPEDO, a)) or (bT and Stops(a, ANTITORPEDO, b)) or false
        end
        local aM, bM = Has(MISSILE, a), Has(MISSILE, b)
        if aM or bM then
            return (aM and Stops(b, ANTIMISSILE, a)) or (bM and Stops(a, ANTIMISSILE, b)) or false
        end
        if (a.ReforgedCollideFriendly or b.ReforgedCollideFriendly) and IsAlly(aArmy, bArmy) then return false end
        return true
    end

    local function WeaponThere(w)
        if not w or (w.BeenDestroyed and w:BeenDestroyed()) then return false end
        local u = w.unit
        return u and not u:BeenDestroyed() and not u:IsDead()
    end

    local function Retarget(self, phys, lostTick)
        -- (a thread forked from the engine's call runs in the next tick's pass already: that is the shortest wait)
        if GetGameTick() == lostTick then WaitTicks(1) end
        if self:BeenDestroyed() then return end
        local w = self.ReforgedWeapon
        if not WeaponThere(w) then return end
        local t = w:GetCurrentTarget()
        if t then
            self:SetNewTarget(t)
            self:TrackTarget(true)
            local unit = IsBlip(t) and t:GetSource() or t
            self.ReforgedTarget = unit
            if unit then w:ReforgedEasyToMeet(self, unit) end  -- (TODO 249: a nuke it turns to, as the one it was fired at)
        else
            self:SetLifetime(phys.OnLostTargetLifetime or 0.5)
        end
    end

    Projectile = Class(ProjectileBeforeCollide) {
        OnCollisionCheck = function(self, other)
            if Has(categories.PROJECTILE, other) then
                return Meet(self, other)
            end
            return ProjectileBeforeCollide.OnCollisionCheck(self, other)
        end,

        OnCollisionCheckWeapon = function(self, firingWeapon)
            local shooter = firingWeapon.unit
            if shooter and shooter:GetArmy() == self:GetArmy() then return false end
            if Has(GUARDED, self) then
                if firingWeapon:GetBlueprint().WeaponCategory ~= 'Defense' then return false end
                return firingWeapon:GetCurrentTarget() == self
            end
            return true
        end,

        OnLostTarget = function(self)
            local phys = self:GetBlueprint().Physics or {}
            local aim = self.ReforgedTarget
            local pulled = aim and not aim:BeenDestroyed() and not aim.Dead
            if phys.TrackTarget and not phys.TrackTargetGround and not pulled and WeaponThere(self.ReforgedWeapon) then
                self:ForkThread(Retarget, phys, GetGameTick())
                return
            end
            return ProjectileBeforeCollide.OnLostTarget(self)
        end,
    }
end
