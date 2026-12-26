-- Reforged's ring-building ("capping") from the interface (ours, 2026-12-11; task AQ item 4, built from the plain-words
-- descriptions in the clean-room notes ui-p1.md F-ui-002 and F-ui-003 and sim-p1.md F-sim-021 to F-sim-027). Two
-- ways to ask for a ring of structures round one of the player's own structures; the ring itself is the simulation's
-- (ReforgedRing, data/fixes-stock/hook/lua/BuildingTemplates.lua: which engineers build, the faction, the free spots):
--
-- 1. Assist to cap: engineers told to assist (a right click) one of the player's structures also get a ring, by these
--    rules (each kind under an Options row of its own, Gameplay, "Reforged: Ring-Building"):
--      extractor, tech 3: storages on any assist; with Shift on the second assist in a row: fabricators (when on);
--      extractor, tech 2, not upgrading: storages on any assist;
--      extractor, tech 2, upgrading: with Shift on the second assist in a row storages, on the third fabricators;
--      extractor, upgrading, a double click without Shift: storages (behind the help with the upgrade);
--      extractor, tech 1, upgrading: with Shift on the second assist in a row storages; not upgrading: nothing;
--      radar or omni: tech 2 not upgrading or tech 3: power on any assist; tech 1 or 2 upgrading: with Shift on the
--      second assist in a row;
--      tech 2 artillery: tech 1 power on any assist; tech 3 or experimental artillery (not the Aeon rapid-fire one,
--      xab2307): tech 3 power on any assist.
--    "In a row": the last two structures assisted are remembered; another structure starts over; an assist without
--    Shift on an upgrading structure forgets them (it only helps the upgrade); so does a ring ordered, but for the
--    storages that may still be followed by fabricators (a tech 3 or an upgrading tech 2 extractor's).
-- 2. The cap key (Key Bindings: "Cap the structure under the mouse", and its queued twin; no key at first): the
--    structure under the mouse, any tech, upgrading or not: an extractor gets storages, pressed again within half a
--    second fabricators (all eight, behind the storages); a tech 2 artillery tech 1 power, a tech 3 or experimental
--    one tech 3 power; a radar or omni tech 1 power when its Options row is on. The plain key first clears the
--    selection's orders; the queued one adds the ring behind them.
-- A short notice says what was ordered: "Cap with storages", "Cap with fabricators", "Cap with power generators".
-- A Vanilla game has none of this (mode.lua).

local Prefs = import('/lua/user/prefs.lua')

local function Vanilla()
    return import('/moho64ui/reforged/mode.lua').Vanilla()
end

-- The Options rows (Gameplay tab; our hook of /lua/options/options.lua adds them)
Options = {
    storages = 'reforged_cap_storages',          -- 0 / 1, default 1
    fabricators = 'reforged_cap_fabricators',    -- 0 / 4 / 8, default 0
    radar = 'reforged_cap_radar',                -- 0 / 1, default 1
    artillery2 = 'reforged_cap_artillery2',      -- 0 / 1, default 1
    artillery3 = 'reforged_cap_artillery3',      -- 0 / 1, default 1
}
local Defaults = { reforged_cap_storages = 1, reforged_cap_fabricators = 0, reforged_cap_radar = 1,
    reforged_cap_artillery2 = 1, reforged_cap_artillery3 = 1 }

local function Option(key)
    local v = nil
    pcall(function() v = Prefs.GetOption(key) end)
    if v == nil then v = Defaults[key] end
    if v == true then return 1 end
    return tonumber(v) or 0
end

function OptionRows()
    local function Toggle(title, key, tip)
        return {
            title = title, key = key, tip = tip, type = 'toggle', default = Defaults[key],
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "<LOC _On>", key = 1 } } },
        }
    end
    local rows = {
        Toggle("Assist to Cap Extractors with Storages", Options.storages,
            "Engineers told to assist one of your mass extractors also build mass storages on its four sides: a tech 2 or tech 3 extractor on any assist, an upgrading tech 1 or tech 2 one on a second assist with Shift."),
        {
            title = "Assist to Cap Extractors with Fabricators", key = Options.fabricators, type = 'toggle', default = 0,
            tip = "Engineers told to assist one of your mass extractors again with Shift build tech 2 mass fabricators round it: a tech 3 extractor on the second assist in a row, an upgrading tech 2 one on the third. Up to 4: the corners; up to 8: the corners and four more outside the storages.",
            set = function(key, value, startup) end,
            custom = { states = { { text = "<LOC _Off>", key = 0 }, { text = "Up to 4", key = 4 }, { text = "Up to 8", key = 8 } } },
        },
        Toggle("Assist to Cap Radar with Power", Options.radar,
            "Engineers told to assist one of your radar or omni sensors also build tech 1 power generators on its four sides: a tech 2 one not upgrading or a tech 3 one on any assist, an upgrading one on a second assist with Shift. Also what the cap key does at a radar."),
        Toggle("Assist to Cap Tech 2 Artillery with Power", Options.artillery2,
            "Engineers told to assist one of your tech 2 artillery installations also build tech 1 power generators on its four sides."),
        Toggle("Assist to Cap End-Game Artillery with Power", Options.artillery3,
            "Engineers told to assist one of your tech 3 or experimental artillery also build tech 3 power generators on its four sides (not round the Aeon rapid-fire artillery)."),
    }
    -- (ui8sacu, PR-71) the button offered after an assisted extractor upgrade (/moho64ui/reforged/capprompt.lua)
    table.insert(rows, import('/moho64ui/reforged/capprompt.lua').OptionRow())
    return rows
