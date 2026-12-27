-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md group F) Reforged games only (a Reforged hook, package
-- "fixes", joined after the packages before it in name order). Each change wraps what it finds; nothing of the base
-- class is assigned.
--
-- F-sim-556: a factory remembers the last unit it began (UnitBeingBuilt) for good, and the original's FactoryUnit
-- OnKilled destroys that unit after the base OnKilled has run, whatever became of it: a tank finished and driven off
-- vanished with no death when its factory was killed later (tested: ui/tests/fixes_eco_sim.lua), and an unfinished
-- ship was removed in place instead of sinking. Here, when a factory dies, a unit it has not finished is let go from
-- its build bone and killed by the factory's killer (a death of its own: a ship sinks, the killer is credited), and
-- the factory then forgets its unit, so the original's code that follows destroys nothing.
do
    local UnitBeforeFixes = Unit
    Unit = Class(UnitBeforeFixes) {
        OnKilled = function(self, instigator, type, overkillRatio)
            local u = self.UnitBeingBuilt
            if u and EntityCategoryContains(categories.FACTORY, self) then
                if not u.Dead and not u:BeenDestroyed() and u:GetFractionComplete() < 1 then
                    u:DetachFrom(true)
                    u:Kill(instigator, type, 0)
                end
                self.UnitBeingBuilt = nil
            end
            return UnitBeforeFixes.OnKilled(self, instigator, type, overkillRatio)
        end,
    }
end

