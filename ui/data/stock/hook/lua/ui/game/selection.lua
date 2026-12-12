-- [Q3-ui2] (2026-12-11) Control groups as the community's game has them (ui.md F-ui-022, F-ui-023; our own, from the
-- clean-room notes and the original game's script only). This file is a hook: the program reads it after the game's
-- /lua/ui/game/selection.lua, in the same chunk, so it sees that file's locals (selectionSets,
-- selectionSetCallbacks). The number keys reach it as the game's do (UI_ApplySelectionSet and UI_MakeSelectionSet
-- call ApplySelectionSet and AddCurrentSelectionSet here; Shift and a number AppendSetToSelection, Ctrl-Shift and a
-- number FactorySelection). In a Reforged game:
--   - recall selects the group's units without its factories (mobile factories count as units), and a group of
--     factories alone its factories, as the game's own does; dead units leave the group; an empty group is cleared;
--   - the same group recalled again within the Options' "Double tap control group decay (in ms)" (1,000) moves the
--     camera to it as "Double tap control group behavior" says: move and zoom to fit (at first), move only, move and
--     only ever zoom out, or nothing; the camera's turn is put back to north up;
--   - "Steal from other control groups" (off at first): a unit put in a group leaves every other group;
--   - "Add to factory control group" (off at first): what a grouped factory builds joins its groups; a grouped
--     building's upgrade joins them always (an upgraded building keeps its groups);
--   - new keys (unbound): add the selection to group N (the selection stays as it is), merge the selection into
--     group N and select the whole group, and undo the last recall (the selection before it, without units dead
--     since; the next recall is no double tap).
-- A Vanilla game keeps the game's own groups.

local function ReforgedGroupsOn()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return not (ok and vanilla)
end

local function ReforgedGroupOption(key, default)
    local ok, v = pcall(function() return import('/lua/user/prefs.lua').GetOption(key) end)
    if ok and v ~= nil then return v end
    return default
end

-- for the tests: the last double tap's camera rule, the undo's selection
ReforgedGroupState = { tap = nil, undo = nil, joined = 0 }

local reforgedTap = { name = nil, at = -100 }