end

-- (for the tests) the last request sent: { kind, target, clear } or why none was
Last = nil
Sent = 0

local Messages = {
    storages = "Cap with storages",
    fabricators4 = "Cap with fabricators", fabricators8 = "Cap with fabricators",
    power1 = "Cap with power generators", power3 = "Cap with power generators",
}

local function Send(target, kind, clear)
    SimCallback({ Func = 'ReforgedRing', Args = { target = target:GetEntityId(), kind = kind, clear = clear and true or false } }, true)
    Sent = Sent + 1
    Last = { kind = kind, target = target:GetEntityId(), clear = clear and true or false }
    pcall(function() import('/moho64ui/reforged/hud.lua').Notice(Messages[kind] or kind, 'ffb8e0ff', 3) end)
end

local function In(u, expr) return u:IsInCategory(expr) end
local function Tech(u)
    if In(u, 'TECH3') then return 3 end
    if In(u, 'TECH2') then return 2 end
    if In(u, 'TECH1') then return 1 end
    if In(u, 'EXPERIMENTAL') then return 4 end
    return 0
end
local function Upgrading(u)
    local ok, focus = pcall(function() return u:GetFocus() end)
    return ok and focus ~= nil
end
local function IsExtractor(u) return In(u, 'MASSEXTRACTION') and In(u, 'STRUCTURE') end
local function IsRadar(u) return (In(u, 'RADAR') or In(u, 'OMNI')) and In(u, 'STRUCTURE') end
local function IsArtillery2(u) return In(u, 'ARTILLERY') and In(u, 'STRUCTURE') and In(u, 'TECH2') end
local function IsArtillery3(u)
    return In(u, 'ARTILLERY') and In(u, 'STRUCTURE') and (In(u, 'TECH3') or In(u, 'EXPERIMENTAL'))
        and u:GetUnitId() ~= 'xab2307'
end
local function Own(u)
    return u and not u:IsDead() and u:GetArmy() == GetFocusArmy() and In(u, 'STRUCTURE')
end
local function HasEngineer(units)
    for _, u in units or {} do
        if not u:IsDead() and In(u, 'ENGINEER') then return true end
    end
    return false
end

-- ---- 1. assist to cap ------------------------------------------------------------------------------------------------

-- the last two structures assisted (entity ids), the latest last
local memory = {}
function Forget() memory = {} end

-- the assists in a row on this structure, this one counted
local function InARow(id)
    local n = 1
    if memory[2] == id then
        n = 2
        if memory[1] == id then n = 3 end
    end
    return n
end
local function Remember(id)
    table.insert(memory, id)
    while table.getn(memory) > 2 do table.remove(memory, 1) end
end

