-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-522) Reforged games only (a Reforged hook, package
-- "fixes"). The Galactic Colossus's death thread deals its own area damage (DamageArea, the blueprint's death weapon values)
-- whatever its state, so one killed while it was still being built set off the full blast in the base or factory that
-- built it. Here the blast is dealt only by a Galactic Colossus at least 50 % built. The death thread
-- looks DamageArea up in this script's own module, so the module gets its own DamageArea, which holds back the dying
-- unit's blast below that share and passes everything else to the engine's.
do
    local DamageAreaOfGame = DamageArea
    local built = 0.5
    DamageArea = function(instigator, position, radius, damage, kind, friendly)
        if type(instigator) == 'table' and instigator.GetFractionComplete and instigator.BeenDestroyed
            and not instigator:BeenDestroyed() and instigator:GetFractionComplete() < built then
            return
        end
        return DamageAreaOfGame(instigator, position, radius, damage, kind, friendly)
    end
end

-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-610) Reforged games only. The Galactic Colossus's tractor
-- claws. The original's claw stayed fixed on a target it could not take (a structure, a commander...) and killed a
-- pulled unit outright, at full health, at the arm. Here:
--   * A claw holds one unit at a time. A unit another claw (of any Colossus) holds is refused, and so is a radar blip
--     whose unit is more than 10 away (jamming); on a refusal the claw drops its target and rests 5 ticks. (The
--     blueprint's target restrictions, rules data, keep structures, commanders, experimentals, ships and support
--     commanders out; the same list is checked here as well.)
--   * The pull: the arm reaches out, the unit is taken, its orders are cleared and it cannot be targeted while it
--     moves; it comes in at 16 (tech 1), 13 (tech 2, or no tech) or 10 (tech 3).
--   * At the arm it can be targeted again and takes the claw's damage (weapon blueprint ReforgedClawDamage, 240 if
--     not given) every ReforgedClawInterval + 1 ticks (10 if not given) while its health is at least that damage + 1.
--     Then it is let go: an aircraft is killed, a unit over water is removed at once, any other unit falls and is
--     killed where it lands (its wreck there; the trees within 3 are struck by a burning blow, those within 2 also
--     knocked over).
--   * The main beam leaves a unit a claw holds.
--   * A held unit killed or removed by something else frees its claw at once; when the Colossus dies, the units it
--     holds are let go alive and can be targeted again, and the claws switch off.
-- Not done: the pulled unit's tumbling on its way in (a look only).
do
    local Base = TypeClass
    local DefaultBeamWeapon = import('/lua/sim/defaultweapons.lua').DefaultBeamWeapon
    local EffectTemplate = import('/lua/effecttemplates.lua')
    local Refused = categories.STRUCTURE + categories.COMMAND + categories.EXPERIMENTAL + categories.NAVAL
        + categories.SUBCOMMANDER
    local ClawLabels = { 'RightArmTractor', 'LeftArmTractor' }

    local function Gone(u) return not u or u.Dead or u:BeenDestroyed() end
    local function Standing(u) return u and not u:BeenDestroyed() and u or nil end

    -- the unit a claw would take for its target: the unit itself, or a blip's unit when it is within 10 of the blip
    local function RealOf(target)
        if not target then return nil end
        if IsUnit(target) then return target end
        local unit = target.GetSource and target:GetSource()
        if not unit or not IsUnit(unit) or unit:BeenDestroyed() then return nil end
        local a, b = unit:GetPosition(), target:GetPosition()
        if VDist2(a[1], a[3], b[1], b[3]) > 10 then return nil end
        return unit
    end

    local function PullSpeed(u)
        if EntityCategoryContains(categories.TECH1, u) then return 16 end
        if EntityCategoryContains(categories.TECH3, u) then return 10 end
        return 13
    end

    -- the burning blow (within 3) and the knocking blow (within 2) on the trees where a dropped unit lands
    local function TreeBurst(by, pos)
        local x, z = pos[1], pos[3]
        for _, e in GetReclaimablesInRect(x - 3, z - 3, x + 3, z + 3) or {} do
            if IsProp(e) and not e:BeenDestroyed() and e.OnDamage then
                local p = e:GetPosition()
                local dx, dz = p[1] - x, p[3] - z
                local d = math.sqrt(dx * dx + dz * dz)
                if d <= 3 then
                    if d > 0.01 then dx, dz = dx / d, dz / d else dx, dz = 1, 0 end
                    e:OnDamage(by, 1, { dx, 0, dz }, 'Fire')
                    if d <= 2 and not e:BeenDestroyed() then e:OnDamage(by, 1, { dx, 0, dz }, 'Force') end
                end
            end
        end
    end

    -- a dropped unit falls (the engine's fall for a unit let go in the air) and is killed where it comes down
    local function FallThenDie(unit, colossus)
        WaitTicks(1)
        local ticks = 0
        while not Gone(unit) do
            local p = unit:GetPosition()
            if p[2] - GetTerrainHeight(p[1], p[3]) < 0.3 or ticks >= 100 then
                TreeBurst(unit, p)
                unit:Kill(Standing(colossus), 'Normal', 0)
                return
            end
            ticks = ticks + 1
            WaitTicks(1)
        end
    end

    local function MakeClaw(Parent)
        return Class(Parent) {
            PlayFxBeamStart = function(self, muzzle)
                if self.ReforgedHeld or self.ReforgedResting then return end
                local real = RealOf(self:GetCurrentTarget())
                if Gone(real) or real.ReforgedClawHold or EntityCategoryContains(Refused, real) then
                    return self:ReforgedRefuse()
                end
                for _, fx in EffectTemplate.ACollossusTractorBeamVacuum01 do
                    CreateEmitterAtEntity(real, real:GetArmy(), fx):ScaleEmitter(0.25 * real:GetFootPrintSize() / 0.5)
                end
                DefaultBeamWeapon.PlayFxBeamStart(self, muzzle)
                self.ReforgedHeld = real
                real.ReforgedClawHold = self
                self:ReforgedLeaveToClaw(real)
                self.ReforgedPull = self:ForkThread(self.ReforgedPullThread, real)
                self.ReforgedWatch = self:ForkThread(self.ReforgedWatchThread, real)
            end,

            -- a refusal: the target is dropped and the claw rests 5 ticks before it looks again
            ReforgedRefuse = function(self)
                self.ReforgedResting = true
                self:ResetTarget()
                self:SetEnabled(false)
                self:ForkThread(function(w)
                    WaitTicks(5)
                    w.ReforgedResting = nil
                    if not w.unit.Dead and not w.ReforgedOff then w:SetEnabled(true) end
                end)
            end,

            -- the main beam leaves the unit this claw holds
            ReforgedLeaveToClaw = function(self, real)
                local eye = self.unit:GetWeaponByLabel('EyeWeapon')
                if eye and RealOf(eye:GetCurrentTarget()) == real then eye:ResetTarget() end
            end,

            ReforgedPullThread = function(self, real)
                local bp = self:GetBlueprint()
                local muzzle = bp.MuzzleSpecial
                if not muzzle then
                    self.ReforgedPull = nil
                    return self:ReforgedEnd(real)
                end
                real:SetDoNotTarget(true)
                IssueClearCommands({ real })
                local dist = VDist3(self.unit:GetPosition(muzzle), real:GetPosition())
                self.ReforgedSlider = CreateSlider(self.unit, muzzle, 0, 0, dist, -1, true)
                WaitTicks(1)
                WaitFor(self.ReforgedSlider)
                real:AttachBoneTo(-1, self.unit, muzzle)
                if self.AimControl then self.AimControl:SetResetPoseTime(10) end
                self.ReforgedSlider:SetSpeed(PullSpeed(real))
                self.ReforgedSlider:SetGoal(0, 0, 0)
                WaitTicks(1)
                WaitFor(self.ReforgedSlider)
                -- at the arm
                real:SetDoNotTarget(false)
                local damage = bp.ReforgedClawDamage or 240
                local every = (bp.ReforgedClawInterval or 10) + 1
                while not Gone(real) and real:GetHealth() >= damage + 1 do
                    Damage(self.unit, self.unit:GetPosition(muzzle), real, damage, 'Normal')
                    WaitTicks(every)
                end
                self.ReforgedPull = nil
                self:ReforgedRelease(real)
            end,

            ReforgedWatchThread = function(self, real)
                while not Gone(real) do
                    self:ReforgedLeaveToClaw(real)
                    WaitTicks(1)
                end
                -- killed or removed by something else: the claw is free at once
                self.ReforgedWatch = nil
                if self.ReforgedPull then
                    KillThread(self.ReforgedPull)
                    self.ReforgedPull = nil
                end
                self:ReforgedEnd(real)
            end,

            -- the hold ends: the slider goes, the unit is let go (a land unit falls) and can be targeted again
            ReforgedEnd = function(self, real, quiet)
                if real and real.ReforgedClawHold == self then real.ReforgedClawHold = nil end
                self.ReforgedHeld = nil
                if self.ReforgedSlider then
                    self.ReforgedSlider:Destroy()
                    self.ReforgedSlider = nil
                end
                if real and not real:BeenDestroyed() then
                    if real:GetParent() == self.unit then real:DetachFrom() end
                    if not real.Dead then real:SetDoNotTarget(false) end
                end
                if not quiet then
                    if self.AimControl then self.AimControl:SetResetPoseTime(2) end
                    if not self.unit.Dead then self:ResetTarget() end
                end
            end,

            ReforgedRelease = function(self, real)
                if self.ReforgedWatch then
                    KillThread(self.ReforgedWatch)
                    self.ReforgedWatch = nil
                end
                if Gone(real) then return self:ReforgedEnd(real) end
                local muzzle = self:GetBlueprint().MuzzleSpecial
                for _, fx in EffectTemplate.ACollossusTractorBeamCrush01 do
                    CreateEmitterAtBone(self.unit, muzzle, self.unit:GetArmy(), fx)
                end
                local air = EntityCategoryContains(categories.AIR, real)
                local p = real:GetPosition()
                if not air and GetSurfaceHeight(p[1], p[3]) > GetTerrainHeight(p[1], p[3]) then
                    real.ReforgedClawHold = nil
                    real:Destroy()
                    return self:ReforgedEnd(nil)
                end
                self:ReforgedEnd(real)
                if air then
                    real:Kill(self.unit, 'Normal', 0)
                else
                    ForkThread(FallThenDie, real, self.unit)
                end
            end,

            -- the Colossus dies or is removed: the unit held is let go alive; a dying Colossus's claws switch off
            ReforgedLetGo = function(self, dying)
                local real = self.ReforgedHeld
                if self.ReforgedPull then KillThread(self.ReforgedPull) self.ReforgedPull = nil end
                if self.ReforgedWatch then KillThread(self.ReforgedWatch) self.ReforgedWatch = nil end
                if real or self.ReforgedSlider then self:ReforgedEnd(real, not dying) end
                if dying then
                    self.ReforgedOff = true
                    self:SetEnabled(false)
                end
            end,
        }
    end

    local Weapons = {}
    for label, class in Base.Weapons do Weapons[label] = class end
    for _, label in ClawLabels do Weapons[label] = MakeClaw(Base.Weapons[label]) end

    local function LetGoAll(self, dying)
        for _, label in ClawLabels do
            local w = self:GetWeaponByLabel(label)
            if w and w.ReforgedLetGo then w:ReforgedLetGo(dying) end
        end
    end

    TypeClass = Class(Base) {
        Weapons = Weapons,

        OnKilled = function(self, instigator, kind, overkillRatio)
            LetGoAll(self, true)
            Base.OnKilled(self, instigator, kind, overkillRatio)
        end,

        OnDestroy = function(self)
            if not self.Dead then LetGoAll(self, false) end
            Base.OnDestroy(self)
        end,
    }
end

-- [fixes] (2026-12-11, builder bugs2, seventh shift; clean-room sim.md F-sim-611) Reforged games only. A walking
-- Galactic Colossus kept firing at (or turning toward) a target it had left behind it, out of its weapons' reach. Here,
-- every 3 ticks while it moves, each of its weapons whose target lies behind it (the direction to the target makes
-- more than a right angle with the way it is going) drops that target and takes the nearest enemy ahead of it within
-- its reach that it may target; with none, it looks for a new one as usual. A Colossus standing still keeps its
-- targets. The claws are left to their own rules (F-sim-610 above: a held unit is pulled in from
-- wherever it is).
do
    local Base = TypeClass
    local Claws = { RightArmTractor = true, LeftArmTractor = true }

    -- the nearest enemy ahead within the weapon's reach that the weapon may target (not in the air for a weapon that
    -- cannot fire at the air, nothing its blueprint rules out), or nil
    local function Ahead(self, w, p, vx, vz)
        local bp = w:GetBlueprint()
        local reach = bp.MaxRadius or 0
        if reach <= 0 then return nil end
        local cats = categories.ALLUNITS
        if bp.TargetRestrictDisallow then cats = cats - ParseEntityCategory(bp.TargetRestrictDisallow) end
        local layers = bp.FireTargetLayerCapsTable and bp.FireTargetLayerCapsTable[self:GetCurrentLayer()] or ''
        if not string.find(layers, 'Air') then cats = cats - categories.AIR end
        local best, bestD = nil, nil
        for _, u in self:GetAIBrain():GetUnitsAroundPoint(cats, p, reach, 'Enemy') or {} do
            if not u.Dead and not u:BeenDestroyed() then
                local q = u:GetPosition()
                local dx, dz = q[1] - p[1], q[3] - p[3]
                local d = dx * dx + dz * dz
                if dx * vx + dz * vz > 0 and (not bestD or d < bestD) then best, bestD = u, d end
            end
        end
        return best
    end

    local function Behind(self)
        while not self.Dead and not self:BeenDestroyed() do
            WaitTicks(3)
            if self.Dead or self:BeenDestroyed() then return end
            local vx, vy, vz = self:GetVelocity()
            if math.abs(vx) + math.abs(vz) > 0.0001 then
                local p = self:GetPosition()
                for i = 1, self:GetWeaponCount() do
                    local w = self:GetWeapon(i)
                    local label = w and w:GetBlueprint().Label
                    if w and not Claws[label] then
                        local t = w:GetCurrentTarget()
                        if t and t.GetPosition and not (t.BeenDestroyed and t:BeenDestroyed()) then
                            local q = t:GetPosition()
                            if (q[1] - p[1]) * vx + (q[3] - p[3]) * vz < 0 then
                                local ahead = Ahead(self, w, p, vx, vz)
                                if ahead then w:SetTargetEntity(ahead) else w:ResetTarget() end
                            end
                        end
                    end
                end
            end
        end
    end

    TypeClass = Class(Base) {
        OnStopBeingBuilt = function(self, builder, layer)
            Base.OnStopBeingBuilt(self, builder, layer)
            if not self.ReforgedBehindWatch then self.ReforgedBehindWatch = self:ForkThread(Behind) end
        end,
    }
end
