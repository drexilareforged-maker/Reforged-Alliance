-- [reforged-weapons] (2026-12-11, builder tgt) The Reforged firing cycle (clean-room sim.md F-sim-337, 338, 339), a
-- Reforged hook (package "firing": joined to the end of /lua/sim/defaultweapons.lua after the balance package's, only
-- in a Reforged game; a Vanilla game never reads it). The weapon classes of every faction are made from this module's
-- DefaultProjectileWeapon and DefaultBeamWeapon after it loads, so the two classes below, each derived from the one
-- before it, take their place (the balance package's overcharge class stays underneath the projectile one).
--
--   F-sim-337 A missile launcher (CountedProjectile) that has unpacked for a launch order waits in its ready state for
--            as long as the unit's fire state is Hold Fire (1), and fires the moment it changes; meanwhile it cannot
--            fire (WeaponCanFire false, CanWeaponFire false). With the fire-state toggle the rules give the launchers
--            (data/fixes-stock/rules/60-firing.lua), several launchers loosed together leave on one tick.
--   F-sim-338 A launcher makes its missile only while the unit holds one of that kind, and a missile leaves the silo
--            only when a shell was made and still exists; the starting stock is capped at MaxProjectileStorage; the
--            reload clock leaves the unit's progress bar alone while the unit builds a missile.
--   F-sim-339 The reload always runs its full RackSalvoReloadTime (losing the target in it changes nothing); after it,
--            an automatic weapon with a target charges or gets ready, one without packs (unpacking, not locking
--            motion) or idles; a weapon that fires only after its charge charges only on a fire event; manual-fire
--            and fire-after-charge weapons idle after a reload; an unpacking weapon that loses its target in a salvo
--            reloads first if it has a reload time; a long muzzle charge (over 0.5 s) does the same, or idles; an idle
--            weapon that is still unpacked does not unpack again; a fire event while packing re-unpacks a weapon that
--            has not begun to pack yet, or a missile launcher (neither when ForceSingleFire); the ready state marks the
--            unit busy for a manual-fire weapon other than the overcharge, and not otherwise.
do
    local WeaponBase = Weapon  -- (the module's own local: /lua/sim/weapon.lua's Weapon)

    local function Counted(bp) return bp.CountedProjectile == true end
    local function ChargeTime(bp) return bp.RackSalvoChargeTime or 0 end
    local function ReloadTime(bp) return bp.RackSalvoReloadTime or 0 end
    -- a weapon that goes back to charge or ready by itself (not a manual-fire one, nor one that fires after its charge)
    local function Automatic(bp) return not bp.ManualFire and not bp.RackSalvoFiresAfterCharge end

    -- A state of the class Base with some of its fields replaced, as a plain State{} (no base state): every field the
    -- state Base[name] has of its own (its value differs from the class's) and then `own`. A state written as
    -- State(Base[name]) {...} would be made again for each class derived later with two bases, that class and
    -- Base[name], and a derived class with a method of its own of a name the state also has (the commander's
    -- overcharge weapon has its own OnFire) is then refused as ambiguous (class.lua); a plain state is made again
    -- with the derived class alone as its base, its own fields first, as the original's states are.
    local function StateFrom(Base, name, own)
        local base = Base[name]
        local spec = {}
        for k, v in base do
            if type(k) == 'string' and string.sub(k, 1, 2) ~= '__' and v ~= Base[k] then spec[k] = v end
        end
        for k, v in own do spec[k] = v end
        return State(spec)
    end

    local function ToChargeOrReady(self, bp)
        if ChargeTime(bp) > 0 then
            ChangeState(self, self.RackSalvoChargeState)
        else
            ChangeState(self, self.RackSalvoFireReadyState)
        end
    end

    -- One muzzle's shell (F-sim-338). A missile launcher makes it only with a missile of its kind in the silo, and
    -- takes the missile out only when a shell was made and still exists. self.ReforgedMade is set by CreateProjectile
    -- below; a script that makes its shell another way leaves it false, and the missile is taken as the original took
    -- it.
    local function FireMuzzle(self, bp, muzzle)
        if not Counted(bp) then
            self:CreateProjectileAtMuzzle(muzzle)
            return
        end
        local unit = self.unit
        local nuke = bp.NukeWeapon == true
        local stock
        if nuke then stock = unit:GetNukeSiloAmmoCount() else stock = unit:GetTacticalSiloAmmoCount() end
        if (stock or 0) < 1 then return end
        self.ReforgedMade = false
        self:CreateProjectileAtMuzzle(muzzle)
        local made = self.ReforgedMade
        self.ReforgedMade = nil
        if made ~= false and (not made or made:BeenDestroyed()) then return end
        if nuke then
            unit:NukeCreatedAtUnit()
            unit:RemoveNukeSiloAmmo(1)
        else
            unit:RemoveTacticalSiloAmmo(1)
        end
    end

    -- The salvo (the original's firing state, with FireMuzzle for each shell and the salvo cut short at once by a
    -- halt-fire order).
    local function FiringMain(self)
        self.unit:SetBusy(true)
        local bp = self:GetBlueprint()
        self:DestroyRecoilManips()
        local numRackFiring = self.CurrentRackSalvoNumber
        if bp.RackFireTogether == true then
            numRackFiring = table.getsize(bp.RackBones)
        end
        if not self:BeenDestroyed() and not self.unit:IsDead() then
            if bp.RenderFireClock and bp.RateOfFire > 0 then
                self:ForkThread(self.RenderClockThread, 1 / bp.RateOfFire)
            end
        end
        while self.CurrentRackSalvoNumber <= numRackFiring and not self.HaltFireOrdered do
            local rackInfo = bp.RackBones[self.CurrentRackSalvoNumber]
            local numMuzzlesFiring = bp.MuzzleSalvoSize
            if bp.MuzzleSalvoDelay == 0 then
                numMuzzlesFiring = table.getn(rackInfo.MuzzleBones)
            end
            local muzzleIndex = 1
            for i = 1, numMuzzlesFiring do
                if self.HaltFireOrdered then break end
                local muzzle = rackInfo.MuzzleBones[muzzleIndex]
                if rackInfo.HideMuzzle == true then
                    self.unit:ShowBone(muzzle, true)
                end
                if bp.MuzzleChargeDelay and bp.MuzzleChargeDelay > 0 then
                    if bp.Audio.MuzzleChargeStart then
                        self:PlaySound(bp.Audio.MuzzleChargeStart)
                    end
                    self:PlayFxMuzzleChargeSequence(muzzle)
                    if bp.NotExclusive then self.unit:SetBusy(false) end
                    WaitSeconds(bp.MuzzleChargeDelay)
                    if bp.NotExclusive then self.unit:SetBusy(true) end
                end
                self:PlayFxMuzzleSequence(muzzle)
                if rackInfo.HideMuzzle == true then
                    self.unit:HideBone(muzzle, true)
                end
                if self.HaltFireOrdered then break end
                FireMuzzle(self, bp, muzzle)
                muzzleIndex = muzzleIndex + 1
                if muzzleIndex > table.getn(rackInfo.MuzzleBones) then
                    muzzleIndex = 1
                end
                if bp.MuzzleSalvoDelay > 0 then
                    if bp.NotExclusive then self.unit:SetBusy(false) end
                    WaitSeconds(bp.MuzzleSalvoDelay)
                    if bp.NotExclusive then self.unit:SetBusy(true) end
                end
            end
            self:PlayFxRackReloadSequence()
            if self.CurrentRackSalvoNumber <= table.getn(bp.RackBones) then
                self.CurrentRackSalvoNumber = self.CurrentRackSalvoNumber + 1
            end
        end

        self:DoOnFireBuffs()
        self.FirstShot = false
        self:StartEconomyDrain()
        self:OnWeaponFired()
        self.HaltFireOrdered = false

        if self.CurrentRackSalvoNumber > table.getn(bp.RackBones) then
            self.CurrentRackSalvoNumber = 1
            if ReloadTime(bp) > 0 then
                ChangeState(self, self.RackSalvoReloadState)
            elseif ChargeTime(bp) > 0 then
                ChangeState(self, self.IdleState)
            elseif Counted(bp) and bp.WeaponUnpacks == true then
                ChangeState(self, self.WeaponPackingState)
            elseif Counted(bp) and not bp.WeaponUnpacks then
                ChangeState(self, self.IdleState)
            else
                ChangeState(self, self.RackSalvoFireReadyState)
            end
        elseif Counted(bp) and not bp.WeaponUnpacks then
            ChangeState(self, self.IdleState)
        elseif Counted(bp) and bp.WeaponUnpacks == true then
            ChangeState(self, self.WeaponPackingState)
        else
            ChangeState(self, self.RackSalvoFireReadyState)
        end
    end

    local function Spec(Base, beam)
        local spec = {
            -- (F-sim-338) which shell the last CreateProjectile made, for FireMuzzle
            CreateProjectile = function(self, bone)
                local proj = Base.CreateProjectile(self, bone)
                if self.ReforgedMade == false then self.ReforgedMade = proj end
                return proj
            end,

            -- (F-sim-338) the starting stock, at most MaxProjectileStorage
            AmmoThread = function(self, nuke, amount)
                local most = self:GetBlueprint().MaxProjectileStorage
                if most and amount and amount > most then amount = most end
                return Base.AmmoThread(self, nuke, amount)
            end,

            -- (F-sim-337) a launcher held by Hold Fire cannot fire
            CanWeaponFire = function(self)
                if self.ReforgedHolding then return false end
                return Base.CanWeaponFire(self)
            end,

            IdleState = StateFrom(Base, 'IdleState', {
                OnGotTarget = function(self)
                    local bp = self:GetBlueprint()
                    if Counted(bp) and not self:CanFire() then
                        return
                    end
                    if bp.WeaponUnpacks == true then
                        ChangeState(self, self.WeaponUnpackingState)
                    elseif ChargeTime(bp) > 0 then
                        -- (a weapon that fires after its charge charges on a fire event only: Idle's OnFire)
                        if not bp.RackSalvoFiresAfterCharge then
                            ChangeState(self, self.RackSalvoChargeState)
                        end
                    else
                        ChangeState(self, self.RackSalvoFireReadyState)
                    end
                end,

                OnFire = function(self)
                    local bp = self:GetBlueprint()
                    if bp.WeaponUnpacks == true and not self.ReforgedUnpacked then
                        ChangeState(self, self.WeaponUnpackingState)
                    elseif ChargeTime(bp) > 0 then
                        ChangeState(self, self.RackSalvoChargeState)
                    elseif bp.SkipReadyState == true then
                        ChangeState(self, self.RackSalvoFiringState)
                    else
                        ChangeState(self, self.RackSalvoFireReadyState)
                    end
                end,
            }),

            RackSalvoFiringState = StateFrom(Base, 'RackSalvoFiringState', {
                -- (F-sim-338) the clock leaves the progress bar alone while the unit builds a missile
                RenderClockThread = function(self, rof)
                    local clockTime = rof
                    local totalTime = clockTime
                    while clockTime > 0.0 and not self:BeenDestroyed() and not self.unit:IsDead() do
                        if not self.unit:IsUnitState('SiloBuildingAmmo') then
                            self.unit:SetWorkProgress(1 - clockTime / totalTime)
                        end
                        clockTime = clockTime - 0.1
                        WaitSeconds(0.1)
                    end
                end,

                Main = FiringMain,

                OnLostTarget = function(self)
                    WeaponBase.OnLostTarget(self)
                    local bp = self:GetBlueprint()
                    local reload = ReloadTime(bp) > 0
                    if bp.WeaponUnpacks == true then
                        if reload then
                            self.CurrentRackSalvoNumber = 1
                            ChangeState(self, self.RackSalvoReloadState)
                        else
                            ChangeState(self, self.WeaponPackingState)
                        end
                    elseif (bp.MuzzleChargeDelay or 0) > 0.5 then
                        self.CurrentRackSalvoNumber = 1
                        if reload then
                            ChangeState(self, self.RackSalvoReloadState)
                        else
                            ChangeState(self, self.IdleState)
                        end
                    end
                end,
            }),

            RackSalvoReloadState = StateFrom(Base, 'RackSalvoReloadState', {
                Main = function(self)
                    self.unit:SetBusy(true)
                    local bp = self:GetBlueprint()
                    self:PlayFxRackSalvoReloadSequence()
                    if bp.NotExclusive then self.unit:SetBusy(false) end
                    WaitSeconds(bp.RackSalvoReloadTime)
                    self:WaitForAndDestroyManips()
                    if bp.NotExclusive then self.unit:SetBusy(true) end
                    local has = self:WeaponHasTarget()
                    if has and Automatic(bp) then
                        ToChargeOrReady(self, bp)
                    elseif not has and bp.WeaponUnpacks == true and bp.WeaponUnpackLocksMotion ~= true then
                        ChangeState(self, self.WeaponPackingState)
                    else
                        ChangeState(self, self.IdleState)
                    end
                end,

                -- the reload runs to its end whatever happens to the target
                OnLostTarget = function(self)
                    WeaponBase.OnLostTarget(self)
                end,
            }),

            WeaponUnpackingState = StateFrom(Base, 'WeaponUnpackingState', {
                Main = function(self)
                    self.unit:SetBusy(true)
                    local bp = self:GetBlueprint()
                    if bp.WeaponUnpackLocksMotion then
                        self.unit:SetImmobile(true)
                    end
                    self:PlayFxWeaponUnpackSequence()
                    self.ReforgedUnpacked = true
                    ToChargeOrReady(self, bp)
                end,
            }),
        }

        if not beam then
            -- (TODO 119) An idle, packed launcher has nothing to pack. A launch weapon keeps the target of its last launch;
            -- IssueClearCommands (the launch rule's click without Shift, ReforgedLaunch) takes it away, and the original's
            -- answer, a repack, swallowed the new launch order's fire event. Only while idle: a target lost while the
            -- launcher unpacks (Stop) still packs it, without a launch. At the class's level, where the original has its
            -- handler: a handler in IdleState makes the name ambiguous for weapon classes derived from this one.
            spec.OnLostTarget = function(self)
                local bp = self:GetBlueprint()
                if Counted(bp) and bp.WeaponUnpacks == true and not self.ReforgedUnpacked
                    and getmetatable(self) == self.IdleState then
                    WeaponBase.OnLostTarget(self)
                    return
                end
                Base.OnLostTarget(self)
            end

            -- (the beam class keeps its own ready and packing states: they call this class's, the module's
            -- DefaultProjectileWeapon, by name)
            spec.RackSalvoFireReadyState = StateFrom(Base, 'RackSalvoFireReadyState', {
                Main = function(self)
                    local bp = self:GetBlueprint()
                    if bp.ManualFire and not bp.OverChargeWeapon then
                        self.unit:SetBusy(true)
                    else
                        self.unit:SetBusy(false)
                    end
                    self.WeaponCanFire = true
                    if self.EconDrain then
                        self.WeaponCanFire = false
                        WaitFor(self.EconDrain)
                        RemoveEconomyEvent(self.unit, self.EconDrain)
                        self.EconDrain = nil
                        self.WeaponCanFire = true
                    end
                    if Counted(bp) then
                        -- (F-sim-337) held while the unit is on Hold Fire, checked every tick
                        while self.unit:GetFireState() == 1 do
                            self.ReforgedHolding = true
                            self.WeaponCanFire = false
                            WaitTicks(1)
                        end
                        self.ReforgedHolding = false
                        self.WeaponCanFire = true
                        ChangeState(self, self.RackSalvoFiringState)
                    elseif bp.AnimationReload then
                        ChangeState(self, self.RackSalvoFiringState)
                    end
                end,

                OnExitState = function(self)
                    if self.ReforgedHolding then
                        self.ReforgedHolding = false
                        self.WeaponCanFire = true
                    end
                end,
            })

            spec.WeaponPackingState = StateFrom(Base, 'WeaponPackingState', {
                Main = function(self)
                    -- (loudai3, ui-80) a unit destroyed in the very beat its weapon starts to repack: the state ends here, quietly
                    -- (SetBusy on the destroyed unit logged "Game object has been destroyed" in 2 of 7 four-AI LOUD games)
                    if IsDestroyed(self.unit) then return end
                    self.unit:SetBusy(true)
                    local bp = self:GetBlueprint()
                    self.ReforgedPacking = false
                    -- (TODO 119: ReforgedLaunchWaiting is not wiped here: a launch order's fire event can come before this
                    -- thread's first turn. It is taken and cleared below, when the repack ends.)
                    WaitSeconds(bp.WeaponRepackTimeout)
                    self.ReforgedPacking = true
                    self:AimManipulatorSetEnabled(false)
                    self:PlayFxWeaponPackSequence()
                    self.ReforgedUnpacked = false
                    if bp.WeaponUnpackLocksMotion then
                        self.unit:SetImmobile(false)
                    end
                    -- (PR-83) A launch order given while the launcher repacks (ForceSingleFire ignores the fire event
                    -- then) is carried out as soon as the repack ends, when the unit still has a launch order: the
                    -- order's task waits for the unit to turn busy and would wait for ever otherwise.
                    local waiting = self.ReforgedLaunchWaiting
                    self.ReforgedLaunchWaiting = false
                    if waiting and Counted(bp) and bp.WeaponUnpacks == true and not self.unit:IsDead() then
                        local q = self.unit:GetCommandQueue()
                        local first = q and q[1]
                        -- (command types 12 Nuke and 13 Tactical, the engine's own numbers)
                        if first and (first.commandType == 12 or first.commandType == 13) then
                            ChangeState(self, self.WeaponUnpackingState)
                            return
                        end
                    end
                    ChangeState(self, self.IdleState)
                end,

                OnFire = function(self)
                    local bp = self:GetBlueprint()
                    if bp.ForceSingleFire then
                        if Counted(bp) then self.ReforgedLaunchWaiting = true end
                        return
                    end
                    if not self.ReforgedPacking or Counted(bp) then
                        ChangeState(self, self.WeaponUnpackingState)
                    end
                end,
            })
        end
        return spec
    end

    local ProjBase = DefaultProjectileWeapon
    local BeamBase = DefaultBeamWeapon
    DefaultProjectileWeapon = Class(ProjBase)(Spec(ProjBase, false))
    DefaultBeamWeapon = Class(BeamBase)(Spec(BeamBase, true))
end
