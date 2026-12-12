-- [supcom-fork] (2026-12-11, builder fact) HQ and support factories: the sim's half (the clean-room notes F-sim-001 to
-- F-sim-006; the blueprints are data/fixes-stock/rules/20-factories.lua's). A Reforged hook (package "factories": the
-- engine joins it to the end of /lua/sim/Unit.lua only in a Reforged game, after the packages "balance" and "core"). Unit
-- becomes a class of its own made from the game's, as the engine's fix files do it, so every unit class made from this
-- module's Unit afterwards has it.
--   * An army may build a support factory of a faction, layer and tech only while it owns a finished HQ of that faction
--     and layer at that tech or higher (the army's build restriction, set again from scratch whenever an HQ of the
--     army is finished, destroyed, given away or a script lifts a restriction). The HQs are counted from the units the
--     army owns at that moment, never kept as a running count.
--   * A support factory builds its tech's mobile units only while the army owns an HQ of its faction and layer at that
--     tech (with an HQ of its faction in another layer: only its tech's engineers). Its own build restriction, set
--     when it is finished and whenever its army's HQs change.
--   * An upgrade into a blueprint with Economy.ReforgedUpgradeDifference costs the difference in mass and energy
--     between it and the upgrading unit (never below 0) at the target's full build time, for the upgrading unit and
--     for those that assist it (GetBuildCosts).
--   * A tech 1 factory upgrading into a support factory upgrades as it does into its HQ (StructureUnit.OnStartBuild
--     knows only General.UpgradesTo).
--   * A factory upgrading into an HQ cannot be given an assist order (its Guard order is taken off until it stops).
--   * A unit already in production when its factory loses the HQ it needs is finished; a queued one is dropped when
--     its turn comes (the engine's factory task, as for any restriction).
do
    local Prefixes = { 'ueb', 'uab', 'urb', 'xsb' }
    local Kinds = {}  -- [blueprint id] = its ReforgedFactory table (kind 'hq' or 'support', faction, layer, tech)
    local HQCat, SupportCat, None, Mobile23, Engineers23, Mobile2, Engineers2
    local Ext = {}    -- [army] = what the game's scripts and the lobby restricted, as the engine holds it
    local RawAdd, RawRemove

    local function Setup()
        if HQCat then return end
        None = categories.ALLUNITS - categories.ALLUNITS
        HQCat, SupportCat = None, None
        for _, fac in Prefixes do
            for tech = 2, 3 do
                for layer = 1, 3 do
                    for _, id in { fac .. '0' .. tech .. '0' .. layer, fac .. '0' .. tech .. '1' .. layer } do
                        local bp = __blueprints[id]
                        local cat = categories[id]
                        if bp and bp.ReforgedFactory and cat then
                            Kinds[id] = bp.ReforgedFactory
                            if bp.ReforgedFactory.kind == 'hq' then HQCat = HQCat + cat else SupportCat = SupportCat + cat end
                        end
                    end
                end
            end
        end
        Mobile23 = categories.MOBILE * (categories.TECH2 + categories.TECH3)
        Engineers23 = Mobile23 * categories.CONSTRUCTION
        Mobile2 = categories.MOBILE * categories.TECH2
        Engineers2 = Mobile2 * categories.CONSTRUCTION
    end

    local function Alive(u)
        return u and not u.Dead and not u:BeenDestroyed()
    end

    -- The army's finished HQs: have['UEFLAND'] = the highest tech of a UEF land HQ, have['UEF'] = of any UEF HQ.
    -- `except` (a unit going) is left out; `plus` (a unit just finished) is counted.
    local function HQs(army, except, plus)
        local have = {}
        local function Note(u)
            local k = Kinds[u:GetUnitId()]
            if not k or k.kind ~= 'hq' then return end
            local key = k.faction .. k.layer
            if (have[key] or 0) < k.tech then have[key] = k.tech end
            if (have[k.faction] or 0) < k.tech then have[k.faction] = k.tech end
        end
        local brain = ArmyBrains[army]
        for _, u in (brain and brain:GetListOfUnits(HQCat, false)) or {} do
            if u ~= except and Alive(u) and u:GetFractionComplete() >= 1 then Note(u) end
        end
        if plus and plus ~= except and Alive(plus) then Note(plus) end
        return have
    end

    -- A support factory's own restriction (F-sim-002).
    local function ApplyUnit(u, have)
        local k = Kinds[u:GetUnitId()]
        if not k or k.kind ~= 'support' or not Alive(u) then return end
        local same, any = have[k.faction .. k.layer] or 0, have[k.faction] or 0
        local allowed = None
        if same >= 3 then allowed = Mobile23 elseif any >= 3 then allowed = Engineers23 end
        if same >= 2 then allowed = allowed + Mobile2 elseif any >= 2 then allowed = allowed + Engineers2 end
        u:RemoveBuildRestriction(Mobile23)
        u:AddBuildRestriction(Mobile23 - allowed)
    end

    -- The army's restriction on support factories, set from scratch, then every support factory of the army's.
    local function Reapply(army, except, plus)
        Setup()
        if not RawAdd or not ArmyBrains[army] then return end
        local have = HQs(army, except, plus)
        local blocked = None
        for id, k in Kinds do
            if k.kind == 'support' and (have[k.faction .. k.layer] or 0) < k.tech then blocked = blocked + categories[id] end
        end
        RawRemove(army, SupportCat)
        RawAdd(army, blocked)
        if Ext[army] then RawAdd(army, Ext[army] * SupportCat) end
        for _, u in ArmyBrains[army]:GetListOfUnits(SupportCat, false) or {} do
            if u ~= except then ApplyUnit(u, have) end
        end
    end

    local function ArmyIndex(army)
        if type(army) == 'number' then return army end
        for index, name in ListArmies() do
            if name == army then return index end
        end
        return nil
    end

    -- (simInit.lua's hook, as the session begins: before the lobby's and the map's restrictions) The game's
    -- AddBuildRestriction and RemoveBuildRestriction kept track of, so that what they restrict stays restricted
    -- and a lifted restriction never lifts the HQ rule (it is set again at once).
    function ReforgedFactoriesInstall()
        if RawAdd then return end
        Setup()
        RawAdd, RawRemove = AddBuildRestriction, RemoveBuildRestriction
        rawset(_G, 'AddBuildRestriction', function(army, cat)
            RawAdd(army, cat)
            local index = ArmyIndex(army)
            if index and cat then Ext[index] = (Ext[index] or None) + cat end
        end)
        rawset(_G, 'RemoveBuildRestriction', function(army, cat)
            RawRemove(army, cat)
            local index = ArmyIndex(army)
            if index and cat then
                Ext[index] = (Ext[index] or None) - cat
                Reapply(index)
            end
        end)
    end

    -- (simInit.lua's hook, once the session has begun) every army's restriction.
    function ReforgedFactoriesBegin()
        for index, _ in ListArmies() do Reapply(index) end
    end

    -- (for the tests) the army's finished HQs as HQs() counts them
    function ReforgedFactoriesHQs(army)
        Setup()
        return HQs(army)
    end

    local UnitBeforeFactories = Unit
    Unit = Class(UnitBeforeFactories) {
        OnStopBeingBuilt = function(self, builder, layer)
            local result = UnitBeforeFactories.OnStopBeingBuilt(self, builder, layer)
            self.ReforgedUpgradeBase = nil
            Setup()
            local k = Kinds[self:GetUnitId()]
            if k and Alive(self) then
                if k.kind == 'hq' then Reapply(self:GetArmy(), nil, self) else ApplyUnit(self, HQs(self:GetArmy())) end
            end
            return result
        end,

        OnKilled = function(self, instigator, type, overkillRatio)
            Setup()
            local k = Kinds[self:GetUnitId()]
            if k and k.kind == 'hq' then Reapply(self:GetArmy(), self) end
            return UnitBeforeFactories.OnKilled(self, instigator, type, overkillRatio)
        end,

        OnDestroy = function(self)
            Setup()
            local k = Kinds[self:GetUnitId()]
            local result = UnitBeforeFactories.OnDestroy(self)
            if k and k.kind == 'hq' then Reapply(self:GetArmy(), self) end
            return result
        end,

        OnStartBuild = function(self, unitBeingBuilt, order)
            Setup()
            local target = order == 'Upgrade' and unitBeingBuilt and not unitBeingBuilt:BeenDestroyed() and unitBeingBuilt
            local k = target and Kinds[target:GetUnitId()]
            local toSupport = false
            if target then
                local tbp, bp = target:GetBlueprint(), self:GetBlueprint()
                if tbp.Economy and tbp.Economy.ReforgedUpgradeDifference then target.ReforgedUpgradeBase = bp.Economy or {} end
                if k and k.kind == 'hq' and self:TestCommandCaps('RULEUCC_Guard') then
                    self:RemoveCommandCap('RULEUCC_Guard')
                    self.ReforgedGuardTaken = true
                end
                toSupport = k and k.kind == 'support' and bp.General.UpgradesTo ~= target:GetUnitId()
                    and tbp.General.UpgradesFrom == self:GetUnitId() and self.UpgradingState ~= nil
                if toSupport then target.DisallowCollisions = true end
            end
            local result = UnitBeforeFactories.OnStartBuild(self, unitBeingBuilt, order)
            if toSupport then
                self.UnitBeingBuilt = target
                ChangeState(self, self.UpgradingState)
            end
            return result
        end,

        OnStopBuild = function(self, unitBeingBuilt)
            if self.ReforgedGuardTaken then
                self.ReforgedGuardTaken = nil
                self:AddCommandCap('RULEUCC_Guard')
            end
            return UnitBeforeFactories.OnStopBuild(self, unitBeingBuilt)
        end,

        OnFailedToBuild = function(self)
            if self.ReforgedGuardTaken then
                self.ReforgedGuardTaken = nil
                self:AddCommandCap('RULEUCC_Guard')
            end
            return UnitBeforeFactories.OnFailedToBuild(self)
        end,

        GetBuildCosts = function(self, target_bp)
            local econ = target_bp and target_bp.Economy
            if econ and econ.ReforgedUpgradeDifference then
                local focus = self:GetFocusUnit()
                local base = focus and not focus:BeenDestroyed() and focus.ReforgedUpgradeBase
                if base and focus:GetUnitId() == target_bp.BlueprintId then
                    return Game.GetConstructEconomyModel(self, {
                        BuildTime = econ.BuildTime,
                        BuildCostMass = math.max(0, (econ.BuildCostMass or 0) - (base.BuildCostMass or 0)),
                        BuildCostEnergy = math.max(0, (econ.BuildCostEnergy or 0) - (base.BuildCostEnergy or 0)),
                    })
                end
            end
            return UnitBeforeFactories.GetBuildCosts(self, target_bp)
        end,
    }
end
