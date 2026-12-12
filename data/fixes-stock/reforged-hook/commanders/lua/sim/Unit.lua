-- [cmd] Reforged commanders and support commanders at work (ours, 2026-12-11; task Q3-sim area "Commanders", from the
-- plain-words descriptions in the clean-room notes sim.md F-sim-200 to F-sim-203). A Reforged hook (package
-- "commanders") of /lua/sim/Unit.lua, joined to it in a Reforged game only.
--   F-sim-200: a commander (the four COMMAND units) installing an enhancement stands still: it is made immobile when
--     the work begins and mobile again when the work ends or fails (the enhancement order's task holds the unit state
--     'Enhancing' until then).
--   F-sim-201: while a commander builds, the weapons an enhancement switched on (the UEF missile launchers, the Cybran
--     laser and torpedoes, the Aeon Chrono Dampener, the Seraphim missile) are held off; every half second it looks
--     whether it is still building, enhancing, upgrading, repairing or reclaiming, and when none, the ones an
--     enhancement still has on are switched on again. The main gun and the overcharge are left alone.
--   F-sim-202: a commander or support commander that starts building stops its walk (the engine could let it build
--     on the move); a support commander that starts a unit it cannot build itself, not assisting, at 0 % (the engine's
--     broken rebuild), stops, its orders cleared and the unit removed; when either begins an enhancement, the units
--     assisting it take that work's costs and work out their resource use again (they kept the last enhancement's
--     rate).
--   F-sim-203: a commander killed by a unit of another army: the interface is told (Sync.ReforgedCommanderKilled:
--     { time, killer, victim, teamkill }), and the victim's brain keeps the killer's army and the beat
--     (ReforgedKilledBy). A teamkill is an ally's kill not by an explosion (a commander's or a nuclear blast, a death
--     explosion, or a unit already dead).
do
    local Before = Unit

    local UpgradeWeaponLabels = {
        uel0001 = { 'TacMissile', 'TacNukeMissile' },
        url0001 = { 'MLG', 'Torpedo' },
        ual0001 = { 'ChronoDampener' },
        xsl0001 = { 'Missile' },
    }
    local AtWork = { 'Building', 'Enhancing', 'Upgrading', 'Repairing', 'Reclaiming' }
    local Blasts = { Deathnuke = true, Nuke = true, DeathExplosion = true }

    -- What this client's interface may hear of: while the game goes on, a player's interface hears of its own army and
    -- its allies' alone (here: of a kill, the killer's side and the victim's); a watcher, a replay and, once the game
    -- is over, every player hear all. GetFocusArmy is this client's own and no part of the game: the Sync table goes to
    -- this client's interface alone, so every client's simulation stays the same.
    local function SeenHere(army)
        local focus = GetFocusArmy()
        if focus == -1 or SessionIsReplay() or IsGameOver() then return true end
        return army == focus or IsAlly(focus, army)
    end

    local function Commander(u) return EntityCategoryContains(categories.COMMAND, u) end
    local function Support(u) return EntityCategoryContains(categories.SUBCOMMANDER, u) end

    -- { label = on through an enhancement } of a commander, or nil for other units
    local function UpgradeWeapons(self)
        local t = self.ReforgedUpgradeWeapons
        if t == nil then
            t = false
            local list = UpgradeWeaponLabels[string.lower(self:GetBlueprint().BlueprintId or '')]
            if list then
                t = {}
                for _, label in list do t[label] = false end
            end
            self.ReforgedUpgradeWeapons = t
        end
        return t or nil
    end

    local function Working(self)
        for _, s in AtWork do
            if self:IsUnitState(s) then return true end
        end
        return false
    end

    local function HoldThread(self)
        while not self.Dead and Working(self) do
            WaitSeconds(0.5)
        end
        self.ReforgedHoldThread = nil
        if self.Dead then return end
        self.ReforgedWeaponsHeld = nil
        for label, on in UpgradeWeapons(self) or {} do
            if on then Before.SetWeaponEnabledByLabel(self, label, true) end
        end
    end

    local function StandStill(self)
        while not self.Dead and self:IsUnitState('Enhancing') do
            WaitTicks(1)
        end
        self.ReforgedStillThread = nil
        if not self.Dead and self.ReforgedStill then
            self.ReforgedStill = nil
            self:SetImmobile(false)
        end
    end

    Unit = Class(Before) {
        SetWeaponEnabledByLabel = function(self, label, enable)
            local t = UpgradeWeapons(self)
            if t and t[label] ~= nil then
                t[label] = enable and true or false
                if enable and self.ReforgedWeaponsHeld then return end   -- (switched on when the work ends)
            end
            return Before.SetWeaponEnabledByLabel(self, label, enable)
        end,

        OnStartBuild = function(self, unitBeingBuilt, order)
            local commander, support = Commander(self), Support(self)
            if (commander or support) and self:IsMobile() then
                local nav = self:GetNavigator()
                if nav then nav:AbortMove() end
            end
            if support and unitBeingBuilt and not unitBeingBuilt.Dead and not self:GetGuardedUnit()
                and unitBeingBuilt:GetFractionComplete() == 0 and order ~= 'Repair' and order ~= 'Upgrade' then
                local id = unitBeingBuilt:GetBlueprint().BlueprintId
                if id and not self:CanBuild(id) then
                    IssueClearCommands({ self })
                    unitBeingBuilt:Destroy()
                    return
                end
            end
            local result = Before.OnStartBuild(self, unitBeingBuilt, order)
            if commander then
                local t = UpgradeWeapons(self)
                if t then
                    self.ReforgedWeaponsHeld = true
                    for label, on in t do
                        if on then Before.SetWeaponEnabledByLabel(self, label, false) end
                    end
                    if not self.ReforgedHoldThread then self.ReforgedHoldThread = self:ForkThread(HoldThread) end
                end
            end
            return result
        end,

        OnWorkBegin = function(self, work)
            local result = Before.OnWorkBegin(self, work)
            if Commander(self) then
                if not self.ReforgedStill then
                    self.ReforgedStill = true
                    self:SetImmobile(true)
                end
                if not self.ReforgedStillThread then self.ReforgedStillThread = self:ForkThread(StandStill) end
            end
            if Commander(self) or Support(self) then
                for _, g in self:GetGuards() or {} do
                    if not g.Dead and g.UpdateConsumptionValues then
                        -- (an assister at work on this unit takes the new work's costs: it kept the last one's, which
                        --  it took when it began to help)
                        if g.InheritWork and g:GetFocusUnit() == self then g:InheritWork(self) end
                        g:UpdateConsumptionValues()
                    end
                end
            end
            return result
        end,

        OnWorkFail = function(self, work)
            local result = Before.OnWorkFail(self, work)
            if self.ReforgedStill and not self.Dead then
                self.ReforgedStill = nil
                self:SetImmobile(false)
            end
            return result
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            if Commander(self) and not self.ReforgedDeathTold then
                self.ReforgedDeathTold = true
                local victim = self:GetArmy()
                local killer = instigator and instigator.GetArmy and instigator:GetArmy()
                if killer and killer ~= victim then
                    local teamkill = IsAlly(killer, victim) and not Blasts[type or ''] and not instigator.Dead or false
                    if SeenHere(victim) or SeenHere(killer) then
                        Sync.ReforgedCommanderKilled = Sync.ReforgedCommanderKilled or {}
                        table.insert(Sync.ReforgedCommanderKilled, { time = GetGameTimeSeconds(), killer = killer,
                            victim = victim, teamkill = teamkill })
                    end
                    local brain = self:GetAIBrain()
                    if brain then brain.ReforgedKilledBy = { army = killer, tick = GetGameTick() } end
                end
            end
            return Before.OnKilled(self, instigator, type, overkillRatio)
        end,
    }
end
