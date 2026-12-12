-- [U4] (bugs1, 2026-12-11; F-sim-433) Reforged's restrict hook of /lua/sim/Unit.lua, Reforged games only (a Vanilla
-- game never reads reforged-hook). The engine already refuses to start a factory's or an engineer's build of a unit
-- its army may not build; an upgrade is not asked. So a unit that starts building, or upgrading into, a unit of the
-- lobby's restriction list (ScenarioInfo.ReforgedRestricted, our fixes' simInit.lua) stops: a beat later, out of the
-- build's own beat (a clear inside OnStartBuild would end the task the engine is still running), its orders are
-- cleared, which ends an upgrade as a cancelled one (the engine removes the new unit and the old one goes back to
-- idle), and the new unit, if still there unfinished, is removed. Repairs are left alone (a gifted or captured
-- restricted unit may still be repaired and finished), and so is a campaign. Only the simulation's state decides.
do
    local Before = Unit
    Unit = Class(Before) {
        OnStartBuild = function(self, built, order)
            local result = Before.OnStartBuild(self, built, order)
            local restricted = ScenarioInfo.ReforgedRestricted
            if restricted and order ~= 'Repair' and built and built.GetUnitId and not built.Dead
                and ScenarioInfo.type ~= 'campaign' then
                local id = string.lower(built:GetUnitId() or '')
                if restricted[id] and built:GetFractionComplete() <= 0 then
                    LOG(string.format("Reforged: army %d may not build %s in this game (%s): stopped", self:GetArmy(), id, tostring(order)))
                    ForkThread(function()
                        WaitTicks(1)
                        if not self.Dead and not self:BeenDestroyed() then IssueClearCommands({ self }) end
                        WaitTicks(1)
                        if not built:BeenDestroyed() and not built.Dead and built:GetFractionComplete() < 1 then
                            built:Destroy()
                        end
                    end)
                end
            end
            return result
        end,
    }
end