-- F-sim-504: an air transport with a bubble shield of its own (the UEF heavy air transport, xea0306) and every unit
-- attached to it take no damage while that shield is up; the shield takes the hits. The original's bubble let area
-- damage onto the hull and the cargo. When the shield goes down they can be damaged at once; a unit is covered from
-- the moment it is attached until it is let go. A nuclear blast (strategic, or a unit's death blast) still hurts
-- them (lua/shield.lua of this package names the blast being dealt).
--
-- F-sim-500: while a unit's personal shield is up (carried or not: a personal shield stays up aboard, F-sim-229), the
-- unit's damage goes to the shield first: the shield takes what it can, by its own rules (the balance's, then the owner's armour), and only the
-- overkill reaches the unit, in the same damage. The engine has already applied the unit's armour to the amount; the
-- shield is handed the amount before armour, so the armour counts once.
do
    local Shields = import('/lua/shield.lua')
    local UnitBeforeShields = Unit

    local function BubbleUp(u)
        local s = u.MyShield
        return s and not s.ReforgedPersonal and s:IsOn() and s:GetHealth() > 0
    end

    local airLift = nil
    local function Covered(u)
        local c = u.ReforgedCarrier
        if c then return not c.Dead and not c:BeenDestroyed() and u:IsUnitState('Attached') and BubbleUp(c) end
        if not u.MyShield then return false end
        airLift = airLift or categories.AIR * categories.TRANSPORTATION
        return EntityCategoryContains(airLift, u) and BubbleUp(u)
    end

    -- The part of `amount` the personal shield `s` does not stop; the shield takes the rest.
    local function ThroughShield(u, s, instigator, amount, vector, damageType)
        local m = u:GetArmorMult(damageType)
        if not (m > 0) then return amount end
        local raw = amount / m
        if not (s:OnGetDamageAbsorption(instigator, raw, damageType) > 0) then return amount end
        local over = s:GetOverkill(instigator, raw, damageType)
        local pass = s.PassOverkillDamage
        s.PassOverkillDamage = false
        s:OnDamage(instigator, raw, vector, damageType)
        s.PassOverkillDamage = pass
        return over
    end

    Unit = Class(UnitBeforeShields) {
        OnDamage = function(self, instigator, amount, vector, damageType)
            if amount > 0 and self.CanTakeDamage then
                if Covered(self) and not Shields.ReforgedNukeHit(instigator, damageType) then return end
                local s = self.MyShield
                if s and s.ReforgedPersonal and s:IsOn() and s:GetHealth() > 0 then
                    amount = ThroughShield(self, s, instigator, amount, vector, damageType)
                    if not (amount > 0) then return end
                end
            end
            return UnitBeforeShields.OnDamage(self, instigator, amount, vector, damageType)
        end,

        OnTransportAttach = function(self, attachBone, unit)
            UnitBeforeShields.OnTransportAttach(self, attachBone, unit)
            if unit then unit.ReforgedCarrier = self end
        end,

        OnTransportDetach = function(self, attachBone, unit)
            UnitBeforeShields.OnTransportDetach(self, attachBone, unit)
            if unit and unit.ReforgedCarrier == self then unit.ReforgedCarrier = nil end
        end,
    }
end

-- Group F, P3 (fourth shift):
-- F-sim-505: a unit with a bubble shield (a mobile shield generator) that a transport picks up has its bubble switched
--   off while it is carried: the original switched off only a bubble that was up, so one recharging after damage came
--   up again aboard and covered the transport; now a shield's coming on while its unit is carried sends it off
--   instead (lua/shield.lua, eleventh shift: F-sim-229/230, which also keeps a personal shield up aboard and has
--   every shield enabled when dropped).
-- F-sim-514: an upgrade under way (a structure building the unit that upgrades from it) takes no damage and cannot be
--   targeted until it is finished: area damage hit the shell and cut its progress; the structure under it takes the
--   hits.
-- F-sim-515: a stun of a radius (the Aeon commander's Chrono Dampener) takes only units of enemy armies (the
--   original took every army but the firer's, allies too), and a unit stunned by a Chrono Dampener cannot be stunned by
--   any Chrono Dampener again until the end of the firing weapon's reload, so commanders firing out of step cannot
--   hold a unit stunned for good.
-- F-sim-525: a strategic bomber takes no damage from its own or an allied strategic bomber (a bomb that struck an enemy
--   fighter under the bombers burst among them). That the bombs pass the air superiority fighters is the "falling"
--   package's rule (REFORGEDSTRATEGICBOMB, REFORGEDAIRSUPERIORITY).
-- F-sim-537: a missile defence's interceptor fired at a live strategic missile passes through every unit on its way
--   (an aircraft in its path stopped it, and the missile got through). The packages before this one still see the
--   touch, so an aircraft it touches dies as the "falling" package says (F-sim-371), and the interceptor flies on.
-- F-sim-536: a satellite meets only the shells fired at it; every other shell passes its place (one parked over the spot
--   a Mavor's shells always reach blocked them all). The packages before this one still see the touch (F-sim-371).
-- F-sim-540: a weapon that charges from the economy starts its charge only when its unit is finished (the weapons'
--   idle state began it while the unit was still being built); the package's defaultweapons.lua holds the charge back
--   until then, and the unit starts it here when it is finished.
do
    local Before = Unit
    local Has = EntityCategoryContains
    local PROJECTILE = categories.PROJECTILE
    local STRATBOMBER = categories.AIR * categories.BOMBER * categories.TECH3
    local ANTIMISSILE = categories.ANTIMISSILE
    local STRATEGIC = categories.STRATEGIC
    local SATELLITE = categories.SATELLITE

    local function Gone(u) return not u or u.Dead or (u.BeenDestroyed and u:BeenDestroyed()) end
    local function Friends(a, b) return a == b or IsAlly(a, b) end

    Unit = Class(Before) {
        -- F-sim-229 / F-sim-230 (eleventh shift): loaded, a personal shield (the PersonalShield kind, not the personal
        -- bubble) that is up stays up, and the unit's default toggle caps still go as the original's; every other
        -- kind that is up is switched off by the original's code. A shield that was not up is not touched here: when
        -- its recharge or its energy returns while the unit is carried, it goes off instead of on (the on state in
        -- lua/shield.lua of this package). Unloaded, the original's code enables every shield, one the player had
        -- switched off too (it recharges for ShieldEnergyDrainRechargeTime if it had gone off).
        OnTransportAttach = function(self, attachBone, unit)
            local s = unit and unit.MyShield
            if s and s.ReforgedPersonal and not s.ReforgedPersonalBubble then
                unit.DisableShield = function() end
                local ok, err = pcall(Before.OnTransportAttach, self, attachBone, unit)
                unit.DisableShield = nil
                if not ok then error(err, 0) end
            else
                Before.OnTransportAttach(self, attachBone, unit)
            end
        end,

        OnStartBeingBuilt = function(self, builder, layer)
            Before.OnStartBeingBuilt(self, builder, layer)
            local from = self:GetBlueprint().General.UpgradesFrom
            if builder and not Gone(builder) and type(from) == 'string'
                and string.lower(from) == string.lower(builder:GetUnitId()) then
                self.ReforgedUpgradeShell = true
                self:SetCanTakeDamage(false)
                self:SetDoNotTarget(true)
            end
        end,

        OnStopBeingBuilt = function(self, builder, layer)
            if self.ReforgedUpgradeShell then
                self.ReforgedUpgradeShell = nil
                self:SetCanTakeDamage(true)
                self:SetDoNotTarget(false)
            end
            local result = Before.OnStopBeingBuilt(self, builder, layer)
            for i = 1, self:GetWeaponCount() do
                local w = self:GetWeapon(i)
                if w and w.ReforgedDrainHeld then
                    w.ReforgedDrainHeld = nil
                    if w.StartEconomyDrain then w:StartEconomyDrain() end
                end
            end
            return result
        end,

        AddBuff = function(self, buffTable, PosEntity)
            if type(buffTable) ~= 'table' or buffTable.BuffType ~= 'STUN' or not buffTable.Radius or buffTable.Radius <= 0 then
                return Before.AddBuff(self, buffTable, PosEntity)
            end
            local allow = buffTable.TargetAllow and ParseEntityCategory(buffTable.TargetAllow) or categories.ALLUNITS
            local disallow = buffTable.TargetDisallow and ParseEntityCategory(buffTable.TargetDisallow)
            local pos = PosEntity or self:GetPosition()
            local px, py, pz = pos[1] or pos.x, pos[2] or pos.y, pos[3] or pos.z
            local r = buffTable.Radius
            local w = self.ReforgedStunWeapon
            local chrono = w and w:GetBlueprint().Label == 'ChronoDampener'
            local now = GetGameTick()
            local army = self:GetArmy()
            for _, v in GetUnitsInRect(Rect(px - r, pz - r, px + r, pz + r)) or {} do
                if not Gone(v) and IsEnemy(army, v:GetArmy()) and VDist3(Vector(px, py, pz), v:GetPosition()) <= r
                    and Has(allow, v) and not (disallow and Has(disallow, v)) then
                    if not chrono then
                        v:SetStunned(buffTable.Duration or 1)
                    elseif not v.ReforgedChronoUntil or now >= v.ReforgedChronoUntil then
                        local rate = w:GetBlueprint().RateOfFire or 0
                        v.ReforgedChronoUntil = now + (rate > 0 and math.ceil(10 / rate) or 0)
                        v:SetStunned(buffTable.Duration or 1)
                    end
                end
            end
        end,

        OnCollisionCheck = function(self, other, firingWeapon)
            if other and Has(PROJECTILE, other) then
                if Has(SATELLITE, self) and other.ReforgedTarget ~= self then
                    Before.OnCollisionCheck(self, other, firingWeapon)
                    return false
                end
                local t = other.ReforgedTarget
                if t and Has(ANTIMISSILE, other) and type(t) == 'table' and t ~= self
                    and t.BeenDestroyed and not t:BeenDestroyed() and not IsUnit(t) and Has(STRATEGIC, t) then   -- (IsUnit fails on a missile that is gone: asked last)
                    Before.OnCollisionCheck(self, other, firingWeapon)
                    return false
                end
            end
            return Before.OnCollisionCheck(self, other, firingWeapon)
        end,

        OnDamage = function(self, instigator, amount, vector, damageType)
            if instigator and instigator ~= self and IsUnit(instigator) and Has(STRATBOMBER, self)
                and Has(STRATBOMBER, instigator) and Friends(self:GetArmy(), instigator:GetArmy()) then
                return
            end
            return Before.OnDamage(self, instigator, amount, vector, damageType)
        end,
    }
end

-- F-sim-557 (fifth shift): a structure still under construction is reclaimed to the end while another engineer builds
--   it. The game marks a unit being built as not to be reclaimed (the unit state NoReclaim) whenever a builder or a
--   helper starts on it, and a reclaim of such a unit stopped part-way; here the mark is taken off again at once.
--   Reclaimed down to nothing, an unfinished unit goes by its own decay a beat later, which a builder still working
--   on it holds off for good (it stood at nothing left, built and reclaimed each beat); so a reclaimer whose target,
--   under 1 % built, has not lost anything since the beat before while it reclaims it, finishes it as a reclaim
--   finishes any unit. (An upgrading extractor could already be reclaimed.)
do
    local Before = Unit
    local Bottom = 0.01

    local function Gone(u) return not u or u.Dead or u:BeenDestroyed() end

    -- (one per reclaimer and target, from the moment the reclaim begins until it stops)
    local function ReclaimToTheEnd(self, target)
        local last = nil
        while true do
            WaitTicks(1)
            if Gone(self) or Gone(target) or not target:IsBeingBuilt() then return end
            if self.FixesReclaiming ~= target then return end
            local f = target:GetFractionComplete()
            if self:IsPaused() or f >= Bottom then
                last = nil
            elseif last and f >= last then
                target:OnReclaimed(self)
                return
            else
                last = f
            end
        end
    end

    Unit = Class(Before) {
        OnStartBuild = function(self, unitBeingBuilt, order)
            local r = Before.OnStartBuild(self, unitBeingBuilt, order)
            if not Gone(unitBeingBuilt) and unitBeingBuilt:IsBeingBuilt() then
                unitBeingBuilt:SetUnitState('NoReclaim', false)
            end
            return r
        end,

        OnStartReclaim = function(self, target)
            local r = Before.OnStartReclaim(self, target)
            self.FixesReclaiming = target
            if not Gone(self) and target and IsUnit(target) and not Gone(target) and target:IsBeingBuilt() then
                self:ForkThread(ReclaimToTheEnd, target)
            end
            return r
        end,

        OnStopReclaim = function(self, target)
            if self.FixesReclaiming == target then self.FixesReclaiming = nil end
            return Before.OnStopReclaim(self, target)
        end,
    }
end

-- F-sim-566 (fifth shift): a unit that is killed can no longer be reclaimed while it dies, so an engineer reclaiming it
--   at that moment does not cut its death short (its death animation, death weapon and wreck). A structure whose death
--   sets off a damaging blast (a death weapon of its own that deals damage) stays reclaimable while it dies.
do
    local Before = Unit
    local STRUCTURE = categories.STRUCTURE
    local Volatile = {}

    local function IsVolatile(self)
        local id = self:GetUnitId()
        local v = Volatile[id]
        if v == nil then
            v = false
            if EntityCategoryContains(STRUCTURE, self) then
                for _, w in self:GetBlueprint().Weapon or {} do
                    if w.Label == 'DeathWeapon' and (w.Damage or 0) > 0 then v = true end
                end
            end
            Volatile[id] = v
        end
        return v
    end

    Unit = Class(Before) {
        OnKilled = function(self, instigator, type, overkillRatio)
            if not IsVolatile(self) then self:SetReclaimable(false) end
            return Before.OnKilled(self, instigator, type, overkillRatio)
        end,
    }
end

-- [fixes] (2026-12-11, builder bugs2, seventh shift; clean-room sim.md F-sim-721) The Cybran engineering station lists
-- its next tier in its build list because its upgrade needs that, so an order to build that tier beside itself (not
-- one the build menu offers) gave a tech 2 or tech 3 station without the upgrade path. A unit's blueprint may now name
-- the units it may reach only by upgrading (General.ReforgedUpgradeOnly, set in rules/63-fixes.lua for xrb0104 and
-- xrb0204); one of those begun any other way is removed at once, so that build fails. (The order
-- itself ends with the failed build: the builder's queue holds no build order after it.)
do
    local Before = Unit

    Unit = Class(Before) {
        OnStartBuild = function(self, built, order)
            local r = Before.OnStartBuild(self, built, order)
            local only = (self:GetBlueprint().General or {}).ReforgedUpgradeOnly
            -- (TODO 83: 'Repair' is a station that helps another one's upgrade, as an idle one beside it does by itself. It
            -- counted as a build begun the wrong way, so the upgrade it helped was removed again and again: 0 % for ever)
            if only and order ~= 'Upgrade' and order ~= 'Repair' and built and not built:BeenDestroyed() then
                local id = built:GetUnitId()
                for _, v in only do
                    if v == id then
                        built:Destroy()
                        break
                    end
                end
            end
            return r
        end,
    }
end

-- [hoverglow] (2026-12-27, TODO 147, a player: "the glow under hovering units disappears after a while") A unit that crosses
-- onto another type of ground gets its driving effects anew, and the original's script reads them from that type's own list
-- alone: the glow under an Aeon or Seraphim hover unit, the same on every ground, stands only in the default type's, so it
-- was gone until the unit next stopped. They are now read as when the unit starts to drive: this ground's effect, else the
-- default's. Effects only.
do
    local Before = Unit

    Unit = Class(Before) {
        OnTerrainTypeChange = function(self, new, old)
            if self.MovementEffectsExist then
                self:DestroyMovementEffects()
                self:CreateMovementEffects(self.MovementEffectsBag, nil)
            end
        end,
    }
end
