-- Reforged's hotkey presets and the player's own keys (ours, 2026-12-09). A long-time player: "I've been playing FAF
-- for over 10 years; it has convenient presets, and you can also assign any custom hotkeys you like. In my opinion,
-- the system you've implemented using the ALT key isn't quite as convenient as simply pressing a single key." Built
-- from how such keys behave for a player; nothing of FAF's code was read.
--
-- A key does up to three things, in this order:
--   1. the BUILDING family on it (/moho64ui/reforged/hotbuild.lua), when the selection can build something of it
--      (engineers, commanders: place it; a building that upgrades into it: upgrade);
--   2. the UNIT family on it, when the selection can build something of it (factories: queue it, 5 with Shift);
--   3. its ORDER, the game's own key action (Reclaim, Stop, a camera key...), otherwise.
-- So a plain letter can be a build key and keep the order it always gave: the order only gives way while the
-- selection can build something of the key's family. A key with a family has its Shift twin as well (Shift and the
-- key: the same family, the twin's own order otherwise), so that Shift held while placing still works and a factory
-- queues 5.
--
-- The presets (the Options' "Hotkey Preset", the Key Bindings dialog's buttons; saved in the profile):
--   original  the game's own keys only, no hotbuild keys;
--   alt       Reforged (Alt), the keys of 2026-12-02 and the default: Alt and a letter, each only where that key is free;
--   single    Reforged (single key): plain letters; each order a builder may want whose key a family takes is also on
--             Alt and that letter, where the order always wins (Alt-E Reclaim, Alt-R Repair...).
--   hotbuild  Hotbuild (2026-12-10, a long-time player asked for the classic hotbuild keyboard): plain letters
--             as that layout's published keyboard picture has them, its families in hotbuild.lua (`group = 'layout'`):
--             with builders W factories, E intel, R shields, T missile defense, Y experimentals, S extractors, D mass
--             fabricators, F power, G templates, H engineering stations, X point defense, C anti-air, V torpedo
--             defense, B artillery, N missile launchers, M the upgrade; at a factory the keyboard's rows are the tech
--             levels (W..U tech 1, S..L tech 2, X..M tech 3). Its own orders (`orders`): Q Patrol, A Reclaim, Z
--             repeat build, Tab Pause, Esc Stop (StopOrEscape below); comma and period select the commander and the
--             engineers as the game's own keys always did. The letters' own orders as in Reforged (single key).
--             (The picture's "~ Special" key is not read: unbound here.)
-- The player's own keys: every family and every action can be put on any key (Bind, Unbind, Reset; the dialog is our
-- hook of /lua/ui/dialogs/keybindings.lua). Each preset keeps the player's changes apart: switching presets and back
-- finds them again. The game's own UserKeyMap holds the active preset's orders, as the game's key mapper reads it.
-- A Vanilla game (mode.lua) has none of this: the game's keys as they shipped (GetKeyMappings in our keymapper hook).

local Prefs = import('/lua/user/prefs.lua')
local HB = import('/moho64ui/reforged/hotbuild.lua')

PresetOrder = { 'original', 'alt', 'single', 'hotbuild' }

