-- [cmd] Reforged Quantum Optics Facility (ours, 2026-12-11; task Q3-sim leftovers, from the plain-words descriptions
-- in the clean-room notes sim.md F-sim-133 and F-sim-577). A Reforged hook (package "units"), joined to the end of the
-- game's own /units/XAB3301/XAB3301_script.lua in a Reforged game only. The game's own remote viewing (the area of
-- Intel.RemoteViewingRadius at the place ordered, its upkeep while it is on, its stall and ReactivateTime) stays; here:
--   - paying for a new place: the game took Economy.InitialRemoteViewingEnergyDrain at once, or ignored the order
--     when the storage held less. Now it is drawn over 1 s as an economy event (times the facility's energy upkeep
--     modifier from adjacency), shown as the facility's work progress; short of energy the charge takes longer. While
--     a charge is under way a new place only takes the waiting one's (no second charge). Once paid, the area goes to
--     the place (it is made, or the one there is moved);
--   - the area sees under water too, and its underwater sight goes off and on with the rest (the game's left it on);
--   - the intel switch: off, the area and its upkeep stop; on, the area comes back at the last place, no new charge,
--     when the facility's own intel is on again. The upkeep runs only while the area is on.
-- Not here: the facility's look (animation, spinning, glow).
do
    local Before = XAB3301

    local function Gone(self) return self.Dead or self:BeenDestroyed() end

    local function ChargeThread(self)
        local bp = self:GetBlueprint()
        local cost = ((bp.Economy or {}).InitialRemoteViewingEnergyDrain or 0) * (self.EnergyMaintAdjMod or 1)
        self.ReforgedOpticsCharges = (self.ReforgedOpticsCharges or 0) + 1
        if cost > 0 then
            self.ReforgedOpticsEvent = CreateEconomyEvent(self, cost, 0, 1,
                function(unit, progress) unit:SetWorkProgress(progress) end)
            WaitFor(self.ReforgedOpticsEvent)
            RemoveEconomyEvent(self, self.ReforgedOpticsEvent)
            self.ReforgedOpticsEvent = nil
            self:SetWorkProgress(0)
        end
        self.ReforgedOpticsCharge = nil
        if Gone(self) then return end
        local location = self.ReforgedOpticsPending
        self.ReforgedOpticsPending = nil
        if location and self.RemoteViewingData then
            self.RemoteViewingData.VisibleLocation = location
            self:CreateVisibleEntity()
        end
    end

    -- the area is on: a place, and nothing holds it off
    local function AreaOn(self)
        local data = self.RemoteViewingData
        return data and data.VisibleLocation and data.DisableCounter == 0 and data.IntelButton and true or false
    end

    XAB3301 = Class(Before) {
        OnTargetLocation = function(self, location)
            if not location or not self.RemoteViewingData or Gone(self) then return end
            self.ReforgedOpticsPending = { location[1], location[2], location[3] }
            if not self.ReforgedOpticsCharge then
                self.ReforgedOpticsCharge = self:ForkThread(ChargeThread)
            end
        end,

        CreateVisibleEntity = function(self)
            Before.CreateVisibleEntity(self)
            local sat = self.RemoteViewingData and self.RemoteViewingData.Satellite
            if sat and not sat:BeenDestroyed() and AreaOn(self) then
                sat:EnableIntel('Vision')
                sat:EnableIntel('WaterVision')
            end
        end,

        DisableVisibleEntity = function(self)
            local data = self.RemoteViewingData
            -- (already off: as the game's own)
            if not data or data.DisableCounter > 1 then return end
            local sat = data.Satellite
            if not Gone(self) and sat and not sat:BeenDestroyed() then
                sat:DisableIntel('Vision')
                sat:DisableIntel('WaterVision')
            end
        end,

        OnScriptBitSet = function(self, bit)
            Before.OnScriptBitSet(self, bit)
            if bit == 3 and not Gone(self) then
                -- (the switch reaches the area through the facility's own intel; if that was off already, the area
                --  goes off here all the same)
                if self.RemoteViewingData and self.RemoteViewingData.IntelButton then self:OnIntelDisabled() end
                self:SetMaintenanceConsumptionInactive()
            end
        end,

        OnScriptBitClear = function(self, bit)
            Before.OnScriptBitClear(self, bit)
            -- (the upkeep comes back with the area, when the facility's intel is on again)
            if bit == 3 and not Gone(self) and not AreaOn(self) then self:SetMaintenanceConsumptionInactive() end
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            if self.ReforgedOpticsCharge then
                KillThread(self.ReforgedOpticsCharge)
                self.ReforgedOpticsCharge = nil
            end
            if self.ReforgedOpticsEvent then
                RemoveEconomyEvent(self, self.ReforgedOpticsEvent)
                self.ReforgedOpticsEvent = nil
            end
            self.ReforgedOpticsPending = nil
            return Before.OnKilled(self, instigator, type, overkillRatio)
        end,
    }
    TypeClass = XAB3301
end
