-- [supcom-fork] (2026-12-11, builder fact) Assisting engineers join the task, not the builder (the clean-room notes
-- F-sim-301). A Reforged hook (package "engineering": the engine joins it to the end of /lua/sim/Unit.lua only in a
-- Reforged game, after the packages before it in name order). Unit becomes a class of its own made from the one it finds.
--   * An engineer that starts to reclaim: every engineer assisting it (guarding it; not INSIGNIFICANTUNIT) that is
--     repairing it, or that has no work of its own, has its orders cleared, is given a reclaim order on the same
--     target and then its assist order on the engineer again. (The game's guard helps a builder's construction and
--     repairs a damaged builder, but never helps a reclaim: an assister stood by or went on repairing.)
--   * A damaged engineer that starts a construction: every assister repairing it is given, the same way, a repair
--     order on the unit being built and then its assist order again.
--   * An engineer that starts to repair another engineer that is itself at work (building, repairing or reclaiming)
--     helps with that work instead: its orders are cleared, it is given the work's order, and then its order on the
--     engineer again (its assist order when it was assisting, else its repair order). A factory is no engineer: a
--     repair order on a factory repairs the factory.
--   Nothing changes when the assisted engineer is dead or has no work. The orders are given on the next tick (a script
--   thread), never from inside the engine's own build step.
do
    local Before = Unit

    local function Live(u) return u and not u.Dead and not u:BeenDestroyed() end
    local function Engineer(u) return EntityCategoryContains(categories.ENGINEER, u) end
    local function Ignored(u) return EntityCategoryContains(categories.INSIGNIFICANTUNIT, u) end

    -- what `u` works on now: 'build', unit; 'reclaim', target; or nil
    local function Work(u)
        if not Live(u) then return nil end
        local t = u.ReforgedAssistReclaim
        if t then
            if not t:BeenDestroyed() then return 'reclaim', t end
            return nil
        end
        local f = u:GetFocusUnit()
        if f and f ~= u and Live(f) and (u:IsUnitState('Building') or u:IsUnitState('Repairing')) then return 'build', f end
        return nil
    end

    local function Give(u, kind, target)
        if kind == 'reclaim' then
            IssueReclaim({ u }, target)
        else
            IssueRepair({ u }, target)
        end
    end

    -- the engineers assisting `self` that take its new work: those repairing it, and (`idle`) those with no work
    local function Assisters(self, idle)
        local out = {}
        for _, g in self:GetGuards() or {} do
            if Live(g) and g ~= self and Engineer(g) and not Ignored(g) and g:GetGuardedUnit() == self then
                local f = g:GetFocusUnit()
                if f == self or (idle and f == nil and not g:IsUnitState('Reclaiming') and not g:IsUnitState('Building')) then
                    table.insert(out, g)
                end
            end
        end
        return out
    end

    -- on the next tick, `self`'s assisters (as Assisters) are given its work, then their assist order again
    local function Redirect(self, kind, target, idle)
        self:ForkThread(function(self)
            WaitTicks(1)
            if not Live(self) or not target or target:BeenDestroyed() then return end
            local now, what = Work(self)
            if now ~= kind or what ~= target then return end
            for _, g in Assisters(self, idle) do
                IssueClearCommands({ g })
                Give(g, kind, target)
                IssueGuard({ g }, self)
            end
        end)
    end

    Unit = Class(Before) {
        OnStartReclaim = function(self, target)
            self.ReforgedAssistReclaim = target
            local r = Before.OnStartReclaim(self, target)
            if Engineer(self) and target then Redirect(self, 'reclaim', target, true) end
            return r
        end,

        OnStopReclaim = function(self, target)
            self.ReforgedAssistReclaim = nil
            return Before.OnStopReclaim(self, target)
        end,

        OnStartBuild = function(self, unitBeingBuilt, order)
            local r = Before.OnStartBuild(self, unitBeingBuilt, order)
            if not Engineer(self) or not unitBeingBuilt then return r end
            if order == 'Repair' then
                -- a repair on an engineer at work: help with its work
                local t = unitBeingBuilt
                if t ~= self and Engineer(t) and not Ignored(self) and Live(t) then
                    local guarding = self:GetGuardedUnit() == t
                    self:ForkThread(function(self)
                        WaitTicks(1)
                        if not Live(self) or self:GetFocusUnit() ~= t then return end
                        local kind, job = Work(t)
                        if not kind or job == self then return end
                        IssueClearCommands({ self })
                        Give(self, kind, job)
                        if guarding then IssueGuard({ self }, t) else IssueRepair({ self }, t) end
                    end)
                end
            elseif self:GetHealth() < self:GetMaxHealth() then
                -- a damaged engineer starts a construction: its repairing assisters help with it
                Redirect(self, 'build', unitBeingBuilt, false)
            end
            return r
        end,
    }
end
