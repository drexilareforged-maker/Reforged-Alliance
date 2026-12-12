-- [supcom-fork] (2026-12-11, builder fact) Repair: its cost, and rebuilding what was being repaired (the clean-room
-- notes F-sim-302, 306). A Reforged hook (package "repair": joined to the end of /lua/sim/Unit.lua only in a Reforged
-- game, after the packages before it in name order). Unit becomes a class of its own made from the one it finds.
--   * F-sim-302: a unit repairing a finished unit (its focus fully built, no work item of its own, not a silo's
--     missile, not capturing, reclaiming or upgrading) spends 0.75 of the build cost rate the game's scripts set
--     (the focus's mass and energy over its build time at the repairer's rate, after the repairer's build bonuses),
--     without the floor of 1 the scripts put under each cost; an engineer assisting the repair is the same. The
--     health restored each second is the engine's, unchanged. Building an unfinished unit costs the whole rate.
--   * F-sim-306: when a finished structure dies, the units repairing it that do not guard it, and every support
--     commander focused on it or guarding it, are noted (own and allied units within 60). When its wreck is made, each
--     that can build its blueprint gets an order to build it again at its place (after the orders it already has);
--     the others are sent to guard that place (a move there if the engine refuses a guard order on a place). No
--     wreck, no order. Plain guards are left alone.
--   * Not done: 302's recount of the repairers within 50 when the repaired unit's own work changes.
do
    local Before = Unit

    local function Gone(u) return not u or u.Dead or u:BeenDestroyed() end

    -- whether `self` now repairs a finished unit (its focus)
    local function RepairFocus(self)
        if not self.ActiveConsumption or self.WorkItem or Gone(self) then return nil end
        local focus = self:GetFocusUnit()
        if Gone(focus) or focus == self or focus:GetFractionComplete() < 1 or focus:IsUnitState('SiloBuildingAmmo') then
            return nil
        end
        if self:IsUnitState('Capturing') or self:IsUnitState('Reclaiming') or self:IsUnitState('Upgrading') then
            return nil
        end
        return focus
    end

    Unit = Class(Before) {
        UpdateConsumptionValues = function(self)
            local r = Before.UpdateConsumptionValues(self)
            local focus = RepairFocus(self)
            if focus then
                local time, energy, mass = self:GetBuildCosts(focus:GetBlueprint())
                if time and time > 0 then
                    energy = (energy or 0) * (self.EnergyBuildAdjMod or 1)
                    mass = (mass or 0) * (self.MassBuildAdjMod or 1)
                    local e = self:GetConsumptionPerSecondEnergy() - math.max(energy, 1) / time + 0.75 * energy / time
                    local m = self:GetConsumptionPerSecondMass() - math.max(mass, 1) / time + 0.75 * mass / time
                    if e < 0 then e = 0 end
                    if m < 0 then m = 0 end
                    self:SetConsumptionPerSecondEnergy(e)
                    self:SetConsumptionPerSecondMass(m)
                    self:SetConsumptionActive(e > 0 or m > 0)
                end
            end
            return r
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            if EntityCategoryContains(categories.STRUCTURE, self) and not self.ReforgedRebuilders
                and self:GetFractionComplete() >= 1 then
                local pos = self:GetPosition()
                local list = {}
                local units = self:GetAIBrain():GetUnitsAroundPoint(categories.MOBILE, pos, 60, 'Ally') or {}
                for _, u in units do
                    if not Gone(u) and u ~= self then
                        local sacu = EntityCategoryContains(categories.SUBCOMMANDER, u)
                        local focused = u:GetFocusUnit() == self
                        local guarding = u:GetGuardedUnit() == self
                        if (focused and u:IsUnitState('Repairing') and not guarding) or (sacu and (focused or guarding)) then
                            table.insert(list, u)
                        end
                    end
                end
                if table.getn(list) > 0 then
                    self.ReforgedRebuilders = list
                    self.ReforgedRebuildAt = { pos[1], pos[2], pos[3] }
                end
            end
            return Before.OnKilled(self, instigator, type, overkillRatio)
        end,

        CreateWreckageProp = function(self, overkillRatio)
            local prop = Before.CreateWreckageProp(self, overkillRatio)
            local list, at = self.ReforgedRebuilders, self.ReforgedRebuildAt
            if prop and list and at then
                self.ReforgedRebuilders = nil
                local id = self:GetUnitId()
                for _, u in list do
                    if not Gone(u) then
                        if u:CanBuild(id) then
                            IssueBuildMobile({ u }, at, id, {})
                        elseif not pcall(IssueGuard, { u }, at) then
                            IssueMove({ u }, at)
                        end
                    end
                end
            end
            return prop
        end,
    }
end
