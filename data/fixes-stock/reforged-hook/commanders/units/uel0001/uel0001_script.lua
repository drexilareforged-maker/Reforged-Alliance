-- [cmd] Reforged UEF commander (ours, 2026-12-11; task Q3-sim area "Commanders", F-sim-205 in the clean-room notes
-- sim.md). A Reforged hook (package "commanders"), joined to the end of the game's own /units/UEL0001/UEL0001_script.lua
-- in a Reforged game only. The drones' rebuild:
--   - a drone that dies with its switch on (our hook of /units/UEA0001: the weapon toggle, on when it is made) is
--     rebuilt by the commander: the drone's own energy and mass, over its build time at the commander's build rate
--     of the moment, drained as an economy event (a stalled economy slows it; the progress shows as the commander's
--     work progress); when paid, a new drone at its docking bone, its switch on again;
--   - both drones dead: the rebuilds queue, the second after the first;
--   - a drone that dies with its switch off: its enhancement goes, as in the game (the right drone's alone when the
--     left one is being rebuilt);
--   - taking off a drone enhancement kills the drones and calls off every rebuild;
--   - a commander that dies during a rebuild makes nothing.
-- And its enhancements (F-sim-207): the nano-repair (DamageStabilization in the balance's rows; the original's key
-- DamageStablization too) is a lasting buff of more max health and regeneration, taken back with its removal; the
-- bubble shield (ShieldGeneratorField) has the shield switch; the gun's range upgrade also sets the reach of the
-- weapons named in ReforgedRangeLabels (the automatic overcharge's), and its removal the gun's blueprint reach.
-- (Not yet: the gun upgrade's muzzle on the upgrade barrel, a look only.)
do
    local Before = UEL0001
    -- the drones: enhancement name -> docking bone
    local Bones = { LeftPod = 'AttachSpecial02', RightPod = 'AttachSpecial01' }
    local BuffModule = import('/lua/sim/Buff.lua')
    -- the nano-repair's key: the balance's, and the original's (a mod may keep it)
    local NanoRepair = { DamageStabilization = true, DamageStablization = true }
    local NanoRepairRemove = { DamageStabilizationRemove = true, DamageStablizationRemove = true }

    UEL0001 = Class(Before) {
        -- the weapons whose reach follows the gun's range upgrade (a label the commander lacks is passed over)
        ReforgedRangeLabels = { 'AutoOverCharge' },

        -- (the dying drone tells its switch before it reports its death)
        ReforgedPodSwitch = function(self, pod, on)
            self.ReforgedPodRebuild = self.ReforgedPodRebuild or {}
            self.ReforgedPodRebuild[pod] = on and true or false
        end,

        NotifyOfPodDeath = function(self, pod)
            local rebuild = self.ReforgedPodRebuild and self.ReforgedPodRebuild[pod]
            if self.ReforgedPodRebuild then self.ReforgedPodRebuild[pod] = nil end
            -- (killed while an enhancement is taken off: the game's own handling, as for a switch that is off)
            if rebuild and not self.ReforgedPodRemoving and not self.Dead and Bones[pod] then
                self['Has' .. pod] = false
                self[pod] = nil
                self.ReforgedPodQueue = self.ReforgedPodQueue or {}
                table.insert(self.ReforgedPodQueue, pod)
                if not self.ReforgedPodThread then self.ReforgedPodThread = self:ForkThread(self.ReforgedPodRebuildThread) end
                self:RequestRefreshUI()
                return
            end
            -- (the right drone gone for good while the left one is being rebuilt: only the right one's enhancement
            --  goes, the slot holds the left one's again and its rebuild goes on)
            if pod == 'RightPod' and not self.ReforgedPodRemoving and not self.Dead and self.ReforgedPodQueue then
                local leftQueued = false
                for _, p in self.ReforgedPodQueue do
                    if p == 'LeftPod' then leftQueued = true end
                end
                if leftQueued then
                    self.HasRightPod = false
                    self.RightPod = nil
                    AddUnitEnhancement(self, 'LeftPod', 'Back')
                    self:RequestRefreshUI()
                    return
                end
            end
            return Before.NotifyOfPodDeath(self, pod)
        end,

        ReforgedPodRebuildThread = function(self)
            while self.ReforgedPodQueue and table.getn(self.ReforgedPodQueue) > 0 do
                local pod = self.ReforgedPodQueue[1]
                local eco = __blueprints['uea0001'].Economy or {}
                local rate = self:GetBuildRate()
                if not rate or rate <= 0 then rate = 1 end
                local time = (eco.BuildTime or 400) / rate
                self.ReforgedPodEvent = CreateEconomyEvent(self, eco.BuildCostEnergy or 0, eco.BuildCostMass or 0, time,
                    function(unit, progress) unit:SetWorkProgress(progress) end)
                WaitFor(self.ReforgedPodEvent)
                RemoveEconomyEvent(self, self.ReforgedPodEvent)
                self.ReforgedPodEvent = nil
                self:SetWorkProgress(0)
                table.remove(self.ReforgedPodQueue, 1)
                if self.Dead then break end
                self:ReforgedMakePod(pod)
            end
            self.ReforgedPodThread = nil
        end,

        -- a new drone at its docking bone (what the game's enhancement does, without fitting the enhancement again)
        ReforgedMakePod = function(self, pod)
            local location = self:GetPosition(Bones[pod])
            local drone = CreateUnitHPR('UEA0001', self:GetArmy(), location[1], location[2], location[3], 0, 0, 0)
            drone:SetParent(self, pod)
            drone:SetCreator(self)
            self.Trash:Add(drone)
            self['Has' .. pod] = true
            self[pod] = drone
            self:RequestRefreshUI()
        end,

        ReforgedPodCancel = function(self)
            self.ReforgedPodQueue = nil
            if self.ReforgedPodThread then
                KillThread(self.ReforgedPodThread)
                self.ReforgedPodThread = nil
            end
            if self.ReforgedPodEvent then
                RemoveEconomyEvent(self, self.ReforgedPodEvent)
                self.ReforgedPodEvent = nil
                self:SetWorkProgress(0)
            end
        end,

        CreateEnhancement = function(self, enh)
            -- (camp3, PR-90) the original's nano-repair key is misspelled (DamageStablization) and the campaign's own
            -- scripts use it (X1CA_006 mission 2's Brigadier Fletcher, the tutorial); the balance's rows renamed the
            -- blueprint's key, so the call stopped the mission's script with "an enhancement that doesnt exist": the
            -- map never expanded. The key the blueprint has is used in its place.
            local known = self:GetBlueprint().Enhancements
            if known and not known[enh] then
                if enh == 'DamageStablization' and known.DamageStabilization then enh = 'DamageStabilization'
                elseif enh == 'DamageStablizationRemove' and known.DamageStabilizationRemove then enh = 'DamageStabilizationRemove' end
            end
            if enh == 'LeftPodRemove' or enh == 'RightPodRemove' then
                self:ReforgedPodCancel()
                local was = self.ReforgedPodRemoving
                self.ReforgedPodRemoving = true
                Before.CreateEnhancement(self, enh)
                self.ReforgedPodRemoving = was
                return
            end
            Before.CreateEnhancement(self, enh)
            if NanoRepair[enh] then
                -- (F-sim-207) a lasting buff of its NewHealth more max health and NewRegenRate more regeneration; the
                -- game's own handling (of the original's key) sets the regeneration alone, which the buff then sets
                -- again with every other buff's share
                local name = 'ReforgedUEFNanoRepair_' .. enh
                if not Buffs[name] then
                    local bp = self:GetBlueprint().Enhancements[enh] or {}
                    BuffBlueprint { Name = name, DisplayName = name, BuffType = 'REFORGEDUEFNANOREPAIR', Stacks = 'REPLACE',
                        Duration = -1, Affects = { MaxHealth = { Add = bp.NewHealth or 0, Mult = 1.0 },
                            Regen = { Add = bp.NewRegenRate or 0, Mult = 1.0 } } }
                end
                BuffModule.ApplyBuff(self, name)
            elseif NanoRepairRemove[enh] then
                for key in NanoRepair do
                    local name = 'ReforgedUEFNanoRepair_' .. key
                    if Buffs[name] and BuffModule.HasBuff(self, name) then BuffModule.RemoveBuff(self, name) end
                end
            elseif enh == 'ShieldGeneratorField' then
                -- (F-sim-207) the bubble shield has the shield switch too
                self:AddToggleCap('RULEUTC_ShieldToggle')
            elseif enh == 'HeavyAntiMatterCannon' or enh == 'HeavyAntiMatterCannonRemove' then
                -- (F-sim-207) the gun's reach for the weapons that follow it (the automatic overcharge's)
                local r = nil
                if enh == 'HeavyAntiMatterCannon' then r = (self:GetBlueprint().Enhancements[enh] or {}).NewMaxRadius end
                if not r then
                    for _, w in self:GetBlueprint().Weapon or {} do
                        if w.Label == 'RightZephyr' then r = w.MaxRadius end
                    end
                end
                self.ReforgedWeaponRange = self.ReforgedWeaponRange or {}
                for _, label in self.ReforgedRangeLabels do
                    local w = r and self:GetWeaponByLabel(label)
                    if w then
                        w:ChangeMaxRadius(r)
                        self.ReforgedWeaponRange[label] = r
                    end
                end
            end
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            self:ReforgedPodCancel()
            Before.OnKilled(self, instigator, type, overkillRatio)
        end,
    }
    TypeClass = UEL0001
end

-- [cmd] (2026-12-11, F-sim-204) The start of the game: the warp-in keeps the game's own look and timings (hidden and
-- busy for 2.1 s, then the phase mesh for 6 s) but takes orders from the first beat (they run once the commander
-- shows), and the army's starting resources come 1 beat after the commander is made.
do
    local BeforeWarp = UEL0001
    UEL0001 = Class(BeforeWarp) {
        PlayCommanderWarpInEffect = function(self)
            BeforeWarp.PlayCommanderWarpInEffect(self)
            self:SetBlockCommandQueue(false)
            self.ReforgedWarpUnblocked = true
        end,

        GiveInitialResources = function(self)
            WaitTicks(1)
            if self.Dead then return end
            local bp = self:GetBlueprint()
            local brain = self:GetAIBrain()
            brain:GiveResource('Energy', bp.Economy.StorageEnergy)
            brain:GiveResource('Mass', bp.Economy.StorageMass)
        end,
    }
    TypeClass = UEL0001
end

-- [cmd] (2026-12-11, F-sim-206; fix-drones 2026-12-21, PR-62) The drones follow their owner's job: when it starts or
-- stops building, repairing or reclaiming, each drone whose first order is to assist or guard something else has its
-- orders cleared, and the engine makes the drone's own order of an empty queue, AssistCommander (the original's:
-- it helps at the owner's job, flies back when it ends and docks on the owner). Until 2026-12-21 this issued a Guard of
-- the owner instead (and turned the AssistCommander of an idle drone into one), and a guarding drone only stays near
-- its owner and never docks: the drones stayed where the last job was. Drones given other first orders by the
-- player (move, attack, patrol) keep them.
do
    local BeforeFollow = UEL0001
    local Assisting = { [9] = true, [15] = true }   -- BuildAssist, Guard (not 29, AssistCommander: the engine's own)
    local function DronesFollow(self)
        for _, pod in { self.LeftPod, self.RightPod } do
            if pod and not pod.Dead and not pod:BeenDestroyed() then
                local first = (pod:GetCommandQueue() or {})[1]
                if first and Assisting[first.commandType] then
                    IssueClearCommands({ pod })
                end
            end
        end
    end
    UEL0001 = Class(BeforeFollow) {
        OnStartBuild = function(self, unitBeingBuilt, order)
            local result = BeforeFollow.OnStartBuild(self, unitBeingBuilt, order)
            if not self.Dead then DronesFollow(self) end
            return result
        end,
        OnStopBuild = function(self, unitBeingBuilt)
            local result = BeforeFollow.OnStopBuild(self, unitBeingBuilt)
            if not self.Dead then DronesFollow(self) end
            return result
        end,
        OnStartReclaim = function(self, target)
            local result = BeforeFollow.OnStartReclaim(self, target)
            if not self.Dead then DronesFollow(self) end
            return result
        end,
        OnStopReclaim = function(self, target)
            local result = BeforeFollow.OnStopReclaim(self, target)
            if not self.Dead then DronesFollow(self) end
            return result
        end,
    }
    TypeClass = UEL0001
end

-- [cmd] (2026-12-11, F-sim-206) A drone docked on its commander cannot be targeted, and it keeps no "attached" state,
-- so the units assisting it go on assisting it (the engine ends a guard of an attached unit). Undocked, it can be
-- targeted again.
do
    local BeforeDock = UEL0001
    UEL0001 = Class(BeforeDock) {
        OnTransportAttach = function(self, bone, attachee)
            local result = BeforeDock.OnTransportAttach(self, bone, attachee)
            if attachee and attachee.Parent == self and not attachee.Dead then
                attachee:SetDoNotTarget(true)
                attachee:SetUnitState('Attached', false)
            end
            return result
        end,
        OnTransportDetach = function(self, bone, attachee)
            if attachee and attachee.Parent == self and not attachee.Dead then attachee:SetDoNotTarget(false) end
            return BeforeDock.OnTransportDetach(self, bone, attachee)
        end,
    }
    TypeClass = UEL0001
end
