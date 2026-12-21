-- [cmd] Reforged UEF commander drone (ours, 2026-12-11; task Q3-sim area "Commanders", F-sim-205 in the clean-room
-- notes sim.md). A Reforged hook (package "commanders"), joined to the end of the game's own
-- /units/UEA0001/UEA0001_script.lua in a Reforged game only. Each drone gets a switch of its own, the game's weapon
-- toggle (RULEUTC_WeaponToggle, a toggle the drone had no other use for), read as "rebuild me when I die": on when
-- the drone is made. As it dies the drone tells its commander the switch's state (ReforgedPodSwitch); the commander's
-- script (our hook of /units/UEL0001) rebuilds it or drops the enhancement.
do
    local Before = UEA0001
    UEA0001 = Class(Before) {
        SetParent = function(self, parent, podName)
            Before.SetParent(self, parent, podName)
            self:AddToggleCap('RULEUTC_WeaponToggle')
            self:SetScriptBit('RULEUTC_WeaponToggle', true)
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            local parent = self.Parent
            if parent and parent.ReforgedPodSwitch then
                parent:ReforgedPodSwitch(self.Pod, self:GetScriptBit('RULEUTC_WeaponToggle'))
            end
            Before.OnKilled(self, instigator, type, overkillRatio)
        end,
    }
    TypeClass = UEA0001
end

-- [cmd] (2026-12-11, F-sim-206) Units guarding a drone follow the drone's job: when it starts building or repairing,
-- each is told to repair (help build) that unit, and when it starts reclaiming, to reclaim that target, and then to
-- guard the drone again. The drone keeps them as its helpers while they work (they are no longer its guards then), so
-- its next job takes them along too; it lets them go when the job ends.
do
    local BeforeGuards = UEA0001
    local function Helpers(self)
        local list, seen = {}, {}
        for _, g in self:GetGuards() or {} do
            if not g.Dead and g:GetArmy() == self:GetArmy() and not seen[g] then seen[g] = true table.insert(list, g) end
        end
        for _, g in self.ReforgedHelpers or {} do
            if not g.Dead and not g:BeenDestroyed() and g:GetArmy() == self:GetArmy() and not seen[g] then seen[g] = true table.insert(list, g) end
        end
        return list
    end
    local function Redirect(self, target, reclaim)
        if not target or target.Dead or (target.BeenDestroyed and target:BeenDestroyed()) then return end
        local list = Helpers(self)
        self.ReforgedHelpers = list
        for _, g in list do
            IssueClearCommands({ g })
            if reclaim then IssueReclaim({ g }, target) else IssueRepair({ g }, target) end
            IssueGuard({ g }, self)
        end
    end
    UEA0001 = Class(BeforeGuards) {
        OnStartBuild = function(self, unitBeingBuilt, order)
            local result = BeforeGuards.OnStartBuild(self, unitBeingBuilt, order)
            if not self.Dead then Redirect(self, unitBeingBuilt, false) end
            return result
        end,
        OnStopBuild = function(self, unitBeingBuilt)
            self.ReforgedHelpers = nil
            return BeforeGuards.OnStopBuild(self, unitBeingBuilt)
        end,
        OnStartReclaim = function(self, target)
            local result = BeforeGuards.OnStartReclaim(self, target)
            if not self.Dead then Redirect(self, target, true) end
            return result
        end,
        OnStopReclaim = function(self, target)
            self.ReforgedHelpers = nil
            return BeforeGuards.OnStopReclaim(self, target)
        end,
    }
    TypeClass = UEA0001
end

-- [cmd] (2026-12-11, F-sim-206) A drone leaves no wreck.
do
    local BeforeWreck = UEA0001
    UEA0001 = Class(BeforeWreck) {
        CreateWreckage = function(self, overkillRatio) end,
    }
    TypeClass = UEA0001
end

