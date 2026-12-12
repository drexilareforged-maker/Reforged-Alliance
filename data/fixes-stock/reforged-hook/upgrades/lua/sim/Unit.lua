-- [supcom-fork] (2026-12-12, builder fact) Upgrades keep the damage, and the new shell cannot be hit (the clean-room
-- notes F-sim-309). A Reforged hook (package "upgrades": joined to the end of /lua/sim/Unit.lua only in a Reforged
-- game, after the packages before it in name order).
--   * While a structure upgrades, the new unit has no collision shape and takes no damage, so shots and blasts hit
--     the old structure; both come back when the upgrade is finished.
--   * The damage carries over as an amount: the engine's NotifyUpgrade gives the new unit the old one's health
--     fraction, so the old unit's health is first set to old max x (1 - damage / new max), in Unit.OnStopBuild (the
--     structures' upgrading state calls it before NotifyUpgrade). A tech 1 extractor missing 200 becomes a tech 2
--     extractor missing 200 (the original kept the fraction, so it gained health).
--   * A structure with a shield that starts an upgrade: each unit guarding it whose only order is that guard gets the
--     guard again a beat later (an engineer had kept repairing the shield).
--   * A factory that finishes an upgrade loses its collision shape at once, so the new one may build straight away.
do
    local Before = Unit
    local function Live(u) return u and not u.Dead and not u:BeenDestroyed() end
    local Shells = {}   -- entity id of an upgrade's new unit -> its builder's entity id, while it is a shell

    Unit = Class(Before) {
        OnStartBuild = function(self, built, order)
            local r = Before.OnStartBuild(self, built, order)
            if order == 'Upgrade' and built and not built:BeenDestroyed() and not built.Dead
                and EntityCategoryContains(categories.STRUCTURE, self) then
                Shells[built:GetEntityId()] = self:GetEntityId()
                built:SetCollisionShape('None')
                built:SetCanTakeDamage(false)
                if self.MyShield then
                    local guards = {}
                    for _, g in self:GetGuards() or {} do
                        if Live(g) and table.getn(g:GetCommandQueue() or {}) == 1 then table.insert(guards, g) end
                    end
                    if guards[1] then
                        ForkThread(function()
                            WaitTicks(1)
                            for _, g in guards do
                                if Live(g) and Live(self) then
                                    IssueClearCommands({ g })
                                    IssueGuard({ g }, self)
                                end
                            end
                        end)
                    end
                end
            end
            return r
        end,

        OnStopBuild = function(self, built, order)
            if built and not built:BeenDestroyed() and Shells[built:GetEntityId()] == self:GetEntityId() and built:GetFractionComplete() >= 1 then
                Shells[built:GetEntityId()] = nil
                if Live(self) then
                    local oldMax, newMax = self:GetMaxHealth(), built:GetMaxHealth()
                    if oldMax > 0 and newMax > 0 then
                        local damage = math.max(0, oldMax - self:GetHealth())
                        local h = oldMax * (1 - math.min(damage, newMax - 1) / newMax)
                        if h ~= self:GetHealth() then self:SetHealth(self, h) end
                    end
                    if EntityCategoryContains(categories.FACTORY, self) then self:SetCollisionShape('None') end
                end
                built:RevertCollisionShape()
                built:SetCanTakeDamage(true)
            end
            return Before.OnStopBuild(self, built, order)
        end,
    }
end
