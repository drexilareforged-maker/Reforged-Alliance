-- [reforged-rules] (2026-12-11, builder fact) Intel switched off for reasons, with a recharge (clean-room sim.md group D:
-- F-sim-331, and the intel half of F-sim-332), package "intel": joined to the end of /lua/sim/Unit.lua in a Reforged
-- game only.
--   * Each intel type of a unit has named reasons that switch it off: the player's toggle (one reason per toggle bit:
--     jamming 2, all intel 3, stealth 5, cloak 8), the army's energy stall ('energy'), and the scripts' own calls
--     ('script', counted, as the original counted every call). The intel works only when no reason is set.
--   * When its last reason clears it recharges for Intel.ReactivateTime seconds (1 when the blueprint has none)
--     before it works; the recharge shows as work progress unless the unit is busy with other work, and a new reason
--     during it cancels it. At completion all intel starts at once.
--   * Energy: no unit is polled any more (the original took all intel of a unit whose upkeep was not met, for 10 s,
--     also while its upkeep was off). Each army is watched every 5 ticks instead: when its energy storage is empty,
--     every unit of it whose intel needs energy gets the energy reason; it clears at 10 % storage, or at 10000
--     stored energy when the storage holds 100000 or more. A unit's intel needs energy unless its blueprint has
--     FreeIntel, or it has no enhancements and no energy upkeep. Intel the blueprint lists as always on
--     (bp.Reforged.IntelAlwaysOn, rules/52-intel.lua) is never switched off by energy or a toggle.
--   * Not built: the jammer station's intel during an upgrade (no jammer or stealth field station upgrades in our
--     blueprints), and the shields' half of the energy stall (F-sim-332, P3).
do
    local UnitBeforeIntel = Unit
    local Kinds = { 'Radar', 'Sonar', 'Omni', 'RadarStealth', 'SonarStealth', 'RadarStealthField',
        'SonarStealthField', 'Cloak', 'CloakField', 'Spoof', 'Jammer' }
    local BitReason = { [2] = 'toggle-jamming', [3] = 'toggle-intel', [5] = 'toggle-stealth', [8] = 'toggle-cloak' }
    local Busy = { 'Building', 'Upgrading', 'Enhancing', 'Repairing', 'Reclaiming', 'Capturing', 'SiloBuildingAmmo' }

    local function Clear(r)
        for _, n in r do
            if n > 0 then return false end
        end
        return true
    end

    -- the army's energy watch (F-sim-332, intel half)
    local NeedEnergy = {}   -- [army] = { [entity id] = unit }
    local Stalled = {}      -- [army] = true while stalled
    local Watching = {}

    local function EachNeeding(army, f)
        local list, ids = NeedEnergy[army] or {}, {}
        for id, u in list do
            if u:BeenDestroyed() or u:IsDead() then list[id] = nil else table.insert(ids, id) end
        end
        table.sort(ids)
        for _, id in ids do f(list[id]) end
    end

    local function Watch(army)
        local brain = ArmyBrains[army]
        while brain do
            WaitTicks(5)
            local stored = brain:GetEconomyStored('ENERGY') or 0
            local ratio = brain:GetEconomyStoredRatio('ENERGY') or 0
            if not Stalled[army] then
                if stored <= 0 and next(NeedEnergy[army] or {}) then
                    Stalled[army] = true
                    EachNeeding(army, function(u) u:DisableUnitIntel(nil, 'energy') end)
                end
            else
                local max = ratio > 0 and stored / ratio or 0
                local back = (max >= 100000) and (stored >= 10000) or (max < 100000 and ratio >= 0.1)
                if back then
                    Stalled[army] = nil
                    EachNeeding(army, function(u) u:EnableUnitIntel(nil, 'energy') end)
                end
            end
        end
    end

    -- (F-sim-331: FreeIntel, or no enhancements and no energy upkeep, needs none)
    function ReforgedIntelUsesEnergy(bp)
        if not bp.Intel or bp.Intel.FreeIntel then return false end
        return bp.Enhancements ~= nil or ((bp.Economy and bp.Economy.MaintenanceConsumptionPerSecondEnergy) or 0) > 0
    end

    function ReforgedIntelNeedsEnergy(unit)
        local army = unit:GetArmy()
        NeedEnergy[army] = NeedEnergy[army] or {}
        NeedEnergy[army][unit:GetEntityId()] = unit
        if not Watching[army] then
            Watching[army] = true
            ForkThread(Watch, army)
        end
        if Stalled[army] then unit:DisableUnitIntel(nil, 'energy') end
    end

    -- (2026-12-29, TODO 127's rest) the player's screen is told which units' intel is dark for want of energy, until it works
    -- again (its recharge after the shortage counts too): the unit panel says "Low power" (our hook of unitview.lua), as for
    -- mass fabricators. Only told: nothing reads it back here. Not for what the player switched off.
    -- (ReforgedIntelHas: the types the unit has been seen to have; ReforgedIntelBack: those that recharge after a shortage)
    local function TellPower(self)
        if not self.Sync or not self.ReforgedIntelHas then return end
        local waiting = false
        for k, _ in self.ReforgedIntelHas do
            local short, other = false, false
            for reason, n in self.ReforgedIntelOff[k] do
                if n > 0 then
                    if reason == 'energy' then short = true else other = true end
                end
            end
            if self.ReforgedIntelPending[k] and self.ReforgedIntelBack and self.ReforgedIntelBack[k] then short = true end
            if short and not other then
                waiting = true
                break
            end
        end
        if waiting ~= (self.ReforgedIntelTold or false) then
            self.ReforgedIntelTold = waiting
            self.Sync.ReforgedIntelWaiting = waiting
        end
    end

    Unit = Class(UnitBeforeIntel) {
        SetupIntel = function(self)
            local bp = self:GetBlueprint()
            self:EnableIntel('Vision')
            if not bp.Intel then return false end
            self.ReforgedIntelOff = {}
            self.ReforgedIntelPending = {}
            self.ReforgedIntelAlways = bp.Reforged and bp.Reforged.IntelAlwaysOn or {}
            for _, k in Kinds do self.ReforgedIntelOff[k] = {} end
            local layer = self:GetCurrentLayer()
            if layer == 'Seabed' or layer == 'Sub' or layer == 'Water' then self:EnableIntel('WaterVision') end
            local any = false
            for _, k in Kinds do
                self:EnableIntel(k)
                if self:IsIntelEnabled(k) then any = true end
            end
            if any then self:OnIntelEnabled() end
            -- (TODO 243: not within the unit's own OnStopBeingBuilt. In a shortage the intel would go off at once, before the
            -- unit's script, a mod's too, has made what its OnIntelDisabled uses: the Cybran radars' dishes are made by threads
            -- that OnIntelEnabled starts, and those have not run yet. Five ticks later they have: the shortest time the original
            -- waits before it takes intel away, IntelWatchThread.)
            if ReforgedIntelUsesEnergy(bp) then
                self:ForkThread(function(self)
                    WaitTicks(5)
                    ReforgedIntelNeedsEnergy(self)
                end)
            end
            return true
        end,

        DisableUnitIntel = function(self, intel, reason)
            local off = self.ReforgedIntelOff
            if not off then return end
            reason = reason or self.ReforgedIntelReason or 'script'
            -- (a toggle or the energy stall is set or not; the scripts' own reasons count their calls)
            local kept = reason == 'energy' or string.sub(reason, 1, 7) == 'toggle-'
            local changed = false
            for _, k in (intel and { intel } or Kinds) do
                local r = off[k]
                if r and not (kept and self.ReforgedIntelAlways[k]) then
                    r[reason] = kept and 1 or (r[reason] or 0) + 1
                    self.ReforgedIntelPending[k] = nil
                    if self.ReforgedIntelBack then self.ReforgedIntelBack[k] = nil end
                    if self:IsIntelEnabled(k) then
                        self:DisableIntel(k)
                        changed = true
                        self.ReforgedIntelHas = self.ReforgedIntelHas or {}
                        self.ReforgedIntelHas[k] = true
                    end
                end
            end
            if changed then self:OnIntelDisabled() end
            TellPower(self)
        end,

        EnableUnitIntel = function(self, intel, reason)
            local layer = self:GetCurrentLayer()
            if layer == 'Seabed' or layer == 'Sub' or layer == 'Water' then self:EnableIntel('WaterVision') end
            local off = self.ReforgedIntelOff
            if not off then return end
            reason = reason or self.ReforgedIntelReason or 'script'
            local start = false
            for _, k in (intel and { intel } or Kinds) do
                local r = off[k]
                if r and (r[reason] or 0) > 0 then
                    r[reason] = r[reason] - 1
                    if r[reason] == 0 then r[reason] = nil end
                    if Clear(r) then
                        self.ReforgedIntelPending[k] = true
                        start = true
                        if reason == 'energy' then
                            self.ReforgedIntelBack = self.ReforgedIntelBack or {}
                            self.ReforgedIntelBack[k] = true
                        end
                    end
                end
            end
            if start then self:ReforgedIntelRecharge() end
            TellPower(self)
        end,

        -- the recharge of the types whose last reason cleared (one timer for all of them, started afresh)
        ReforgedIntelRecharge = function(self)
            if self.ReforgedIntelRechargeThread then KillThread(self.ReforgedIntelRechargeThread) end
            self.ReforgedIntelRechargeThread = self:ForkThread(function(self)
                local ticks = math.floor((self:GetBlueprint().Intel.ReactivateTime or 1) * 10 + 0.5)
                local shown = false
                for t = 1, ticks do
                    if not next(self.ReforgedIntelPending) then break end
                    local busy = false
                    for _, s in Busy do
                        if self:IsUnitState(s) then
                            busy = true
                            break
                        end
                    end
                    if not busy then
                        self:SetWorkProgress(t / ticks)
                        shown = true
                    end
                    WaitTicks(1)
                end
                if shown then self:SetWorkProgress(0) end
                local any = false
                for _, k in Kinds do
                    if self.ReforgedIntelPending[k] and Clear(self.ReforgedIntelOff[k]) then
                        self:EnableIntel(k)
                        if self:IsIntelEnabled(k) then any = true end
                    end
                end
                self.ReforgedIntelPending = {}
                self.ReforgedIntelRechargeThread = nil
                self.ReforgedIntelBack = nil
                TellPower(self)
                if any then self:OnIntelEnabled() end
            end)
        end,

        -- (the original's poll of this unit's upkeep; the army's watch above does it)
        IntelWatchThread = function(self) end,

        -- the toggle bits' reasons for the intel calls the toggle code makes
        OnScriptBitSet = function(self, bit)
            local before = self.ReforgedIntelReason
            self.ReforgedIntelReason = BitReason[bit] or before
            UnitBeforeIntel.OnScriptBitSet(self, bit)
            self.ReforgedIntelReason = before
        end,

        OnScriptBitClear = function(self, bit)
            local before = self.ReforgedIntelReason
            self.ReforgedIntelReason = BitReason[bit] or before
            UnitBeforeIntel.OnScriptBitClear(self, bit)
            self.ReforgedIntelReason = before
        end,
    }
end