-- [fix-drones] (2026-12-21, PR-62) This watcher is for a drone that has no dock: the lobby's drones option gives any
-- faction's commander drones that guard it. The UEF commander's and support commander's own drones are the engine's:
-- an empty queue makes their own order (AssistCommander), which helps at the carrier's job, flies back and docks; the
-- watcher leaves them alone (it had turned that order into a Guard, which stays near the carrier and never docks),
-- but for one the player sent to guard its carrier, or one still at a job its carrier gave up: that is let go to that
-- order when the carrier has nothing left for it.
-- [factory2] (2026-12-14, PR-62) A drone comes back to its carrier (the commander, support commander or, with the
-- lobby's drones option, any faction's commander) as soon as the carrier has nothing left for it: every half second,
-- when the carrier is not at work (no focus, not building, repairing, reclaiming, upgrading or enhancing, and not
-- on the move: the guard follows it then) for a second, and the drone only guards its carrier (or is idle), a drone
-- more than 4 from it flies back (also one still building what the carrier gave up: before this it finished the
-- abandoned structure alone, in the guard's Building state, and never came back)
-- (a move to it, then the guard of it again, so it helps with the carrier's next job). The engine's guard leaves an
-- engineer where it is while it stays within twice its build distance of the unit it guards (the original's rule),
-- so before this the drones stayed at the finished job. A drone the player gave any other order keeps it.
do
    local BeforeHome = UEA0001
    local Work = { 'Building', 'Repairing', 'Reclaiming', 'Upgrading', 'Enhancing' }
    local Standing = { [9] = true, [15] = true }   -- BuildAssist, Guard
    local function Busy(u)
        if u:GetFocusUnit() then return true end
        for _, s in Work do
            if u:IsUnitState(s) then return true end
        end
        return false
    end
    local function Home(self)
        local idle, away = 0, 0
        while true do
            WaitTicks(5)
            local p = self.Parent
            if self.Dead or not p or p.Dead or p:BeenDestroyed() then return end
            local first = (self:GetCommandQueue() or {})[1]
            local free = not first or first.commandType == 29 or (Standing[first.commandType] and self:GetGuardedUnit() == p)
            if p.LeftPod == self or p.RightPod == self or p.Pod == self then
                -- the carrier's own drone: the engine's assist order (AssistCommander) flies it back and docks it. Let
                -- go to that order, once the carrier has nothing left for it (nothing queued, no work, not walking):
                -- a drone the player sent to guard its carrier (a Guard stays near the carrier and never docks), and
                -- one still working at a job its carrier gave up (it would finish the abandoned structure first)
                away = 0
                local gone = not Busy(p) and not p:IsUnitState('Moving') and not (p:GetCommandQueue() or {})[1]
                local guarding = first and Standing[first.commandType] and self:GetGuardedUnit() == p
                local abandoned = first and first.commandType == 29 and self:GetFocusUnit()
                if gone and (guarding or abandoned) then
                    idle = idle + 1
                    if idle >= 2 then
                        IssueClearCommands({ self })
                        idle = 0
                    end
                else
                    idle = 0
                end
            elseif not free or Busy(p) then
                idle, away = 0, 0
            else
                local a, b = self:GetPosition(), p:GetPosition()
                local d = VDist2(a[1], a[3], b[1], b[3])
                if p:IsUnitState('Moving') then
                    -- the carrier walked off from the job (a drone still at it keeps building it): after 1 s a drone
                    -- more than 12 behind that is still working guards the carrier again
                    idle = 0
                    away = (d > 12 and self:GetFocusUnit()) and (away + 1) or 0
                    if away >= 2 then
                        IssueClearCommands({ self })
                        IssueGuard({ self }, p)
                        away = 0
                    end
                else
                    away = 0
                    idle = idle + 1
                    if idle >= 2 and d > 4 then
                        IssueClearCommands({ self })
                        IssueMove({ self }, b)
                        IssueGuard({ self }, p)
                        idle = 0
                    end
                end
            end
        end
    end
    UEA0001 = Class(BeforeHome) {
        SetParent = function(self, parent, podName)
            BeforeHome.SetParent(self, parent, podName)
            if not self.ReforgedHomeWatch then
                self.ReforgedHomeWatch = true
                self:ForkThread(Home)
            end
        end,
    }
    TypeClass = UEA0001
end