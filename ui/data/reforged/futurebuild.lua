-- [rules1] (ours, 2026-12-19; players' report 15.12 no. 8: "if we upgrade the commander to certain tech levels, we can't build
-- the technologies we're improving through SHIFT ... the same in a factory"). Reforged games only.
--
-- What a builder will be able to build once the upgrades in its orders are done, added to what it can build now:
-- a commander with enhancements in its orders that add a build tier (AdvancedEngineering, T3Engineering: the enhancement's
-- BuildableCategoryAdds), as /moho64ui/reforged/enhance.lua lists them (the ones queued from the upgrade tab); a removal
-- queued after one takes its tier out again. (Factories need nothing: the interface already offers the units of the tier a
-- factory with an upgrade order is becoming, measured with the tests of this patch before it. A support commander builds
-- its tier from the start.)
-- The construction panel, the build mode and the hotbuild keys all ask the interface's GetUnitCommandData for the buildable
-- categories, so it is wrapped once (Install): its third answer is widened when every selected unit has such an upgrade
-- coming (the categories the selected units have in common). The orders given then wait in the queue behind the upgrade,
-- which the simulation does not refuse (it asks only when an order is reached, build.cpp), and are carried out when the
-- upgrade is done; an order whose upgrade never came (cancelled) fails there and the queue goes on.

-- (TODO 214) What the army itself may not build stays out: a support factory without its HQ, a unit the lobby restricts.
-- It was offered, and when its order came up the engine cleared the commander's whole queue. The simulation tells the list
-- every second (Sync.ReforgedArmyRestricted: the "factories" package's hook of /lua/simInit.lua).

local function Vanilla()
    return import('/moho64ui/reforged/mode.lua').Vanilla()
end

local function Plain(id)
    return id and id ~= '' and id ~= 'none' and string.lower(id) or nil
end

local function Union(a, b)
    if not a then return b end
    if not b then return a end
    return a + b
end

-- the army's restricted units: their ids as one text, and as a category (nil when none)
local blockedText, blocked = '', nil

-- Sync.ReforgedArmyRestricted: the ids, space between
function Restricted(text)
    if text == blockedText then return end
    blockedText, blocked = text, nil
    for id in string.gfind(text, '%S+') do blocked = Union(blocked, ParseEntityCategory(id)) end
end

-- the categories the commander's queued enhancements add (nil when none)
local function EnhancementExtra(u)
    local bp = u:GetBlueprint()
    if not bp.Enhancements then return nil end
    local queued = import('/moho64ui/reforged/enhance.lua').Queued(u)
    if not queued[1] then return nil end
    local adds = {}
    for _, id in queued do
        local e = bp.Enhancements[id]
        if type(e) == 'table' then
            local base = string.gsub(id, 'Remove$', '')
            if base ~= id then
                adds[base] = nil
            elseif e.BuildableCategoryAdds and e.BuildableCategoryAdds ~= '' then
                adds[id] = e.BuildableCategoryAdds
            end
        end
    end
    local extra = nil
    for _, text in adds do
        extra = Union(extra, ParseEntityCategory(text))
    end
    return extra
end

-- the categories `u` will gain from the upgrades in its orders, or nil
function Extra(u)
    if not u or u:IsDead() then return nil end
    return EnhancementExtra(u)
end

-- `cats` (what the selection can build now) widened by what the selected units will all be able to build
function Widen(cats, selection)
    if Vanilla() or not cats or not selection or not selection[1] then return cats end
    local common = nil
    for _, u in selection do
        local e = Extra(u)
        if not e then return cats end
        common = common and (common * e) or e
    end
    if not common then return cats end
    if blocked then common = common - blocked end
    return cats + common
end

-- (for the tests) the categories as a text: the units of the category that the blueprints have
function UnitIds(cats)
    local ids = EntityCategoryGetUnitList(cats) or {}
    table.sort(ids)
    return table.concat(ids, ' ')
end

local installed = false

-- The interface's GetUnitCommandData, its buildable categories widened. Once.
function Install()
    local Before = rawget(_G, 'GetUnitCommandData')
    if installed or not Before then return end
    installed = true
    _G.GetUnitCommandData = function(selection)
        local orders, toggles, cats = Before(selection)
        if cats and selection and selection[1] and not Vanilla() then
            local ok, wide = pcall(Widen, cats, selection)
            if ok and wide then cats = wide end
        end
        return orders, toggles, cats
    end
end

-- A signature of what the selection will be able to build: the panel is made again when it changes (a queue changed by a
-- click, a stop, a cancel). "" for no widening.
function Signature(selection)
    if Vanilla() or not selection or not selection[1] then return '' end
    local sig = ''
    for _, u in selection do
        if u:IsDead() then return '' end
        if not Extra(u) then return '' end
        sig = sig .. import('/moho64ui/reforged/enhance.lua').QueuedText(u) .. ';'
    end
    return sig .. blockedText   -- (an HQ finished or lost changes the list too)
end