-- Normalized key names: "Ctrl-Shift-Alt-E" (the modifiers in that order; the game's files write them so)
function Normalize(key)
    if type(key) ~= 'string' or key == '' then return nil end
    local parts = {}
    for token in string.gfind(key, '[^-]+') do table.insert(parts, token) end
    local name = table.remove(parts)
    if not name then return nil end
    local ctrl, shift, alt = false, false, false
    for _, m in parts do
        local u = string.upper(m)
        if u == 'CTRL' then ctrl = true elseif u == 'SHIFT' then shift = true elseif u == 'ALT' then alt = true end
    end
    return (ctrl and 'Ctrl-' or '') .. (shift and 'Shift-' or '') .. (alt and 'Alt-' or '') .. name
end

local function HasShift(key) return string.find(key, 'Shift%-') ~= nil end
local function Unshift(key) return (string.gsub(key, 'Shift%-', '')) end
local function ShiftOf(key)
    if HasShift(key) then return key end
    if string.find(key, '^Ctrl%-') then return 'Ctrl-Shift-' .. string.sub(key, 6) end
    return 'Shift-' .. key
end

local function Copy(t)
    local out = {}
    for k, v in t or {} do out[k] = v end
    return out
end

-- The presets' families: key -> family action, by layer
Presets = {
    original = {
        name = 'Original',
        tip = "The game's own keys only: no hotbuild keys.",
        build = {}, unit = {},
    },
    alt = {
        name = 'Reforged (Alt)',
        tip = "Alt and a letter builds, as Reforged had it first: Alt-E an extractor, Alt-R power, Alt-F a land factory. The game's own keys stay as they are.",
        onlyFree = true,  -- (each only where the key is free in the player's map, as at first)
        build = {}, unit = {},
    },
    single = {
        name = 'Reforged (single key)',
        tip = "A plain letter builds while the selection can build something of its family: E an extractor, R power, F a land factory, and at a factory E an engineer, D a tank. Otherwise the letter gives its order as always. Alt and the letter always gives the order (Alt-E Reclaim, Alt-R Repair).",
        build = {
            E = 'reforged_hotbuild_extractor', R = 'reforged_hotbuild_power', C = 'reforged_hotbuild_storage',
            V = 'reforged_hotbuild_fabricator', F = 'reforged_hotbuild_land', G = 'reforged_hotbuild_air',
            H = 'reforged_hotbuild_naval', D = 'reforged_hotbuild_defense', T = 'reforged_hotbuild_antiair',
            N = 'reforged_hotbuild_torpedo', X = 'reforged_hotbuild_shield', J = 'reforged_hotbuild_intel',
            B = 'reforged_hotbuild_artillery', K = 'reforged_hotbuild_missile', I = 'reforged_hotbuild_experimental',
            U = 'reforged_hotbuild_upgrade',
        },
        unit = {
            E = 'reforged_hotbuild_engineer', D = 'reforged_hotunit_direct', T = 'reforged_hotunit_antiair',
            B = 'reforged_hotunit_artillery', N = 'reforged_hotunit_antinavy', X = 'reforged_hotunit_support',
            J = 'reforged_hotunit_scout', F = 'reforged_hotunit_transport',
        },
        alternates = true,  -- (the orders whose keys the families take, also on Alt and the letter)
    },
    hotbuild = {
        name = 'Hotbuild',
        tip = "The classic hotbuild keyboard. With engineers: W factory, E radar, R shield, T missile defense, Y experimental, S extractor, D fabricator, F power, G template, H engineering station, X point defense, C anti-air, V torpedo, B artillery, N missile launcher, M upgrade. At a factory the rows are the tech levels: W to U tech 1, S to L tech 2, X to M tech 3. Q Patrol, A Reclaim, Z Repeat build, Tab Pause, Esc Stop. Alt and a letter gives the letter's order.",
        build = {
            W = 'reforged_hb_factory', E = 'reforged_hb_intel', R = 'reforged_hb_shield', T = 'reforged_hb_antimissile',
            Y = 'reforged_hotbuild_experimental', S = 'reforged_hb_extractor', D = 'reforged_hb_fabricator',
            F = 'reforged_hb_power', G = 'reforged_hb_template', H = 'reforged_hb_station', X = 'reforged_hb_defense',
            C = 'reforged_hb_antiair', V = 'reforged_hb_torpedo', B = 'reforged_hb_artillery', N = 'reforged_hb_missile',
            M = 'reforged_hotbuild_upgrade',
        },
        unit = {
            W = 'reforged_hu_t1_engineer', E = 'reforged_hu_t1_scout', R = 'reforged_hu_t1_assault', T = 'reforged_hu_t1_tank',
            Y = 'reforged_hu_t1_antiair', U = 'reforged_hu_t1_artillery',
            S = 'reforged_hu_t2_engineer', D = 'reforged_hu_t2_bot', F = 'reforged_hu_t2_tank', G = 'reforged_hu_t2_amphibious',
            H = 'reforged_hu_t2_antiair', J = 'reforged_hu_t2_missile', K = 'reforged_hu_t2_shield', L = 'reforged_hu_t2_field',
            X = 'reforged_hu_t3_engineer', C = 'reforged_hu_t3_sniper', V = 'reforged_hu_t3_heavy', B = 'reforged_hu_t3_artillery',
            N = 'reforged_hu_t3_special', M = 'reforged_hu_t3_transport',
        },
        -- (its own order keys, in place of the game's there: Q was Zoom In, A Attack, Z Pause, Tab the next camera
        -- spot, Esc Escape alone)
        orders = {
            Esc = 'reforged_stop_or_escape', Tab = 'pause_unit', Q = 'patrol', ['Shift-Q'] = 'shift_patrol',
            A = 'reclaim', ['Shift-A'] = 'shift_reclaim', Z = 'reforged_repeat_build',
        },
        alternates = true,
    },
}
for _, f in HB.Families do
    if f.key then
        if f.kind == 'unit' then Presets.alt.unit[f.key] = f.action else Presets.alt.build[f.key] = f.action end
    end
end

-- The profile's record: which preset the game's UserKeyMap belongs to, and each preset's changes
local REC = 'ReforgedHotkeys'
local function Record()
    local r = Prefs.GetFromCurrentProfile(REC)
    if type(r) ~= 'table' then r = {} end
    if type(r.presets) ~= 'table' then r.presets = {} end
    return r
end
local function SaveRecord(r)
    Prefs.SetToCurrentProfile(REC, r)
end
local function Save()
    pcall(SavePreferences)
end

local active = nil   -- the preset in use (the Options' value)
local version = 0    -- (bumped by every change: the caches below)
local cache = {}     -- (Current's, with the debug keys and without)
-- Whether the engine's key map has the debug keys: as the last caller of keymapper's GetKeyMappings asked (the game's
-- lobby asks for them in a game with cheats on; the engine at its start does not), and in a game only with cheats on
local engineDebug = false

-- The player's changes of a preset go aside, and another's come back (the game's UserKeyMap is the active one's)
local function Stash(r, name)
    local p = r.presets[name] or {}
    p.orders = Prefs.GetFromCurrentProfile('UserKeyMap')
    p.debugOrders = Prefs.GetFromCurrentProfile('UserDebugKeyMap')
    p.seen = Prefs.GetFromCurrentProfile('UserKeyMapRemasterActions')
    r.presets[name] = p
end
local function Unstash(r, name)
    local p = r.presets[name] or {}
    Prefs.SetToCurrentProfile('UserKeyMap', p.orders)
    Prefs.SetToCurrentProfile('UserDebugKeyMap', p.debugOrders)
    Prefs.SetToCurrentProfile('UserKeyMapRemasterActions', p.seen)
    p.orders, p.debugOrders, p.seen = nil, nil, nil
    r.presets[name] = p
    r.current = name
end

-- The active preset's name (read again when the player's profile changes)
local profileName = false
function Preset()
    local ok, prof = pcall(Prefs.GetCurrentProfile)
    local nameNow = ok and type(prof) == 'table' and prof.Name or nil
    if nameNow ~= profileName then
        profileName, active, cache = nameNow, nil, {}
    end
    if not active then
        local okOpt, v = pcall(Prefs.GetOption, 'reforged_hotkeys')
        active = (okOpt and Presets[v]) and v or 'alt'
        local r = Record()
        -- (no record yet: the game's UserKeyMap, if any, is this preset's; nothing is written by reading)
        if r.current ~= nil and r.current ~= active then
            -- (the option changed without our `set`: the saved keys follow it)
            if Presets[r.current] then Stash(r, r.current) end
            Unstash(r, active)
            SaveRecord(r)
            Save()
        end
    end
    return active
end

local function WriteOption(name)
    local opts = Prefs.GetFromCurrentProfile('options')
    if type(opts) ~= 'table' then opts = {} end
    opts.reforged_hotkeys = name
    Prefs.SetToCurrentProfile('options', opts)
    -- (the Options dialog, if it is open, shows it too and keeps it: its OK would otherwise put the old one back)
    pcall(function()
        local OL = import('/lua/options/optionsLogic.lua')
        if OL.FindOptionItem('reforged_hotkeys') then OL.SetValue('reforged_hotkeys', name, true) end
    end)
    pcall(function()
        local set = import('/lua/ui/dialogs/options.lua').RemasterHookLocal('currentOptionsSet')
        if type(set) == 'table' then set.reforged_hotkeys = name end
    end)
end

local function Vanilla()
    return import('/moho64ui/reforged/mode.lua').Vanilla()
end

-- The orders the single-key preset's families take from their keys, also on Alt and the letter (the Shift twin's on
-- Shift, Alt and the letter): computed from the game's own key map, so each is the order that key gave there
local function Alternates(def, base)
    local out = {}
    if not def.alternates then return out end
    local function Put(key)
        local order = base[key]
        local altKey = Normalize('Alt-' .. key)
        if HasShift(key) then altKey = Normalize('Shift-Alt-' .. Unshift(key)) end
        if order and not out[altKey] then out[altKey] = order end
    end
    for _, layer in { def.build, def.unit } do
        for key in layer do
            Put(key)
            Put(ShiftOf(key))
        end
    end
    return out
end

-- The default order map of a preset: the game's own (and the program's own keys), with the preset's alternates where
-- their keys are free. (`gameDefault`: keymapper's GetDefaultKeyMap before ours; RemasterAddOwnKeys adds the own keys)
function DefaultOrders(name, includeDebugKeys)
    local KM = import('/lua/keymap/keymapper.lua')
    local map = KM.RemasterAddOwnKeys(KM.RemasterGameDefaultKeyMap(includeDebugKeys))
    local def = Presets[name] or Presets.alt
    -- [hotbuild layout] the preset's own order keys, in place of what the game had there
    for key, action in def.orders or {} do map[key] = action end
    local taken = {}
    for key in map do taken[Normalize(key)] = true end
    local base = {}
    for key, a in KM.RemasterGameDefaultKeyMap(false) do base[Normalize(key)] = a end
    for key, order in Alternates(def, base) do
        if not taken[key] then map[key] = order; taken[key] = true end
    end
    return map
end

-- a layer as the preset gives it: for Reforged (Alt) only where the order map leaves the key free
local function DefaultLayer(def, layer, orders)
    local out = {}
    local taken = {}
    if def.onlyFree then for key in orders do taken[key] = true end end
    for key, action in def[layer] or {} do
        local k = Normalize(key)
        if k and not taken[k] then out[k] = action end
    end
    return out
end

-- What the keys do now: { orders = { key -> action }, build = { key -> family }, unit = { key -> family }, vanilla }
-- (all keys normalized; made again after any change)
-- (`includeDebugKeys` nil: as the engine's key map has them)
function Current(includeDebugKeys)
    local name = Preset()
    local vanilla = Vanilla()
    local debug
    if includeDebugKeys == nil then debug = engineDebug else debug = includeDebugKeys and true or false end
    local c = cache[debug]
    if c and c.version == version and c.vanilla == vanilla and c.name == name then return c end
    local KM = import('/lua/keymap/keymapper.lua')
    local orders = {}
    local raw
    if vanilla then
        -- (the game as it shipped: its own key mapper's map, and the program's own keys; no preset, no family)
        raw = KM.RemasterAddOwnKeys(KM.RemasterGameUserKeyMap(debug) or KM.RemasterGameDefaultKeyMap(debug))
    else
        raw = KM.GetUserKeyMap(debug)
        if raw and debug and not Prefs.GetFromCurrentProfile('UserDebugKeyMap') then
            -- (a map of the player's own written without debug keys: the game's debug keys where free)
            local plain = KM.RemasterGameDefaultKeyMap(false)
            for key, action in KM.RemasterGameDefaultKeyMap(true) do
                if raw[key] == nil and not plain[key] then raw[key] = action end
            end
        end
        raw = raw or KM.GetDefaultKeyMap(debug)
    end
    for key, action in raw or {} do
        local k = Normalize(key)
        -- (a family never sits in the order map: a map saved with one has it in its layer instead)
        if k and type(action) == 'string' and not HB.Family(action) then orders[k] = action end
    end
    local build, unit = {}, {}
    if not vanilla then
        local def = Presets[name]
        local p = Record().presets[name] or {}
        build = p.build and Copy(p.build) or DefaultLayer(def, 'build', orders)
        unit = p.unit and Copy(p.unit) or DefaultLayer(def, 'unit', orders)
    end
    c = { version = version, vanilla = vanilla, debug = debug, name = name, orders = orders, build = build, unit = unit }
    cache[debug] = c
    return c
end

-- The keys as one map, as the game's scripts read it (keymapper's GetCurrentKeyMap: the order buttons' labels, the
-- tooltips' keys): each key with what it does for the selection now. A key with a family and an order shows the
-- family while the selection can build something of it (a builder's Reclaim button shows Alt-E in Reforged (single
-- key), whose E builds then), its order otherwise (a transport's Ferry button shows F); a key with a family only shows
-- the family.
function MergedMap(includeDebugKeys)
    local L = Current(includeDebugKeys)
    local map = {}
    for key, action in L.orders do map[key] = action end
    local sel = nil
    pcall(function() sel = GetSelectedUnits() end)
    local active = sel and sel[1] and HB.Active()
    local can = nil  -- (what the selection can build, asked once)
    local function Builds(action)
        local f = HB.Family(action)
        if not f or not active then return false end
        if f.kind == 'upgrade' or f.kind == 'template' then return HB.CanBuild(f, sel) end
        if not can then
            can = {}
            local ok, buildable = pcall(function() local _, _, b = GetUnitCommandData(sel); return b end)
            for _, id in (ok and buildable and EntityCategoryGetUnitList(buildable)) or {} do table.insert(can, id) end
        end
        return HB.CanBuild(f, sel, can)
    end
    local keys = {}
    for key in L.build do keys[key] = true end
    for key in L.unit do keys[key] = true end
    for key in keys do
        local b, u = L.build[key], L.unit[key]
        if b and Builds(b) then map[key] = b
        elseif u and Builds(u) then map[key] = u
        elseif not L.orders[key] then map[key] = b or u end
    end
    return map
end

-- The table the engine's key map is made of (keymapper's GetKeyMappings): key -> { action = console command, keyRepeat }
function EngineTable(includeDebugKeys)
    if includeDebugKeys ~= nil then engineDebug = includeDebugKeys and true or false end
    local KM = import('/lua/keymap/keymapper.lua')
    local L = Current(engineDebug)
    local actions = KM.GetKeyActions(engineDebug)
    local out = {}
    for key, action in L.orders do
        out[key] = actions[action]
        if out[key] == nil then WARN("Key action not found " .. action .. " for key " .. key) end
    end
    local function Dispatch(key)
        local order = L.orders[key]
        out[key] = {
            action = 'UI_Lua import("/moho64ui/reforged/hotkeys.lua").Key("' .. key .. '")',
            keyRepeat = order and actions[order] and actions[order].keyRepeat or nil,
        }
    end
    for _, layer in { L.build, L.unit } do
        for key in layer do
            Dispatch(key)
            Dispatch(ShiftOf(key))
        end
    end
    return out
end

-- The engine's key map made again from the keys as they are now
function ApplyToEngine()
    -- (in a game: the debug keys only with cheats on)
    pcall(function()
        local info = SessionGetScenarioInfo()
        if engineDebug and info and info.Options and info.Options.CheatsEnabled ~= 'true' then engineDebug = false end
    end)
    local ok, why = pcall(function()
        local t = import('/lua/keymap/keymapper.lua').GetKeyMappings(engineDebug)
        IN_ClearKeyMap()
        IN_AddKeyMapTable(t)
    end)
    if not ok then WARN("Reforged hotkeys: the key map: " .. tostring(why)) end
end

-- [cheats] (2026-12-10) At a game's start: the game's debug keys (Alt-F2 its create-unit dialog, Alt-T teleport,
-- Ctrl-Alt-B resources...) exactly when the game has cheats on. The game's own lobby maps them at its launch
-- (lua/ui/lobby/lobby.lua: GetKeyMappings(CheatsEnabled == 'true')); a game the launcher starts has no lobby, so its
-- keys stayed the program's start's, without them (a player: "I just wanted to spawn some experimental units for
-- footage, but I can't"). Not in a replay. A game without cheats always has its map made again without them: a lobby
-- may have mapped them from its own options, which the game refused (an online game never has cheats: the engine's
-- RefuseOnlineCheats, game_session.cpp), and a Vanilla game's map is the game's own, not made through EngineTable.
function GameStart()
    local want = false
    pcall(function()
        local info = SessionGetScenarioInfo()
        want = (not SessionIsReplay()) and info and info.Options and info.Options.CheatsEnabled == 'true' or false
    end)
    want = want and true or false
    if want ~= engineDebug or not want then
        engineDebug = want
        cache = {}
        ApplyToEngine()
    end
end

-- After any change: the cache, the engine's map, and the build icons' labels at once
function Changed()
    version = version + 1
    cache = {}
    ApplyToEngine()
    pcall(function()
        local C = import('/lua/ui/game/construction.lua')
        if C.controls and C.controls.choices and not C.controls.choices:IsHidden() then C.controls.choices:CalcVisible() end
    end)
end

-- The preset chosen (the Options' set, the Key Bindings dialog). At the program's start only noted.
function SetPreset(name, startup)
    if not Presets[name] then return false end
    local old = Preset()
    if name == old then return true end
    local r = Record()
    if Presets[old] then Stash(r, old) end
    Unstash(r, name)
    SaveRecord(r)
    active = name
    if not startup then WriteOption(name) end
    Save()
    Changed()
    return true
end

-- the layer an action is bound in: 'build', 'unit' or 'orders'
function LayerOf(action)
    local f = HB.Family(action)
    if not f then return 'orders' end
    return f.kind == 'unit' and 'unit' or 'build'
end

-- the keys an action is on now, shortest first
function KeysOf(action)
    local L = Current()
    local out = {}
    for key, a in L[LayerOf(action)] do
        if a == action then table.insert(out, key) end
    end
    table.sort(out, function(a, b)
        if string.len(a) ~= string.len(b) then return string.len(a) < string.len(b) end
        return a < b
    end)
    return out
end

-- an action's name, as the Key Bindings dialog shows it
function Describe(action)
    local ok, d = pcall(function() return import('/lua/keymap/keydescriptions.lua').keyDescriptions[action] end)
    if ok and d then return LOC(d) end
    return tostring(action)
end

-- the shift_ twin of one of the game's orders (Reclaim's shift_reclaim), kept beside it
local function TwinOf(action)
    if string.sub(action, 1, 6) == 'shift_' then return nil end
    local ok, actions = pcall(function() return import('/lua/keymap/keymapper.lua').GetKeyActions() end)
    local twin = 'shift_' .. action
    if ok and actions and actions[twin] then return twin end
    return nil
end

-- an action's name in a sentence: a family's own name ("Mass extractor"), an order's description
local function Name(action)
    local f = HB.Family(action)
    if f and f.name then return f.name end
    return Describe(action)
end

-- What putting an action on a key would change, as lines for the player (none: the key is free)
function Conflicts(action, key)
    key = Normalize(key)
    local out = {}
    if not key then return out end
    local L = Current()
    local layer = LayerOf(action)
    local Describe = Name
    local desc = Describe(action)
    local order = L.orders[key]
    if layer == 'orders' then
        if order and order ~= action then
            table.insert(out, key .. " gives " .. Describe(order) .. " now: it will give " .. desc .. " instead.")
        end
        local fam = L.build[key] or L.unit[key]
        if fam then
            table.insert(out, key .. " builds " .. Describe(fam) .. " while the selection can build one; " .. desc .. " will be what it gives otherwise.")
        end
    else
        local other = L[layer][key]
        if other and other ~= action then
            table.insert(out, key .. " builds " .. Describe(other) .. " now: it will build " .. desc .. " instead.")
        end
        if order then
            table.insert(out, key .. " gives " .. Describe(order) .. ": it still will, whenever the selection cannot build " .. desc .. ".")
        end
    end
    return out
end

-- the order map written as the player's own (the game's UserKeyMap), with the program's own actions noted as seen
local function WriteOrders(map)
    Prefs.SetToCurrentProfile('UserKeyMap', map)
    pcall(function() import('/lua/keymap/keymapper.lua').RemasterNoteSeenNow() end)
end

local function WriteLayer(layer, t)
    local r = Record()
    local name = Preset()
    r.presets[name] = r.presets[name] or {}
    r.presets[name][layer] = t
    SaveRecord(r)
end

-- An action put on a key (its earlier keys let go; one of the game's orders takes its Shift twin along: Reclaim on G
-- puts shift_reclaim on Shift-G). Returns true when done.
function Bind(action, key)
    key = Normalize(key)
    if not key or not action or Vanilla() then return false end
    local layer = LayerOf(action)
    local L = Current(false)
    if layer == 'orders' then
        local map = Copy(L.orders)
        local twin = (not HasShift(key)) and TwinOf(action) or nil
        for k, a in L.orders do
            if a == action or (twin and a == twin) then map[k] = nil end
        end
        map[key] = action
        if twin then map[ShiftOf(key)] = twin end
        WriteOrders(map)
    else
        local t = Copy(L[layer])
        for k, a in L[layer] do if a == action then t[k] = nil end end
        t[key] = action
        WriteLayer(layer, t)
    end
    Save()
    Changed()
    return true
end

-- An action taken off every key (an order's Shift twin too)
function Unbind(action)
    if not action or Vanilla() then return false end
    local layer = LayerOf(action)
    local L = Current(false)
    if layer == 'orders' then
        local map = Copy(L.orders)
        local twin = TwinOf(action)
        for k, a in L.orders do
            if a == action or (twin and a == twin) then map[k] = nil end
        end
        WriteOrders(map)
    else
        local t = Copy(L[layer])
        for k, a in L[layer] do if a == action then t[k] = nil end end
        WriteLayer(layer, t)
    end
    Save()
    Changed()
    return true
end

-- The active preset's keys as it gives them (the player's changes to it gone)
function Reset()
    local r = Record()
    local name = Preset()
    r.presets[name] = nil
    SaveRecord(r)
    Prefs.SetToCurrentProfile('UserKeyMap', nil)
    Prefs.SetToCurrentProfile('UserDebugKeyMap', nil)
    Prefs.SetToCurrentProfile('UserKeyMapRemasterActions', nil)
    Save()
    Changed()
end

-- (for the tests) what the last key press did: { key, did = 'build' | 'unit' | 'order' | 'refused' | 'held', action }
Last = {}

-- A key held down repeats only its order (a family's key held does not place again and again: the camera's zoom
-- keys repeat, a family on one does not)
local held = nil
local function Hold(key)
    local name = string.gsub(key, '^.*%-', '')
    if string.len(name) ~= 1 then return end
    local code = string.byte(string.upper(name))
    held = { key = key, code = code }
    local mine = held
    ForkThread(function()
        while held == mine do
            local ok, down = pcall(IsKeyDown, code)
            if not (ok and down) then break end
            WaitSeconds(0.05)
        end
        if held == mine then held = nil end
    end)
end

-- A key with a family pressed (the engine's key map runs this for it: EngineTable)
function Key(key)
    key = Normalize(key)
    if not key then return end
    local L = Current()
    local shift = HasShift(key)
    local base = shift and Unshift(key) or key
    local b = L.build[key] or (shift and L.build[base]) or nil
    local u = L.unit[key] or (shift and L.unit[base]) or nil
    local order = L.orders[key]
    if held and held.key == key then
        Last = { key = key, did = 'held' }
        return
    end
    if (b or u) and HB.Active() then
        local selection = GetSelectedUnits()
        if selection and selection[1] then
            for _, fam in { b, u } do
                if fam and HB.Try(fam, selection, shift) then
                    Last = { key = key, did = (fam == b) and 'build' or 'unit', action = fam }
                    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
                    if order and actions[order] and actions[order].keyRepeat then Hold(key) end
                    return
                end
            end
        end
    end
    if order then
        Last = { key = key, did = 'order', action = order }
        local a = import('/lua/keymap/keymapper.lua').GetKeyActions()[order]
        if a and a.action then ConExecute(a.action) end
        return
    end
    Last = { key = key, did = 'refused', action = b or u }
    if HB.Active() then
        HB.State.presses = HB.State.presses + 1
        HB.State.family, HB.State.built = b or u, nil
        HB.Refuse()
    end
end

-- "Ctrl-Shift-E" -> "C+S+E", short enough for an icon's corner
function Short(key)
    local parts = {}
    for token in string.gfind(key, '[^-]+') do table.insert(parts, token) end
    local last = table.remove(parts) or ''
    local text = last
    if string.len(last) > 1 then
        local ok, name = pcall(function() return import('/lua/ui/dialogs/keybindings.lua').formatkeyname(last) end)
        if ok and name and name ~= '' then text = name end
        if string.len(text) > 5 then text = string.sub(text, 1, 5) end
    end
    local short = { Ctrl = 'C', Shift = 'S', Alt = 'A' }
    for i = table.getn(parts), 1, -1 do text = (short[parts[i]] or parts[i]) .. '+' .. text end
    return text
end

-- The key a build icon shows: the shortest key of the first family holding the blueprint (buildings, then units)
-- ([hotbuild layout] a family that never upgrades does not label an upgrade of the selection; such an upgrade's icon
-- shows the upgrade family's key, when no other family's key starts it)
function LabelFor(id)
    if not id or not HB.Active() then return nil end
    local L = Current()
    local upgrade = nil
    local function IsUpgrade()
        if upgrade == nil then
            upgrade = false
            pcall(function() upgrade = HB.IsUpgrade(id, GetSelectedUnits()) and true or false end)
        end
        return upgrade
    end
    local function Better(key, best)
        return not best or string.len(key) < string.len(best) or (string.len(key) == string.len(best) and key < best)
    end
    for _, layer in { L.build, L.unit } do
        local best
        for key, action in layer do
            local f = HB.Family(action)
            if f and f.kind ~= 'upgrade' and f.kind ~= 'template' and HB.Holds(f, id) and not (f.noUpgrade and IsUpgrade())
                and Better(key, best) then
                best = key
            end
        end
        if best then return Short(best) end
    end
    if IsUpgrade() then
        local best
        for key, action in L.build do
            local f = HB.Family(action)
            if f and f.kind == 'upgrade' and Better(key, best) then best = key end
        end
        if best then return Short(best) end
    end
    return nil
end

-- [hotbuild layout] Esc in the Hotbuild preset: Stop for the selected units (the units keep their selection);
-- what Escape always did otherwise: a dialog's own Escape (one that gave uimain a handler), the end of a placing or
-- of an order's cursor, nothing selected, an observer, a replay.
function StopOrEscape()
    local placing, handler = false, false
    pcall(function()
        local m = import('/lua/ui/game/commandmode.lua').GetCommandMode()
        placing = m ~= nil and m[1] ~= false and m[1] ~= nil
    end)
    pcall(function() handler = import('/lua/ui/uimain.lua').ReforgedEscapeHandlerSet() end)
    local sel = GetSelectedUnits()
    if not placing and not handler and sel and sel[1] and HB.Active() then
        Last = { key = 'Esc', did = 'order', action = 'stop' }
        IssueCommand("Stop")
        return
    end
    Last = { key = 'Esc', did = 'order', action = 'escape' }
    import('/lua/ui/uimain.lua').EscapeHandler()
end

-- [hotbuild layout] Z in the Hotbuild preset: the selected factories' repeat build ("loop"), on for all of
-- them when any is off, off otherwise, as the build panel's repeat box sets it (and that box shows it at once)
RepeatState = nil  -- (for the tests: what the last press set)
function ToggleRepeat()
    local factories = {}
    for _, u in GetSelectedUnits() or {} do
        if u and not u:IsDead() and u:IsInCategory('FACTORY') then table.insert(factories, u) end
    end
    if not factories[1] then
        Last = { key = 'Z', did = 'refused', action = 'reforged_repeat_build' }
        return
    end
    local on = false
    for _, u in factories do
        if not u:IsRepeatQueue() then on = true end
    end
    for _, u in factories do u:ProcessInfo('SetRepeatQueue', on and 'true' or 'false') end
    RepeatState = on
    Last = { key = 'Z', did = 'order', action = 'reforged_repeat_build' }
    pcall(function()
        local C = import('/lua/ui/game/construction.lua')
        if C.controls and C.controls.constructionTab and C.controls.constructionTab:IsChecked() and C.controls.extraBtn1 then
            C.controls.extraBtn1:SetCheck(on, true)
        end
    end)
end
