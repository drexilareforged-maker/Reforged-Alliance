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
