-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md group F, "Shields") Reforged games only (a Reforged hook,
-- package "fixes": joined to the end of /lua/shield.lua after the packages before it in name order, so the classes
-- wrapped here are the Reforged balance's). Each change wraps what it finds; nothing of a base class is assigned.
--
-- F-sim-500: a personal shield (UnitShield) has no collision shape of its own: shells, beams and area damage strike
-- the unit, and the unit's damage goes to its shield while the shield is up (lua/sim/Unit.lua of this package). The
-- shield keeps its look on the unit. The original's box round the unit let area damage reach the unit and the box
-- both, so an overwhelmed shield's overkill was dealt on top of the damage the unit had already taken.
--
-- F-sim-502: the damage of a strategic nuclear blast (a nuke launcher's, a strategic missile submarine's, the
-- experimental nuke launcher's) is neither absorbed nor taken by bubble shields: every unit in the blast takes its own
-- full damage, shield generators and the units under them alike, and the launcher is hurt by its own blast when it
-- is in it. The rings and their timing stay the original's. A commander's death blast keeps the balance's shield
-- rule (balance.md 3.1); a commander's tactical nuke respects shields.
-- When a strategic missile applies its own rings at its impact (the "damage" package's F-sim-348: proj.ReforgedRings,
-- an instant ring as direct damage unit by unit, a timed ring as the original's slow ring), those rings are dealt as
-- a strategic blast too: the instant ones inside the impact (lua/sim/Projectile.lua of this package), the timed ones
-- (the Seraphim experimental launcher's) by their launcher and damage type while they last. The blast scripts then
-- stay a picture, as that package makes them.
do
    -- The kind of nuclear blast whose damage is being dealt at this moment: 'strategic', 'death' or nil. It is set
    -- only around one damage call (the call deals its damage before it returns), so a blast's waits between its rings
    -- leave it unset.
    local Blast = nil

    function ReforgedNukeBlast()
        return Blast
    end

    -- fn(...) run with the blast's kind known; it deals its damage before it returns
    local function During(kind, fn, a, b, c, d, e, f, g, h)
        local before = Blast
        Blast = kind
        local ok, r = pcall(fn, a, b, c, d, e, f, g, h)
        Blast = before
        if not ok then error(r, 0) end
        return r
    end

    local function Area(kind, who, pos, radius, amount, damageType, friendly, selfToo)
        During(kind, DamageArea, who, pos, radius, amount, damageType, friendly, selfToo)
    end

    local function Ring(kind, who, pos, inner, outer, amount, damageType, friendly, selfToo)
        During(kind, DamageRing, who, pos, inner, outer, amount, damageType, friendly, selfToo)
    end

    -- The timed strategic rings still running whose launcher is gone: { damage type, last tick }.
    local slowAny = nil

    -- The kind of nuclear blast a hit belongs to: the one being dealt at this moment, or a strategic missile's timed
    -- ring still running, known by its launcher (the hit's instigator; none once the launcher is gone) and its damage
    -- type until its last step.
    function ReforgedNukeHit(instigator, damageType)
        if Blast then return Blast end
        local slow
        if instigator then slow = instigator.ReforgedSlowNuke else slow = slowAny end
        if slow and slow[1] == damageType and GetGameTick() <= slow[2] then return 'strategic' end
        return nil
    end

    -- A strategic missile's impact (fn: the projectile's OnImpact, called with self, targetType, targetEntity): when it
    -- carries its own rings and strikes something other than a shell, they are dealt as a strategic blast.
    function ReforgedNukeImpact(proj, fn, targetType, targetEntity)
        local rings, data = proj.ReforgedRings, proj.Data
        if not rings or type(data) ~= 'table' or data.ReforgedBlast ~= 'strategic'
            or targetType == 'Projectile' or targetType == 'ProjectileUnderwater' then
            return fn(proj, targetType, targetEntity)
        end
        local seconds = 0
        for i = 1, 2 do
            local r = rings[i]
            if r and r.Time and r.Time > seconds then seconds = r.Time end
        end
        if seconds > 0 then
            local last = GetGameTick() + math.ceil(seconds * 10) + 3
            local launcher = proj:GetLauncher()
            if launcher and not launcher:BeenDestroyed() then launcher.ReforgedSlowNuke = { rings.Type, last } end
            if not (slowAny and slowAny[1] == rings.Type and slowAny[2] > last) then slowAny = { rings.Type, last } end
        end
        return During('strategic', fn, proj, targetType, targetEntity)
    end

    -- The kind of the blast a nuclear blast script is about to deal, from the data its missile passes on: a strategic
    -- weapon's missile carries ReforgedBlast (lua/sim/weapon.lua of this package); a dead unit's own blast is a death
    -- blast. Nil for every other (a commander's tactical nuke, a bomb): those run as the original's.
    function ReforgedNukeKind(blast, data)
        if data and data.ReforgedBlast then return data.ReforgedBlast end
        local who = blast:GetLauncher()
        if who and IsUnit(who) and who.Dead then return 'death' end
        return nil
    end

    -- One ring set of a nuclear blast: the original's InnerRingDamage / OuterRingDamage of the five nuclear blast
    -- scripts (which = 'Inner' or 'Outer'), the same calls in the same order and timing, each dealt with the blast's
    -- kind known. opts.normal: the script deals Normal damage throughout; opts.hurtsLauncher: the script's blast hurts
    -- its launcher (a strategic blast always does).
    function ReforgedNukeRings(blast, which, opts)
        local radius = blast['Nuke' .. which .. 'RingRadius']
        local amount = blast['Nuke' .. which .. 'RingDamage']
        local ticks = blast['Nuke' .. which .. 'RingTicks']
        local total = blast['Nuke' .. which .. 'RingTotalTime']
        local kind = blast.ReforgedBlast
        local selfToo = opts.hurtsLauncher or kind == 'strategic'
        local damageType = opts.normal and 'Normal' or blast.DamageData.DamageType
        local pos = blast:GetPosition()
        if total == 0 then
            Area(kind, blast:GetLauncher(), pos, radius, amount, damageType, true, selfToo)
        else
            local width = radius / ticks
            local wait = total / ticks
            Area(kind, blast:GetLauncher(), pos, width, amount, 'Normal', true, selfToo)
            WaitSeconds(wait)
            for i = 2, ticks do
                Ring(kind, blast:GetLauncher(), pos, width * (i - 1), width * i, amount, damageType, true, selfToo)
                WaitSeconds(wait)
            end
        end
    end

    -- bubble shields: a strategic blast passes through them
    local function Bubble(base)
        return Class(base) {
            OnGetDamageAbsorption = function(self, instigator, amount, type)
                if ReforgedNukeHit(instigator, type) == 'strategic' then return 0 end
                return base.OnGetDamageAbsorption(self, instigator, amount, type)
            end,

            OnDamage = function(self, instigator, amount, vector, type)
                if ReforgedNukeHit(instigator, type) == 'strategic' then return end
                return base.OnDamage(self, instigator, amount, vector, type)
            end,
        }
    end

    local function Personal(base)
        return Class(base) {
            ReforgedPersonal = true,

            CreateShieldMesh = function(self)
                base.CreateShieldMesh(self)
                self:SetCollisionShape('None')
            end,
        }
    end

    Shield = Bubble(Shield)
    AntiArtilleryShield = Bubble(AntiArtilleryShield)
    UnitShield = Personal(UnitShield)
end

-- F-sim-562 (fifth shift): when a shield generator's bubble is hit, the units guarding the generator with nothing else
-- queued go to restore it on the next beat (a repair order, then their guard again) instead of 7 to 11 beats later.
-- A guard with more orders queued is left alone, and so is everyone while the generator upgrades. What they pay is
-- the game's own repair cost, while the bubble is below full.
do
    local REPAIR = categories.REPAIR

    local function GuardsToWork(shield)
        local owner = shield.Owner
        if not owner or owner.Dead or owner:BeenDestroyed() or owner:IsUnitState('Upgrading') then return end
        local tick = GetGameTick()
        if owner.FixesGuardsCalled == tick then return end
        owner.FixesGuardsCalled = tick
        local list = {}
        for _, g in owner:GetGuards() or {} do
            if not g.Dead and not g:BeenDestroyed() and g:GetGuardedUnit() == owner
                and EntityCategoryContains(REPAIR, g) and not g:IsUnitState('Repairing')
                and table.getn(g:GetCommandQueue() or {}) <= 1 then
                table.insert(list, g)
            end
        end
        if table.getn(list) == 0 then return end
        IssueClearCommands(list)
        IssueRepair(list, owner)
        IssueGuard(list, owner)
    end

    local function Called(base)
        return Class(base) {
            OnDamage = function(self, instigator, amount, vector, type)
                local r = base.OnDamage(self, instigator, amount, vector, type)
                GuardsToWork(self)
                return r
            end,
        }
    end

    Shield = Called(Shield)
    AntiArtilleryShield = Called(AntiArtilleryShield)
end

-- F-sim-229, the personal bubble (ninth shift): a bubble shield whose blueprint has Defense.Shield.ReforgedPersonalBubble
-- (the Harbinger, ual0303, rules/63-fixes.lua) covers only its owner. While it is up, the shield itself has no collision;
-- the owner's own collision becomes a sphere of the bubble's size, so shells and beams stop at the bubble's edge and
-- strike the owner, and the damage is then handled as a personal shield's (lua/sim/Unit.lua of this package: the shield
-- first, the overkill to the unit). A unit standing inside the bubble is not covered. When the bubble goes down (shot
-- down, drained, switched off) the owner gets its blueprint's collision back. The bubble keeps its look. Being personal,
-- it has no part in the overspill between bubbles (F-sim-226).
do
    local function PersonalBubble(base)
        return Class(base) {
            OnCreate = function(self, spec)
                local o = spec and spec.Owner
                local bp = o and o.GetBlueprint and o:GetBlueprint()
                local sh = bp and bp.Defense and bp.Defense.Shield
                if sh and sh.ReforgedPersonalBubble then
                    self.ReforgedPersonal = true
                    self.ReforgedPersonalBubble = true
                end
                local r = base.OnCreate(self, spec)
                -- (a personal shield neither gives nor takes the balance's overspill, F-sim-226: the balance's
                -- bubble list leaves out a shield it marks gone)
                if self.ReforgedPersonalBubble then self.ReforgedGone = true end
                return r
            end,

            CreateShieldMesh = function(self)
                base.CreateShieldMesh(self)
                if not self.ReforgedPersonalBubble then return end
                self:SetCollisionShape('None')
                local o = self.Owner
                if o and not o.Dead and not o:BeenDestroyed() then
                    -- (centred on the owner's place, raised by the shield's vertical offset; weapons still aim at the
                    -- blueprint's centre, which lies inside it)
                    o:SetCollisionShape('Sphere', 0, self.ShieldVerticalOffset or 0, 0, (self.Size or 2) / 2)
                    o.ReforgedBubbleSphere = true
                end
            end,

            RemoveShield = function(self)
                base.RemoveShield(self)
                if not self.ReforgedPersonalBubble then return end
                local o = self.Owner
                if o and o.ReforgedBubbleSphere then
                    o.ReforgedBubbleSphere = nil
                    if not o:BeenDestroyed() then o:RevertCollisionShape() end
                end
            end,
        }
    end

    Shield = PersonalBubble(Shield)
end

-- F-sim-229 / F-sim-230 (eleventh shift): a shield's on state, entered while its unit is attached to something
-- (carried by a transport), sends the shield to the off state instead (the off state of the original's: no upkeep,
-- no mesh or bar, the unit's toggle bit untouched; the next on state recharges for ShieldEnergyDrainRechargeTime).
-- That covers every way back to on: a damage recharge or an energy drain ending, a toggle switched on, a mobile shield
-- recharging when loaded. The first run of the state, at the shield's creation, is exempt (a mobile shield fresh from
-- a factory counts as attached for a moment). A personal shield that is left up when the unit is loaded
-- (lua/sim/Unit.lua of this package) is not in this state's entry and so keeps going; unloading enables every shield.
do
    local function Aboard(base)
        return Class(base) {
            OnState = State {
                Main = function(self)
                    local o = self.Owner
                    if self.ReforgedOnceOn and o and not o:BeenDestroyed() and o:IsUnitState('Attached') then
                        ChangeState(self, self.OffState)
                        return
                    end
                    self.ReforgedOnceOn = true
                    return base.OnState.Main(self)
                end,

                IsOn = function(self)
                    return true
                end,
            },
        }
    end

    Shield = Aboard(Shield)
    AntiArtilleryShield = Aboard(AntiArtilleryShield)
    UnitShield = Aboard(UnitShield)
end

-- The impact flash of a shield that is gone (step 9, the errors list, 2026-12-25). A hit on a shield starts the flash
-- as a thread of its own (CreateImpactEffect, forked in the original's OnDamage); started by a shell's, a beam's or a
-- blast's damage after the beat's threads have run, that thread first runs in the next beat. A shield destroyed in the
-- beat of the hit is gone by then (its owner removed without being killed, as an upgrade's old shield generator is
-- the moment the upgrade is finished: the unit's trash takes the shield with it at the end of that beat), and the
-- original's first line, self:GetArmy(), logged "Game object has been destroyed" (shield.lua line 193: once in the
-- 38,000 ticks of the ten-LOUD-AI game played back for step 9). Only that thread ended, and it draws the flash,
-- nothing else. It now ends quietly: no flash for a shield that is no longer there, as before. IsDestroyed, not
-- BeenDestroyed: a shield whose removal is only queued still gets the original's flash, so every case the original
-- handled runs as it did.
do
    local function ImpactSafe(base)
        return Class(base) {
            CreateImpactEffect = function(self, vector)
                if IsDestroyed(self) then return end
                return base.CreateImpactEffect(self, vector)
            end,
        }
    end

    -- [shieldmarks] (2026-12-26, TODO 129, a player: "hit marks out over open ground", "they play on after the shield has
    -- fallen") A bubble's mark: on its shell when what struck was a blast with its middle outside (the original set the
    -- mark at the blast's middle), and gone with the bubble (the original kept it for its five seconds). Else as before.
    local function Marked(base)
        local function Clear(self)
            local marks = self.ReforgedMarks
            self.ReforgedMarks = nil
            for _, m in ipairs(marks or {}) do  -- (in the order they were made: the same on every PC of a game)
                if not m:BeenDestroyed() then m:Destroy() end
            end
        end
        return Class(base) {
            CreateImpactEffect = function(self, vector)
                if IsDestroyed(self) or not self:IsOn() then return end
                local mark = Entity { Owner = self.Owner }
                Warp(mark, self:GetPosition())
                if (self.ImpactMeshBp or '') ~= '' then
                    mark:SetMesh(self.ImpactMeshBp)
                    mark:SetDrawScale(self.Size)
                    mark:SetOrientation(OrientFromDir(Vector(-vector.x, -vector.y, -vector.z)), true)
                end
                local out = math.sqrt(vector.x * vector.x + vector.y * vector.y + vector.z * vector.z)
                out = math.min(out, (self.Size or 2 * out) / 2)
                for _, fx in self.ImpactEffects or {} do
                    CreateEmitterAtBone(mark, -1, self:GetArmy(), fx):OffsetEmitter(0, 0, out)
                end
                if not self.ReforgedMarks then self.ReforgedMarks = {} end
                table.insert(self.ReforgedMarks, mark)
                WaitSeconds(5)
                if self.ReforgedMarks then table.removeByValue(self.ReforgedMarks, mark) end
                if not mark:BeenDestroyed() then mark:Destroy() end
            end,

            RemoveShield = function(self)
                base.RemoveShield(self)
                Clear(self)
            end,

            OnDestroy = function(self)
                Clear(self)
                base.OnDestroy(self)
            end,
        }
    end

    Shield = Marked(Shield)
    AntiArtilleryShield = Marked(AntiArtilleryShield)
    UnitShield = ImpactSafe(UnitShield)
end
