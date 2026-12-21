-- [cmd] Reforged UEF support commander (ours, 2026-12-11; task Q3-sim area "Commanders", F-sim-205 in the clean-room
-- notes sim.md). A Reforged hook (package "commanders"), joined to the end of the game's own
-- /units/UEL0301/UEL0301_script.lua in a Reforged game only. Its drone's rebuild, as the commander's (our hook of
-- /units/UEL0001) but at a fixed cost: 1600 energy and 160 mass over 10 s, drained as an economy event. A drone that
-- dies with its switch off takes its enhancement with it, as in the game; taking the drone enhancement off calls the
-- rebuild off; a support commander that dies during a rebuild makes nothing.
do
    local Before = UEL0301
    local ENERGY, MASS, SECONDS = 1600, 160, 10

    UEL0301 = Class(Before) {
        ReforgedPodSwitch = function(self, pod, on)
            self.ReforgedPodRebuildOn = on and true or false
        end,

        NotifyOfPodDeath = function(self, pod)
            local rebuild = self.ReforgedPodRebuildOn
            self.ReforgedPodRebuildOn = nil
            if rebuild and not self.ReforgedPodRemoving and not self.Dead then
                self.Pod = nil
                if not self.ReforgedPodThread then self.ReforgedPodThread = self:ForkThread(self.ReforgedPodRebuildThread) end
                self:RequestRefreshUI()
                return
            end
            return Before.NotifyOfPodDeath(self, pod)
        end,

        ReforgedPodRebuildThread = function(self)
            self.ReforgedPodEvent = CreateEconomyEvent(self, ENERGY, MASS, SECONDS,
                function(unit, progress) unit:SetWorkProgress(progress) end)
            WaitFor(self.ReforgedPodEvent)
            RemoveEconomyEvent(self, self.ReforgedPodEvent)
            self.ReforgedPodEvent = nil
            self:SetWorkProgress(0)
            self.ReforgedPodThread = nil
            if self.Dead then return end
            local location = self:GetPosition('AttachSpecial01')
            local drone = CreateUnitHPR('UEA0003', self:GetArmy(), location[1], location[2], location[3], 0, 0, 0)
            drone:SetParent(self, 'Pod')
            drone:SetCreator(self)
            self.Trash:Add(drone)
            self.Pod = drone
            self:RequestRefreshUI()
        end,

        ReforgedPodCancel = function(self)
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
            if enh == 'PodRemove' then
                self:ReforgedPodCancel()
                local was = self.ReforgedPodRemoving
                self.ReforgedPodRemoving = true
                Before.CreateEnhancement(self, enh)
                self.ReforgedPodRemoving = was
                return
            end
            return Before.CreateEnhancement(self, enh)
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            self:ReforgedPodCancel()
            Before.OnKilled(self, instigator, type, overkillRatio)
        end,
    }
    TypeClass = UEL0301
end

-- [cmd] (2026-12-11, F-sim-206; fix-drones 2026-12-21, PR-62) The drones follow their owner's job: when it starts or
-- stops building, repairing or reclaiming, each drone whose first order is to assist or guard something else has its
-- orders cleared, and the engine makes the drone's own order of an empty queue, AssistCommander (the original's:
-- it helps at the owner's job, flies back when it ends and docks on the owner). Until 2026-12-21 this issued a Guard of
-- the owner instead (and turned the AssistCommander of an idle drone into one), and a guarding drone only stays near
-- its owner and never docks: the drones stayed where the last job was. Drones given other first orders by the
-- player (move, attack, patrol) keep them.
do
    local BeforeFollow = UEL0301
    local Assisting = { [9] = true, [15] = true }   -- BuildAssist, Guard (not 29, AssistCommander: the engine's own)
    local function DronesFollow(self)
        for _, pod in { self.Pod } do
            if pod and not pod.Dead and not pod:BeenDestroyed() then
                local first = (pod:GetCommandQueue() or {})[1]
                if first and Assisting[first.commandType] then
                    IssueClearCommands({ pod })
                end
            end
        end
    end
    UEL0301 = Class(BeforeFollow) {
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
    TypeClass = UEL0301
end

-- [cmd] (2026-12-11, F-sim-206) A drone docked on its support commander cannot be targeted, and it keeps no "attached"
-- state, so the units assisting it go on assisting it (the engine ends a guard of an attached unit). Undocked, it can
-- be targeted again.
do
    local BeforeDock = UEL0301
    UEL0301 = Class(BeforeDock) {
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
    TypeClass = UEL0301
end
