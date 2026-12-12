-- Reforged's target priorities, the interface's half (ours, 2026-12-11; built only from the
-- clean-room notes sim-p1.md F-sim-011 to F-sim-014). The simulation's half, and what each list
-- holds, is /moho64ui/reforged/targeting_sim.lua (the order ReforgedTargetPriority, our hook of /lua/SimCallbacks.lua).
--
--   - Snipe mode: a right click on the orders panel's Attack button (our hook of orders.lua), or the key action
--     reforged_target_snipe. If every selected unit is in snipe mode they all go back to their default targets;
--     otherwise (none or some) they all go into snipe mode. The button wears a red mark while every selected unit is
--     in snipe mode, a question mark while only some are. A left click on the button stays the Attack order.
--   - The type under the cursor first: the key action reforged_target_hovered. Hover any unit (yours, an ally's, an
--     enemy's, or one remembered under the fog) and press it: the selected units shoot that type first, then its
--     kin (the simulation's file says which). Nothing under the cursor: nothing happens.
--   - Back to default: the key action reforged_target_default.
-- Each unit keeps its set until it is changed (a new order does not change it). Not in a Vanilla game (mode.lua),
-- where the simulation takes no such order either.

local Vanilla = function() return import('/moho64ui/reforged/mode.lua').Vanilla() end

-- each unit's set as the simulation said (Sync.ReforgedTargetPriority): entity id -> { key, name }
State = {}
local count = 0
-- for the tests: the last order sent (false for none: a module's variable set to nil is gone, and reading it is an
-- error), and how many sync lists came
Sent = false
Received = 0

-- (called back when the sets change, by name: our hook of orders.lua repaints the Attack button)
local watchers = {}
function SetWatcher(name, f) watchers[name] = f end

local function Trim()
    -- (the ids of units gone, once the table is big)
    local keep, n = {}, 0
    for id, v in State do
        if GetUnitById(id) then keep[id] = v; n = n + 1 end
    end
    State, count = keep, n
end

-- Sync.ReforgedTargetPriority of a beat: { { id, key, name }, ... } (our hook of /lua/UserSync.lua)
function OnSync(list)
    if type(list) ~= 'table' then return end
    for _, e in list do
        if type(e) == 'table' and e[1] then
            local id = tostring(e[1])
            if not State[id] then count = count + 1 end
            State[id] = { key = e[2], name = e[3] }
        end
    end
    Received = Received + 1
    if count > 4000 then Trim() end
    for _, f in watchers do
        local ok, why = pcall(f)
        if not ok then WARN("Reforged target priorities: " .. tostring(why)) end
    end
end

function KeyOf(unit)
    local s = unit and not IsDestroyed(unit) and State[tostring(unit:GetEntityId())]
    return s and s.key or 'default'
end

-- 'all' when every one of the units is in snipe mode, 'none' when none is, 'mixed' otherwise (and 'none' for no units)
function SnipeState(units)
    local yes, no = 0, 0
    for _, u in units or {} do
        if KeyOf(u) == 'snipe' then yes = yes + 1 else no = no + 1 end
    end
    if yes > 0 and no == 0 then return 'all' end
    if yes > 0 then return 'mixed' end
    return 'none'
end

local function Send(args)
    if Vanilla() then return false end
    local units = GetSelectedUnits()
    if not units or not units[1] then return false end
    Sent = args
    SimCallback({ Func = 'ReforgedTargetPriority', Args = args }, true)
    return true
end

function ToggleSnipe()
    local units = GetSelectedUnits()
    if not units or not units[1] then return false end
    if SnipeState(units) == 'all' then
        return Send({ Preset = 'default' })
    end
    return Send({ Preset = 'snipe' })
end

function Default()
    return Send({ Preset = 'default' })
end

-- the in-game name of a unit type (its description, as the game's own panels show it)
local function NameOf(id)
    local bp = __blueprints and __blueprints[id]
    if not bp then return id end
    local text = bp.Description or (bp.General and bp.General.UnitName) or id
    local ok, name = pcall(LOC, text)
    return (ok and type(name) == 'string' and name ~= '') and name or id
end

function PrioritizeHovered()
    local info = GetRolloverInfo()
    local id = info and info.blueprintId
    if type(id) ~= 'string' or id == '' or id == 'unknown' then return false end
    id = string.lower(id)
    if not (__blueprints and __blueprints[id]) then return false end
    return Send({ Preset = 'unit', Id = id, Name = NameOf(id) })
end

-- (for interface panels of later: a named list of our expressions, /moho64ui/reforged/targeting_sim.lua Parse)
function Custom(name, list, exclusive)
    if type(list) ~= 'table' then return false end
    return Send({ Preset = 'custom', Name = name, List = list, Exclusive = exclusive and true or false })
end

-- The Attack button's tip in a Reforged game: the game's own, with the right click told (the button keeps the key
-- label of the game's Attack action)
local tipsSet = false
function AttackTip()
    if not tipsSet then
        tipsSet = true
        local ok, T = pcall(import, '/lua/ui/help/tooltips.lua')
        local tips = ok and T and T.Tooltips
        if tips then
            local own = tips['attack'] or {}
            local function base(v, fallback)
                local okL, s = pcall(LOC, v or fallback)
                return okL and s or fallback
            end
            tips['reforged_attack'] = {
                title = base(own.title, 'Attack'),
                description = base(own.description, 'Attack a unit or the ground.') ..
                    ' Right click: snipe mode on or off for the selected units (commanders, strategic weapons, extractors, power and shields first).',
                keyID = own.keyID or 'attack',
            }
        end
    end
    return 'reforged_attack'
end
