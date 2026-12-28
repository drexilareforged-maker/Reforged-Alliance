-- [supcom-fork] (2026-12-11, builder fact) Mass fabricators switch themselves on and off to follow their army's energy
-- (the clean-room notes F-sim-328). A Reforged hook (package "economy": joined to the end of /lua/defaultunits.lua only
-- in a Reforged game, after the packages before it in name order). MassFabricationUnit is made anew on top of what it
-- is, so the factions' fabricator classes made from it afterwards have it; nothing of the old class is assigned.
--   * Each army keeps a list of its finished fabricators, split into "on" and "off" (in the order they came in).
--   * Every tick, for each army with one: the stored energy, the stored ratio, and the headroom (the most it can store,
--     at least 100, less the energy it uses this tick).
--       - (ratio < 0.8 and stored < 105000 and stored < 0.8 x headroom) or a negative headroom: the last "on" one
--         is switched off (with a positive headroom, one using more than it in a tick is passed over);
--       - else ratio >= 0.9, or stored > 108000, or (stored >= headroom and the energy trend >= -1): the first "off"
--         one using no more than the headroom in a tick is switched on.
--     At most one switch a tick. Switching is the fabricator's own production pause and unpause (its sounds and its
--     adjacency bonus follow); its production toggle is not touched.
--   * A fabricator the player switches off with its production toggle leaves the list and stays off; switched on
--     again, it comes back to the list as "off", for the rule to switch on when the energy allows.
--   * The 100 floor is the rule's own reckoning only: the army's real storage is what its buildings give.
do
    local FabricatorBeforeEconomy = MassFabricationUnit

    local books = {}          -- army index -> { on = { fabricators }, off = { fabricators } }
    local ticking = false

    local function Live(u) return u and not u.Dead and not u:BeenDestroyed() end

    -- the energy a fabricator uses in a tick while on
    local function Use(u)
        local eco = u:GetBlueprint().Economy or {}
        return (eco.MaintenanceConsumptionPerSecondEnergy or 0) * 0.1
    end

    local function Drop(list, u)
        for i = table.getn(list), 1, -1 do
            if list[i] == u then table.remove(list, i) end
        end
    end

    -- (TODO 113) the player's screen is told which fabricators wait for energy: the unit panel says so
    local function Tell(u, waiting)
        if u.Sync and (u.ReforgedFabTold or false) ~= waiting then
            u.ReforgedFabTold = waiting
            u.Sync.ReforgedFabWaiting = waiting
        end
    end

    local function Unlist(u)
        local book = u.ReforgedFabArmy and books[u.ReforgedFabArmy]
        if book then
            Drop(book.on, u)
            Drop(book.off, u)
        end
        u.ReforgedFabState = nil
        if Live(u) then Tell(u, false) end
    end

    local function Check(army, book)
        for _, list in { book.on, book.off } do
            for i = table.getn(list), 1, -1 do
                local u = list[i]
                if not Live(u) or u:GetArmy() ~= army then table.remove(list, i) end
            end
        end
        if not book.on[1] and not book.off[1] then return end
        local brain = ArmyBrains[army]
        if not brain or brain.SC64Loud then return end -- (the LOUD AI rests its own, by LOUD's rule: ui/data/loud/unithooks.lua)
        local stored = brain:GetEconomyStored('ENERGY')
        local most = math.max(brain:GetArmyStat('Economy_MaxStorage_Energy', 0).Value or 0, 100)
        local ratio = stored / most
        local room = most - brain:GetEconomyUsage('ENERGY')
        if (ratio < 0.8 and stored < 105000 and stored < 0.8 * room) or room < 0 then
            for i = table.getn(book.on), 1, -1 do
                local u = book.on[i]
                if not (room > 0 and Use(u) > room) then
                    table.remove(book.on, i)
                    table.insert(book.off, u)
                    u.ReforgedFabState = 'off'
                    u:OnProductionPaused()
                    Tell(u, true)
                    return
                end
            end
        elseif ratio >= 0.9 or stored > 108000 or (stored >= room and brain:GetEconomyTrend('ENERGY') >= -1) then
            for i, u in book.off do
                if Use(u) <= room then
                    table.remove(book.off, i)
                    table.insert(book.on, u)
                    u.ReforgedFabState = 'on'
                    u:OnProductionUnpaused()
                    Tell(u, false)
                    return
                end
            end
        end
    end

    local function Tick()
        while true do
            WaitTicks(1)
            for army = 1, table.getn(ArmyBrains) do
                local book = books[army]
                if book then
                    local ok, err = pcall(Check, army, book)
                    if not ok then WARN('fabricator switching, army ' .. army .. ': ' .. tostring(err)) end
                end
            end
        end
    end

    local function Book(army)
        local book = books[army]
        if not book then
            book = { on = {}, off = {} }
            books[army] = book
        end
        if not ticking then
            ticking = true
            ForkThread(Tick)
        end
        return book
    end

    MassFabricationUnit = Class(FabricatorBeforeEconomy) {
        OnStopBeingBuilt = function(self, builder, layer)
            FabricatorBeforeEconomy.OnStopBeingBuilt(self, builder, layer)
            if not Live(self) then return end
            Unlist(self)
            local army = self:GetArmy()
            local book = Book(army)
            self.ReforgedFabArmy = army
            if self:GetScriptBit('RULEUTC_ProductionToggle') then return end
            table.insert(book.on, self)
            self.ReforgedFabState = 'on'
        end,

        OnScriptBitSet = function(self, bit)
            if bit == 4 and self.ReforgedFabArmy then Unlist(self) end
            return FabricatorBeforeEconomy.OnScriptBitSet(self, bit)
        end,

        OnScriptBitClear = function(self, bit)
            if bit == 4 and self.ReforgedFabArmy and Live(self) then
                Unlist(self)
                table.insert(Book(self.ReforgedFabArmy).off, self)
                self.ReforgedFabState = 'off'
                Tell(self, true)
                return
            end
            return FabricatorBeforeEconomy.OnScriptBitClear(self, bit)
        end,
    }
end
