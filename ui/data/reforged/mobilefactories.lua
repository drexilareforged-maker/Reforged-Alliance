-- [supcom-fork] (2026-12-11, builder fact) Mobile factories, the interface's half (clean-room sim.md group D: F-sim-374
-- and 377; ui.md: a mobile factory's build menu, queue and repeat go to its attached factory). In a Reforged game the
-- Fatboy, the Atlantis, the Tempest, the CZAR and the three carriers build through a hidden factory of their own
-- (data/fixes-stock/rules/53-mobile-factories.lua and the hook package "mobile-factories"); the unit and its factory
-- are each other's creator, so the interface finds the factory of a selected unit by GetCreator. In a Vanilla game no
-- unit has one, and nothing here changes what the game's own interface does.
--   * Build orders (the build menu, build mode, hotbuild: the game's IssueBlueprintCommand) given to a selection
--     holding mobile factories go to their factories (each unit of the selection its own order, each factory once).
--   * The construction panel's queue of a mobile factory is its factory's: shown, and the clicks on it.
--   * Repeat build on a mobile factory sets its factory's too (pause the simulation keeps the same on both).
--   * The order panel's button (our hook of orders.lua) selects the factories of a selection of mobile factories, or
--     the units of a selection of factories (Others): the factory's own queue, rally point and orders.
--   * A right click on a carrier's deploy button turns its auto-deploy on or off (ReforgedAutoDeploy, the
--     simulation's callback): with it on, new aircraft fly to the rally point instead of docking. Its state comes in
--     Sync.ReforgedAutoDeploy (the simulation tells it to the owner and allies alone while the game goes on).
-- Started once, at the game's start (our hook of gamemain.lua): Start().

local function Vanilla()
    return import('/moho64ui/reforged/mode.lua').Vanilla()
end

local function Cat(name)
    return rawget(categories, name)
end

-- The factory of a mobile factory (the user unit), while both live; nil for any other unit.
function FactoryOf(unit)
    local mark, fac = Cat('EXTERNALFACTORY'), Cat('EXTERNALFACTORYUNIT')
    if not mark or not fac or not unit or unit:IsDead() or not EntityCategoryContains(mark, unit) then return nil end
    local f = unit:GetCreator()
    if f and not f:IsDead() and EntityCategoryContains(fac, f) then return f end
    return nil
end

-- The mobile factory a factory module belongs to, else nil.
function ParentOf(factory)
    local fac = Cat('EXTERNALFACTORYUNIT')
    if not fac or not factory or factory:IsDead() or not EntityCategoryContains(fac, factory) then return nil end
    local p = factory:GetCreator()
    if p and not p:IsDead() then return p end
    return nil
end

-- What the order panel's button selects for a selection: the factories when every unit is a mobile factory with
-- one, the units when every unit is a factory module; with the kind ('factory' or 'unit'). Else nil.
function Others(units)
    if Vanilla() or not units or not units[1] then return nil end
    local out, kind = {}, nil
    for _, u in units do
        local f, p = FactoryOf(u), ParentOf(u)
        local k = (f and 'factory') or (p and 'unit') or nil
        if not k or (kind and k ~= kind) then return nil end
        kind = k
        table.insert(out, f or p)
    end
    return out, kind
end

-- The carriers' auto-deploy as the simulation told it: { [entity id] = true | false }
local autoDeploy = {}

-- Whether the auto-deploy of a carrier is on, as told (false when not told).
function AutoDeploy(unit)
    if not unit or unit:IsDead() then return false end
    return autoDeploy[unit:GetEntityId()] == true
end

-- (for the tests) what this interface was told of a unit's auto-deploy: true, false or nil (never told)
function AutoDeployTold(id)
    return autoDeploy[tostring(id)]
end

-- The carriers of a selection whose auto-deploy a right click turns: mobile factories with the CARRIER category.
local function Carriers(units)
    local mark, carrier = Cat('EXTERNALFACTORY'), Cat('CARRIER')
    if not mark or not carrier then return {} end
    return EntityCategoryFilterDown(mark * carrier, units or {}) or {}
end

-- Turns the selection's carriers' auto-deploy on (when any is off) or off (when all are on). True when the
-- selection had a carrier (the click was ours).
function ToggleAutoDeploy(units)
    if Vanilla() then return false end
    local list = Carriers(units)
    if not list[1] then return false end
    local allOn = true
    for _, u in list do
        if not AutoDeploy(u) then allOn = false end
    end
    local ids = {}
    for _, u in list do table.insert(ids, u:GetEntityId()) end
    SimCallback({ Func = 'ReforgedAutoDeploy', Args = { ids = ids, on = not allOn } })
    return true
end

local started = false
function Start()
    if started or Vanilla() then return end
    started = true

    -- the order panel's button's help
    local tips = import('/lua/ui/help/tooltips.lua').Tooltips
    tips['reforged_select_factory'] = {
        title = 'Factory Module',
        description = "Select the factory module of the selected units: its build queue, rally point and orders.",
    }
    tips['reforged_select_unit'] = {
        title = 'Select Unit',
        description = "Select the units these factory modules belong to.",
    }

    -- the carriers' auto-deploy as the simulation tells it
    local OnSyncBefore = rawget(_G, 'OnSync')
    if OnSyncBefore then
        _G.OnSync = function()
            OnSyncBefore()
            local told = Sync.ReforgedAutoDeploy
            if type(told) == 'table' then
                for id, on in told do autoDeploy[tostring(id)] = on == true end
            end
        end
    end

    -- build orders to the factories (each factory once, when the selection holds a factory and its unit both)
    local IssueBlueprintCommandBefore = IssueBlueprintCommand
    _G.IssueBlueprintCommand = function(command, id, count, clear, moved)
        if command == 'UNITCOMMAND_BuildFactory' then
            local sel = GetSelectedUnits() or {}
            local any = false
            for _, u in sel do
                if FactoryOf(u) then
                    any = true
                    break
                end
            end
            if any then
                local given = {}
                for _, u in sel do
                    local to = FactoryOf(u) or u
                    local key = to:GetEntityId()
                    if not given[key] then
                        given[key] = true
                        IssueBlueprintCommandToUnit(to, command, id, count or 1, clear)
                    end
                end
                return
            end
        end
        return IssueBlueprintCommandBefore(command, id, count, clear, moved)
    end

    -- the queue shown and changed
    local SetCurrentFactoryBefore = SetCurrentFactoryForQueueDisplay
    _G.SetCurrentFactoryForQueueDisplay = function(unit, a, b)
        return SetCurrentFactoryBefore(FactoryOf(unit) or unit, a, b)
    end

    -- repeat build
    local methods = rawget(moho, 'UserUnit')
    local ProcessInfoBefore = methods and methods.ProcessInfo
    if ProcessInfoBefore then
        methods.ProcessInfo = function(self, key, value)
            local r = ProcessInfoBefore(self, key, value)
            if key == 'SetRepeatQueue' then
                local f = FactoryOf(self)
                if f then ProcessInfoBefore(f, key, value) end
            end
            return r
        end
    end
end
