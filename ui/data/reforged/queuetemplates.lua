-- [Q3-ui2] (2026-12-11) Reforged's factory queue templates (ui.md F-ui-077). Our own, from the clean-room notes and the
-- original game's scripts only. A template is a factory's build queue kept in the player's profile: a list of
-- { unit id, count } in the order of the queue (an upgrade of the factory is an entry too, count 1), with a name ("(1)",
-- "(2)", ... at first), an icon (the first unit's) and, if the player gives one, a key. They are kept apart from the
-- game's structure templates (their own profile entry). With the option "Factory build queue templates" on (Gameplay,
-- the Build templates group; off at first), a build menu whose selection is factories only has a Templates tab with
-- the templates the factories can build in full; a left click on one puts the whole queue on every selected factory
-- (each unit with its count, an upgrade as an upgrade); a right click gives the game's template menu (rename, change
-- icon, key, delete). A button beside the pause button, and the key action `reforged_factory_queue_template` (no key at
-- first), save the first selected factory's queue as a new template. The build menu's own part is a hook block at the end
-- of our construction.lua hook. A Vanilla game has none of it.

local function Vanilla()
    local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and v
end

-- the profile entry the templates are kept under
Entry = 'reforged_factory_queue_templates'
-- template numbers the build menu's template menu is given, apart from the structure templates' (1, 2, ...)
Base = 100000

function Enabled()
    if Vanilla() then return false end
    local ok, v = pcall(function() return import('/lua/user/prefs.lua').GetOption('reforged_factory_queue_templates') end)
    return ok and (v == 1 or v == true)
end

local function Prefs() return import('/lua/user/prefs.lua') end

-- the saved templates, as the profile has them (a list; empty when none)
function All()
    local ok, list = pcall(function() return Prefs().GetFromCurrentProfile(Entry) end)
    if ok and type(list) == 'table' then return list end
    return {}
end

local function Store(list)
    Prefs().SetToCurrentProfile(Entry, list)
end

-- the icon the game has a picture for (the unit's), else false (the game's default picture)
local function IconOf(id)
    if id and DiskGetFileInfo('/textures/ui/common/icons/units/' .. id .. '_icon.dds') then return id end
    return false
end

-- A queue as the build menu gives it ({ id =, count = } each) made a new template; returns its number in the list, or nil
-- when the queue is empty.
function Add(queue)
    local entries = {}
    for _, e in queue or {} do
        if type(e) == 'table' and e.id and (e.count or 0) > 0 then table.insert(entries, { e.id, e.count }) end
    end
    if not entries[1] then return nil end
    local list = All()
    local used = {}
    for _, t in list do used[t.name or ''] = true end
    local n = 1
    while used['(' .. n .. ')'] do n = n + 1 end
    table.insert(list, { name = '(' .. n .. ')', icon = IconOf(entries[1][1]), templateData = entries })
    Store(list)
    return table.getn(list)
end

local function Edit(number, f)
    local list = All()
    local t = list[number]
    if not t then return false end
    local result = f(t, list)
    Store(list)
    if result == nil then return true end
    return result
end

function Remove(number)
    local list = All()
    if not list[number] then return end
    table.remove(list, number)
    Store(list)
end
function Rename(number, name)
    Edit(number, function(t) t.name = name end)
end
function SetIcon(number, icon)
    Edit(number, function(t) t.icon = icon end)
end
-- a key (the letter's code) for a template; false if another factory template has it already
function SetKey(number, key)
    return Edit(number, function(t, list)
        for i, other in list do
            if i ~= number and other.key == key then return false end
        end
        t.key = key
    end)
end
function ClearKey(number)
    Edit(number, function(t) t.key = nil end)
end

-- every selected unit a factory (the selection as the build menu has it: a list of units)
function AllFactories(selection)
    if not selection or not selection[1] then return false end
    for _, u in selection do
        if IsDestroyed(u) or u:IsDead() or not u:IsInCategory('FACTORY') then return false end
    end
    return true
end

-- The templates the selection can build in full, `buildable` being a list of unit ids the factories can build: each as a
-- fresh table for the build menu (templateID: Base plus its number; reforgedQueue: ours).
function ForBuildable(buildable)
    local can = {}
    for _, id in buildable do can[id] = true end
    local out = {}
    for i, t in All() do
        local ok = type(t.templateData) == 'table' and t.templateData[1] ~= nil
        if ok then
            for _, e in t.templateData do
                if not can[e[1]] then ok = false break end
            end
        end
        if ok then
            table.insert(out, { name = t.name, icon = t.icon, key = t.key, templateData = t.templateData,
                                templateID = Base + i, reforgedQueue = true })
        end
    end
    return out
end

-- Whether the entry is an upgrade of one of the selected units (the game's own test for an upgrade click)
local function UpgradeOf(id, selection)
    local bp = __blueprints[id]
    if not bp or not bp.General or bp.General.UpgradesFrom == 'none' or bp.General.UpgradesFrom == nil then return false end
    for _, u in selection do
        if u and not IsDestroyed(u) and not u:IsDead() then
            local ub = u:GetBlueprint()
            if bp.General.UpgradesFrom == ub.BlueprintId or bp.General.UpgradesFrom == ub.General.UpgradesTo then return true end
            if bp.General.UpgradesFromBase and bp.General.UpgradesFromBase ~= 'none' then
                if bp.General.UpgradesFromBase == ub.BlueprintId or bp.General.UpgradesFromBase == ub.General.UpgradesFromBase then return true end
            end
        end
    end
    return false
end

-- A template given to the selected factories: each entry as a build with its count, or an upgrade; returns how many
-- entries were given.
Last = {}
function Apply(template, selection)
    local n = 0
    Last = { what = 'apply', entries = {} }
    for _, e in template.templateData or {} do
        if UpgradeOf(e[1], selection) then
            IssueBlueprintCommand("UNITCOMMAND_Upgrade", e[1], 1, false)
            table.insert(Last.entries, { e[1], 1, 'upgrade' })
        else
            IssueBlueprintCommand("UNITCOMMAND_BuildFactory", e[1], e[2])
            table.insert(Last.entries, { e[1], e[2], 'build' })
        end
        n = n + 1
    end
    return n
end

Actions = {
    { name = 'reforged_factory_queue_template', category = 'selection',
      text = 'Save the selected factory\'s build queue as a factory queue template (with the option "Factory build queue templates" on)' },
}

-- A key action of ours pressed (our keyactions.lua hook makes each one call this)
function Run(name)
    if Vanilla() or name ~= 'reforged_factory_queue_template' then return end
    local ok, why = pcall(function() return import('/lua/ui/game/construction.lua').ReforgedSaveFactoryQueue() end)
    if not ok then WARN("Reforged factory queue templates: " .. tostring(why)) end
end
