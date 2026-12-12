-- [fixes] (2026-12-11, builder bugs2, third shift; clean-room sim.md F-sim-548) Reforged games only (a Reforged hook,
-- package "fixes": joined to the end of /lua/defaultunits.lua after the packages before it in name order). It makes
-- new classes on top of what it finds; nothing of the base classes is assigned. The adjacency values stay the balance
-- layer's (reforged-hook/balance/lua/sim/AdjacencyBuffs.lua); only WHEN a giver's bonus applies changes.
--
-- F-sim-548: mass extractors and mass fabricators give their adjacency bonus only while they work. The original gave it
-- when two buildings became neighbours and took it back only when one was gone, so an extractor or a fabricator that
-- was switched off went on cutting its neighbours' costs. Here such a giver keeps a list of its finished neighbours;
-- while its maintenance consumption is on (finished and not switched off) they have its bonus, and the moment it goes
-- off (the production switch, the fabricator's own consumption going off) every neighbour loses it at once, to get it
-- back when the giver is on again. A new neighbour of a giver that is off gets nothing until it is on. Every other
-- building (generators, storages, the rest) gives its bonus as before.
do
    local BuffFixes = import('/lua/sim/Buff.lua')
    local AdjacencyFixes = import('/lua/sim/AdjacencyBuffs.lua')

    local function Working(self)
        return self.MaintenanceConsumption == true and not self.Dead and not self:IsBeingBuilt()
    end

    local function Give(self, other, on)
        local list = AdjacencyFixes[self:GetBlueprint().Adjacency or '']
        if not list or other.Dead or other:BeenDestroyed() then return end
        for _, b in list do
            if on then
                BuffFixes.ApplyBuff(other, b, self)
            elseif BuffFixes.HasBuff(other, b) then
                BuffFixes.RemoveBuff(other, b)
            end
        end
        other:RequestRefreshUI()
    end

    -- the giver's bonus follows its work: applied to every neighbour when it starts, taken back when it stops
    local function Follow(self)
        local on = Working(self)
        if on == (self.ReforgedAdjOn == true) then return end
        self.ReforgedAdjOn = on
        for id, other in self.ReforgedAdjacent or {} do
            if other.Dead or other:BeenDestroyed() then
                self.ReforgedAdjacent[id] = nil
            else
                Give(self, other, on)
            end
        end
        self:RequestRefreshUI()
    end

    local function GiverOnlyWhileWorking(Base)
        return Class(Base) {
            OnAdjacentTo = function(self, adjacentUnit, triggerUnit)
                if self:IsBeingBuilt() or adjacentUnit:IsBeingBuilt() then return end
                self.ReforgedAdjacent = self.ReforgedAdjacent or {}
                self.ReforgedAdjacent[adjacentUnit:GetEntityId()] = adjacentUnit
                if self.ReforgedAdjOn then
                    return Base.OnAdjacentTo(self, adjacentUnit, triggerUnit)
                end
                Follow(self)
            end,

            OnNotAdjacentTo = function(self, adjacentUnit)
                local known = self.ReforgedAdjacent and self.ReforgedAdjacent[adjacentUnit:GetEntityId()]
                if self.ReforgedAdjacent then self.ReforgedAdjacent[adjacentUnit:GetEntityId()] = nil end
                if self.ReforgedAdjOn and known then
                    return Base.OnNotAdjacentTo(self, adjacentUnit)
                end
                -- (off, or never a neighbour it gave to: nothing of its bonus to take back; only the rest of the
                -- original's end)
                self:DestroyAdjacentEffects()
                self:RequestRefreshUI()
                adjacentUnit:RequestRefreshUI()
            end,

            SetMaintenanceConsumptionActive = function(self)
                Base.SetMaintenanceConsumptionActive(self)
                Follow(self)
            end,

            SetMaintenanceConsumptionInactive = function(self)
                Base.SetMaintenanceConsumptionInactive(self)
                Follow(self)
            end,
        }
    end

    MassCollectionUnit = GiverOnlyWhileWorking(MassCollectionUnit)
    MassFabricationUnit = GiverOnlyWhileWorking(MassFabricationUnit)
end
