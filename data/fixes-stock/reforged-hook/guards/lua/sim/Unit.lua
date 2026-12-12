-- [supcom-fork] (2026-12-12, builder fact) Build guards (the clean-room notes F-sim-307). A Reforged hook (package
-- "guards": joined to the end of /lua/sim/Unit.lua only in a Reforged game, after the packages before it in name
-- order). The two other parts of 307 are already in place: a build of a restricted unit is stopped at its start
-- (the engine's refusal, and the restrict package), and a unit's General.ReforgedUpgradeOnly list removes one of
-- those units begun other than by upgrading (the fixes package; rules/58-guards.lua adds the UEF engineering station).
--   * A unit of the lobby's restriction list (ScenarioInfo.ReforgedRestricted) that is built to the end anyway (a
--     build begun before, or finished by a repair or an assist) is destroyed as it is finished. Units made whole by a
--     script (a scenario's, the station's drones) and repairs of finished units are not touched; nor is a campaign.
--   * A unit that fails to be built loses its collision shape at once and is removed a beat later, not in the same
--     beat (the original removed it at once).
do
    local Before = Unit

    Unit = Class(Before) {
        OnStartBeingBuilt = function(self, builder, layer)
            self.ReforgedBuiltByUnit = true
            return Before.OnStartBeingBuilt(self, builder, layer)
        end,

        OnStopBeingBuilt = function(self, builder, layer)
            local r = Before.OnStopBeingBuilt(self, builder, layer)
            local restricted = ScenarioInfo.ReforgedRestricted
            if restricted and self.ReforgedBuiltByUnit and ScenarioInfo.type ~= 'campaign' and not self.Dead
                and not self:BeenDestroyed() and restricted[string.lower(self:GetUnitId() or '')] then
                LOG(string.format("Reforged: army %d finished %s, which may not be built in this game: removed",
                    self:GetArmy(), self:GetUnitId()))
                self:Destroy()
            end
            return r
        end,

        OnFailedToBeBuilt = function(self)
            if self.ReforgedFailedBuild then return end
            self.ReforgedFailedBuild = true
            self:SetCollisionShape('None')
            ForkThread(function()
                WaitTicks(1)
                if not self:BeenDestroyed() then Before.OnFailedToBeBuilt(self) end
            end)
        end,
    }
end