-- the camera to a group, as "Double tap control group behavior" says
local function ReforgedGroupCamera(units)
    local how = ReforgedGroupOption('reforged_group_tap', 'zoom')
    ReforgedGroupState.tap = how
    if how == 'none' or not units or not units[1] then return end
    if how == 'zoom' then
        UIZoomTo(units)
    else
        local cam = GetCamera('WorldCamera')
        local lo, hi, y = nil, nil, 0
        for _, u in units do
            local p = u:GetPosition()
            if not lo then lo, hi = { p[1], p[3] }, { p[1], p[3] } end
            lo[1], lo[2] = math.min(lo[1], p[1]), math.min(lo[2], p[3])
            hi[1], hi[2] = math.max(hi[1], p[1]), math.max(hi[2], p[3])
            y = y + p[2]
        end
        local centre = { (lo[1] + hi[1]) / 2, y / table.getn(units), (lo[2] + hi[2]) / 2 }
        local zoom = cam:GetZoom()
        if how == 'zoomout' then
            -- (to fit: the larger span and 20 on each side, as the game's zoom to units)
            zoom = math.max(zoom, math.max(hi[1] - lo[1], hi[2] - lo[2]) + 40)
        end
        cam:MoveTo(centre, nil, zoom, 0)
    end
    pcall(function() GetCamera('WorldCamera'):RevertRotation() end)
end

-- a recall of a group: a double tap when the same group was recalled within the decay time
local function ReforgedGroupTapped(name, units)
    local now = GetSystemTimeSeconds()
    local decay = (tonumber(ReforgedGroupOption('reforged_group_tap_ms', 1000)) or 1000) / 1000
    if reforgedTap.name == name and now - reforgedTap.at <= decay then
        reforgedTap.name = nil
        ReforgedGroupCamera(units)
    else
        reforgedTap.name, reforgedTap.at = name, now
    end
end

local function ReforgedRememberSelection()
    ReforgedGroupState.undo = GetSelectedUnits() or {}
end

-- ---- recall ------------------------------------------------------------------------------------------------------

local ApplySelectionSetGame = ApplySelectionSet
function ApplySelectionSet(name)
    if not ReforgedGroupsOn() then return ApplySelectionSetGame(name) end
    name = tostring(name)
    if not selectionSets[name] then return end
    selectionSets[name] = ValidateUnitsList(selectionSets[name])
    local selection = EntityCategoryFilterDown(categories.ALLUNITS - (categories.FACTORY - categories.MOBILE), selectionSets[name]) or {}
    if table.getn(selection) == 0 then
        selection = EntityCategoryFilterDown(categories.FACTORY - categories.MOBILE, selectionSets[name]) or {}
        if table.getn(selection) == 0 then
            AddSelectionSet(name, nil)
            return
        end
    end
    ReforgedRememberSelection()
    SelectUnits(selection)
    local ids = {}
    for _, u in selection do table.insert(ids, u:GetEntityId()) end
    SimCallback({ Func = 'OnControlGroupApply', Args = ids })
    ReforgedGroupTapped(name, selection)
    for _, f in selectionSetCallbacks do f(name, selectionSets[name], true) end
end

local AppendSetToSelectionGame = AppendSetToSelection
function AppendSetToSelection(name)
    if not ReforgedGroupsOn() then return AppendSetToSelectionGame(name) end
    name = tostring(name)
    selectionSets[name] = ValidateUnitsList(selectionSets[name] or {})
    local set = EntityCategoryFilterDown(categories.ALLUNITS - (categories.FACTORY - categories.MOBILE), selectionSets[name]) or {}
    local now = GetSelectedUnits()
    if not now then return ApplySelectionSet(name) end
    if not set[1] then return end
    ReforgedRememberSelection()
    for _, u in set do table.insert(now, u) end
    SelectUnits(now)
    ReforgedGroupTapped(name, GetSelectedUnits() or now)
end

local FactorySelectionGame = FactorySelection
function FactorySelection(name)
    if not ReforgedGroupsOn() then return FactorySelectionGame(name) end
    name = tostring(name)
    selectionSets[name] = ValidateUnitsList(selectionSets[name] or {})
    local set = EntityCategoryFilterDown(categories.FACTORY, selectionSets[name]) or {}
    if not set[1] then return end
    ReforgedRememberSelection()
    SelectUnits(set)
    ReforgedGroupTapped('factories ' .. name, set)
end

-- ---- making groups -----------------------------------------------------------------------------------------------

local ReforgedGroupWatch

local AddSelectionSetGame = AddSelectionSet
function AddSelectionSet(name, unitArray)
    if ReforgedGroupsOn() then
        name = tostring(name)
        -- (stealing: the units leave every other group)
        if unitArray and unitArray[1] and ReforgedGroupOption('reforged_group_steal', 0) == 1 then
            local taken = {}
            for _, u in unitArray do taken[u:GetEntityId()] = true end
            for other, units in selectionSets do
                if other ~= name and units then
                    local keep, changed = {}, false
                    for _, u in units do
                        if not u:IsDead() and taken[u:GetEntityId()] then
                            changed = true
                            pcall(function() u:RemoveSelectionSet(other) end)
                        else
                            table.insert(keep, u)
                        end
                    end
                    if changed then
                        selectionSets[other] = keep
                        for _, f in selectionSetCallbacks do f(other, keep, false) end
                    end
                end
            end
        end
        if unitArray and unitArray[1] then ReforgedGroupWatch() end
    end
    return AddSelectionSetGame(name, unitArray)
end

-- (the key actions: /moho64ui/reforged/selectkeys.lua and our keyactions.lua hook)
-- The selection joins group `name`; the selection stays as it is.
function ReforgedAddToGroup(name)
    name = tostring(name)
    local sel = GetSelectedUnits()
    if not sel or not sel[1] then return end
    local units = ValidateUnitsList(selectionSets[name] or {})
    local have = {}
    for _, u in units do have[u:GetEntityId()] = true end
    for _, u in sel do
        if not have[u:GetEntityId()] then table.insert(units, u) end
    end
    AddSelectionSet(name, units)
end

-- The selection joins group `name`, then the whole group is selected.
function ReforgedMergeGroup(name)
    name = tostring(name)
    ReforgedAddToGroup(name)
    local units = ValidateUnitsList(selectionSets[name] or {})
    if units[1] then SelectUnits(units) end
end

-- The selection from before the last recall (units dead since left out); the next recall is no double tap.
function ReforgedUndoRecall()
    reforgedTap.name = nil
    local before = ReforgedGroupState.undo
    if not before then return end
    ReforgedGroupState.undo = nil
    local alive = ValidateUnitsList(before)
    if alive[1] then SelectUnits(alive) else SelectUnits(nil) end
end

-- ---- what grouped factories build, and grouped buildings' upgrades ----------------------------------------------

-- every half second: each grouped factory's or building's focus (what it builds) at the last look, with the builder's
-- kind and groups then; when the focus has moved on (or the builder is gone: an upgrade takes its building's place)
-- and what it built stands, that joins those groups (a factory's product only with the option; a building's upgrade
-- always)
local reforgedFocus = {}   -- builder's entity id -> { focus, groups, id = its blueprint, factory }
local reforgedWatching = false

local function ReforgedGroupLook()
    local addProducts = ReforgedGroupOption('reforged_group_factory_add', 0) == 1
    local groupsOf, unitOf = {}, {}
    for name, units in selectionSets do
        for _, u in units or {} do
            if not u:IsDead() and (u:IsInCategory('FACTORY') or u:IsInCategory('STRUCTURE')) then
                local id = u:GetEntityId()
                groupsOf[id] = groupsOf[id] or {}
                table.insert(groupsOf[id], name)
                unitOf[id] = u
            end
        end
    end
    local focusOf = {}
    for id, u in unitOf do
        pcall(function() focusOf[id] = u:GetFocus() end)
    end
    for id, seen in reforgedFocus do
        local before, now = seen.focus, focusOf[id]
        if before ~= now and not before:IsDead() then
            local bp = before:GetBlueprint()
            local from = bp and bp.General and bp.General.UpgradesFrom
            local upgrade = before:IsInCategory('STRUCTURE') and from and string.lower(from) == string.lower(seen.id)
            local product = addProducts and seen.factory and not before:IsInCategory('STRUCTURE')
            if upgrade or product then
                for _, name in seen.groups do
                    local set = selectionSets[name]
                    if set then
                        local there = false
                        for _, v in set do if v == before then there = true end end
                        if not there then
                            table.insert(set, before)
                            pcall(function() before:AddSelectionSet(name) end)
                            ReforgedGroupState.joined = ReforgedGroupState.joined + 1
                        end
                    end
                end
            end
        end
    end
    local focusNow = {}
    for id, u in unitOf do
        local now = focusOf[id]
        if now and not now:IsDead() then
            focusNow[id] = { focus = now, groups = groupsOf[id], id = u:GetBlueprint().BlueprintId, factory = u:IsInCategory('FACTORY') }
        end
    end
    reforgedFocus = focusNow
end

ReforgedGroupWatch = function()
    if reforgedWatching then return end
    reforgedWatching = true
    ForkThread(function()
        while true do
            WaitSeconds(0.5)
            if not SessionIsActive() then break end
            local ok, why = pcall(ReforgedGroupLook)
            if not ok then
                WARN("Reforged control groups: " .. tostring(why))
                break
            end
        end
        reforgedWatching = false
    end)
end