-- The rule for an assist with Shift (`shift`) on `u`, assisted `n` times in a row: the kind to order or nil, and
-- whether the memory is kept after it
function Rule(u, n, shift)
    local tech, upgrading = Tech(u), Upgrading(u)
    if IsExtractor(u) then
        local storages, fabricators = Option(Options.storages) == 1, Option(Options.fabricators)
        if fabricators > 0 and shift and ((tech == 2 and upgrading and n >= 3) or (tech == 3 and n >= 2)) then
            return (fabricators == 8) and 'fabricators8' or 'fabricators4', false
        end
        if storages then
            if tech == 3 then return 'storages', true end
            if tech == 2 and not upgrading then return 'storages', false end
            if shift and upgrading and n >= 2 and (tech == 1 or tech == 2) then return 'storages', tech == 2 end
        end
        return nil, true
    end
    if IsArtillery2(u) then
        if Option(Options.artillery2) == 1 then return 'power1', false end
        return nil, true
    end
    if IsArtillery3(u) then
        if Option(Options.artillery3) == 1 then return 'power3', false end
        return nil, true
    end
    if IsRadar(u) then
        if Option(Options.radar) == 1 then
            if tech >= 3 or (tech == 2 and not upgrading) or (shift and upgrading and n >= 2 and (tech == 1 or tech == 2)) then
                return 'power1', false
            end
        end
        return nil, true
    end
    return nil, true
end

-- the last plain assist of an upgrading structure, for a double click
local DoubleTime = 0.6
local plain = { id = nil, time = -10 }

-- commandmode.OnCommandIssued heard an order (our hook of /lua/ui/game/commandmode.lua)
function OnAssist(command)
    if Vanilla() then return end
    if type(command) ~= 'table' or command.CommandType ~= 'Guard' then return end
    local target = command.Target
    if type(target) ~= 'table' or target.Type ~= 'Entity' or not target.EntityId then return end
    if not command.Units or not command.Units[1] or not HasEngineer(command.Units) then return end
    local u = GetUnitById(target.EntityId)
    if not Own(u) then return end
    local id = u:GetEntityId()
    local shift = not command.Clear
    if Upgrading(u) and not shift then
        Forget()
        -- (TODO 107, 2026-12-26: a double click, two plain assists within DoubleTime, on an upgrading extractor asks for the
        -- storages as the second assist with Shift does; the engineers help the upgrade first, then build them)
        local now = GetSystemTimeSeconds()
        local double = plain.id == id and now - plain.time <= DoubleTime and IsExtractor(u)
        plain.id, plain.time = id, now
        if double then
            plain.id = nil
            if Option(Options.storages) == 1 then
                Send(u, 'storages', false)
                return
            end
        end
        Last = 'an upgrade assisted without Shift'
        return
    end
    local n = InARow(id)
    Remember(id)
    local kind, keep = Rule(u, n, shift)
    if not kind then
        Last = 'no ring for this assist'
        return
    end
    if not keep then Forget() end
    Send(u, kind, false)
end

-- ---- 2. the cap key --------------------------------------------------------------------------------------------------

local lastKey = { id = nil, tick = -100, kind = nil }

-- The cap key: the structure under the mouse; `queued` the Shift twin (the ring behind the selection's orders)
function CapKey(queued)
    if Vanilla() then return end
    local selection = GetSelectedUnits()
    if not selection or not selection[1] then
        Last = 'nothing selected'
        return
    end
    local info = GetRolloverInfo()
    local u = info and info.userUnit
    if not Own(u) then
        Last = 'no structure of yours under the mouse'
        return
    end
    if not HasEngineer(selection) then
        Last = 'no engineer selected'
        return
    end
    local id = u:GetEntityId()
    local tick = GameTick()
    local kind
    local clear = not queued
    if IsExtractor(u) then
        local again = lastKey.id == id and tick - lastKey.tick <= 5
        if again and lastKey.kind == 'storages' then
            -- (behind the storages the first press ordered: never clearing them)
            kind = 'fabricators8'
            clear = false
        elseif again then
            Last = 'pressed again too soon'
            return
        else
            kind = 'storages'
        end
    elseif IsArtillery2(u) then
        kind = 'power1'
    elseif IsArtillery3(u) then
        kind = 'power3'
    elseif IsRadar(u) and Option(Options.radar) == 1 then
        kind = 'power1'
    else
        Last = 'nothing to cap there'
        return
    end
    lastKey = { id = id, tick = tick, kind = kind }
    Send(u, kind, clear)
end
