-- Reforged's automatic overcharge, the interface's half (ours, 2026-12-11; clean-room F-sim-214 and keys.md). The
-- simulation's half is the order ReforgedAutoOvercharge (our hook of /lua/SimCallbacks.lua) and each unit's second
-- overcharge weapon, AutoOverCharge. This file keeps what the simulation says (Sync.ReforgedAutoOC, only the units whose
-- state changed in a beat; a unit it never mentioned is off), tells which selected units can use the weapon, and sends the
-- switch. The orders panel's button (our hook of orders.lua) calls Toggle. Not in a Vanilla game (mode.lua), whose units
-- have no such weapon and whose simulation takes no such order.

local Vanilla = function() return import('/moho64ui/reforged/mode.lua').Vanilla() end

-- the blueprints whose weapon list holds the automatic overcharge from the start; the support commander of the
-- Seraphim has it only with its Overcharge enhancement
local WEAPON = 'AutoOverCharge'
local ENHANCED = { xsl0301 = 'Overcharge' }

-- each unit's state as the simulation said (Sync.ReforgedAutoOC): entity id (a string) -> true / false
State = {}
local count = 0
-- for the tests: the last order sent (false for none), and how many sync lists came
Sent = false
Received = 0

-- (called back when a state changes, by name: our hook of orders.lua repaints the button)
local watchers = {}
function SetWatcher(name, f) watchers[name] = f end

local function Trim()
    local keep, n = {}, 0
    for id, v in State do
        if GetUnitById(id) then keep[id] = v; n = n + 1 end
    end
    State, count = keep, n
end

-- Sync.ReforgedAutoOC of a beat: { [entity id] = true or false } (our hook of /lua/UserSync.lua)
function OnSync(list)
    if type(list) ~= 'table' then return end
    for id, on in list do
        local key = tostring(id)
        if State[key] == nil then count = count + 1 end
        State[key] = on and true or false
    end
    Received = Received + 1
    if count > 4000 then Trim() end
    for _, f in watchers do
        local ok, why = pcall(f)
        if not ok then WARN("Reforged automatic overcharge: " .. tostring(why)) end
    end
end

local function HasWeapon(bp)
    for _, w in bp and bp.Weapon or {} do
        if w.Label == WEAPON then return true end
    end
    return false
end

-- whether the unit has the weapon now (the Seraphim support commander only with its enhancement)
function Capable(unit)
    if not unit or IsDestroyed(unit) then return false end
    local bp = unit:GetBlueprint()
    if not bp or not HasWeapon(bp) then return false end
    -- (a support commander preset is its plain unit's copy with its own id: the Seraphim presets that hold no Overcharge
    -- upgrade have no overcharge, and no button, PR-126)
    local base = bp.ReforgedPreset and bp.ReforgedPreset.Base or bp.BlueprintId
    local need = ENHANCED[base]
    if need then
        local have = import('/lua/enhancementcommon.lua').GetEnhancements(unit:GetEntityId())
        for _, name in have or {} do
            if name == need then return true end
        end
        return false
    end
    return true
end

-- the units of the list that have the weapon
function CapableOf(units)
    local out = {}
    for _, u in units or {} do
        if Capable(u) then table.insert(out, u) end
    end
    return out
end

function IsOn(unit)
    return unit ~= nil and State[tostring(unit:GetEntityId())] == true
end

-- 'all' when every capable unit of the list is on, 'none' when none is, 'mixed' otherwise ('none' for no units)
function StateOf(units)
    local yes, no = 0, 0
    for _, u in CapableOf(units) do
        if IsOn(u) then yes = yes + 1 else no = no + 1 end
    end
    if yes > 0 and no == 0 then return 'all' end
    if yes > 0 then return 'mixed' end
    return 'none'
end

-- the switch for the capable units among `units` (default: the selection): off when every one is on, on otherwise.
-- Returns the state it asked for, or nil when it asked for nothing
function Toggle(units)
    if Vanilla() then return nil end
    units = CapableOf(units or GetSelectedUnits())
    if not units[1] then return nil end
    local want = StateOf(units) ~= 'all'
    Sent = want
    SimCallback({ Func = 'ReforgedAutoOvercharge', Args = { On = want } }, true)
    return want
end

-- whether the selection gets the orders panel's button: it holds a unit with the weapon
function ShowsButton(units)
    if Vanilla() then return false end
    for _, u in units or {} do
        if Capable(u) then return true end
    end
    return false
end
