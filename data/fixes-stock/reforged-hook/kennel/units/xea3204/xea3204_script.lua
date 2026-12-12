-- [supcom-fork] (2026-12-12, builder fact) The UEF engineering station's drone (xea3204) passes its job to the units
-- assisting it (the clean-room notes F-sim-311; the commander drones have the same from the commanders package). A
-- Reforged hook (package "kennel"), joined to the end of the game's own /units/XEA3204/XEA3204_script.lua in a
-- Reforged game only. When the drone starts building or repairing, each unit guarding it is told to repair (help
-- build) that unit, and when it starts reclaiming, to reclaim that target, and then to guard the drone again. The drone
-- keeps them as its helpers while they work (they are no longer its guards then), so its next job takes them along
-- too; it lets them go when the job ends. (The drone leaves no wreck: the wrecks package's rule for POD units.)
do
    local Before = XEA3204
    local function Live(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function Helpers(self)
        local list, seen = {}, {}
        for _, g in self:GetGuards() or {} do
            if Live(g) and g:GetArmy() == self:GetArmy() and not seen[g] then seen[g] = true table.insert(list, g) end
        end
        for _, g in self.ReforgedHelpers or {} do
            if Live(g) and g:GetArmy() == self:GetArmy() and not seen[g] then seen[g] = true table.insert(list, g) end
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
    XEA3204 = Class(Before) {
        OnStartBuild = function(self, unitBeingBuilt, order)
            local result = Before.OnStartBuild(self, unitBeingBuilt, order)
            if not self.Dead then Redirect(self, unitBeingBuilt, false) end
            return result
        end,
        OnStopBuild = function(self, unitBeingBuilt)
            self.ReforgedHelpers = nil
            return Before.OnStopBuild(self, unitBeingBuilt)
        end,
        OnStartReclaim = function(self, target)
            local result = Before.OnStartReclaim(self, target)
            if not self.Dead then Redirect(self, target, true) end
            return result
        end,
        OnStopReclaim = function(self, target)
            self.ReforgedHelpers = nil
            return Before.OnStopReclaim(self, target)
        end,
    }
    TypeClass = XEA3204
end
