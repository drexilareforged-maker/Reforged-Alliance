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
--   community ([Q3-keys] 2026-12-11) the game's own keys as the community's long-running version of the game revised
--             them, no hotbuild keys: Alt-R the reclaim labels, G and Shift-G spread the selection's orders, Tab and
--             Shift-Tab cycle the templates for what is under the mouse (Ctrl-Tab then free), Alt-Period the nearest
--             idle tech 1 engineer, Ctrl-Alt-F1 the notification settings, Shift-F9 quick load, F12 the objectives;
--             each key only once the game has its action (PresetKeys below), until then what the game's keys give;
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
--             (The picture's "~ Special" key is not read: unbound here.) ([Q3-keys] 2026-12-11) the rest of the
--             community's hotbuild preset where the game has the action: Ctrl-D land units and Ctrl-Shift-D the
--             nearest land factory (in place of Ctrl-L and Ctrl-Shift-L), Ctrl-Alt-R the reclaim labels, Shift-Z
--             spread orders, Ctrl-Shift-K self-destruct at once, Shift-Esc soft stop, Ctrl-Q fighters, F9 network
--             statistics, and the community preset's Alt-Period, Ctrl-Alt-F1, Shift-F9 and F12.
--   alternative ([Q3-ui2] 2026-12-11) Alternative hotbuild, the community's alternative hotbuild preset as a whole:
--             with builders Z factory, V radar, B sonar, J stealth, H shield, U missile defense, N experimental, X
--             extractor and fabricator, C power, A template, M engineering station, G point defense (with buildings
--             selected: their upgrade), D anti-air, F torpedo, S artillery, Y missile launcher; at a factory each letter
--             a role, the highest tier first (Z engineers, V scouts, X tanks and bombers and the line ships, C bots and
--             gunships, D anti-air, F submarines and torpedo bombers...). Its orders: W Move, R Attack, Q Reclaim, T
--             Repair, E Overcharge, Alt-W Patrol, Alt-Q Capture, Alt-R spread orders, Esc Stop, Shift-Esc soft stop, Tab
--             Pause, Tilde repeat build, Ctrl-K destroy at once (once the game has it), Ctrl-D land units, Ctrl-Q
--             fighters, Shift-Tab and Ctrl-Tab the camera spots. The game's orders it has on no key are off their keys
--             (Assist, Ferry, Dive, Transport, Tactical and Nuke launch, Build Mode, the zoom keys, Reset and Follow
--             camera, the nearest factory, Make template, Health bars): a letter with nothing to build then refuses.
-- The player's own keys: every family and every action can be put on any key (Bind, Unbind, Reset; the dialog is our
-- hook of /lua/ui/dialogs/keybindings.lua). Each preset keeps the player's changes apart: switching presets and back
-- finds them again. The game's own UserKeyMap holds the active preset's orders, as the game's key mapper reads it.
-- A Vanilla game (mode.lua) has none of this: the game's keys as they shipped (GetKeyMappings in our keymapper hook).

--
-- (TODO 256, 2026-12-29; players press G or Shift-G for it) Distribute orders is on G and Shift-G in every preset, under the
-- family where G is a build key (the single-key preset has it on Alt-G too, as its other orders); WASD has Attack on G: Shift-Z
-- there. A saved map of the player's own gets it as well (Landed), unless G is his (an order's or a build key's) or he gave the action a key himself. A key the
-- game's own map has (only a mod puts one there) stays the mod's (PresetKeys).

local Prefs = import('/lua/user/prefs.lua')
local HB = import('/moho64ui/reforged/hotbuild.lua')

PresetOrder = { 'original', 'community', 'alt', 'single', 'hotbuild', 'alternative', 'wasd' }

-- (TODO 256) Actions whose Shift twin does exactly the same: one line in Key Bindings (the twin's keys beside its own),
-- bound and taken off together. action -> twin
Same = {
    reforged_distribute_orders = 'reforged_distribute_orders_shift',
    reforged_distribute_hovered = 'shift_reforged_distribute_hovered',
    reforged_copy_orders = 'shift_reforged_copy_orders',
    reforged_distribute_assisters = 'shift_reforged_distribute_assisters',
}
function IsSameTwin(action)
    for _, twin in Same do if twin == action then return true end end
    return false
end
local function Distributes(action)
    return action == 'reforged_distribute_orders' or action == Same.reforged_distribute_orders
end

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
local function HasAlt(key) return string.find(key, 'Alt%-') ~= nil end
-- ([Q3-ui2] a family key's Alt companion: Alt and the key, the family's previous choice; Key below)
local function AltOf(key)
    if HasAlt(key) or HasShift(key) then return nil end
    return Normalize('Alt-' .. key)
end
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
        tip = "The game's own keys, no hotbuild keys. G distributes orders.",
        build = {}, unit = {},
        orders = { G = 'reforged_distribute_orders', ['Shift-G'] = 'reforged_distribute_orders_shift' },
    },
    -- ([Q3-keys] 2026-12-11) the community's default keys: see the top of this file. `orders`: each only while the game
    -- has its action (PresetKeys); `unbind`: keys left without an order once the action named beside them is there.
    community = {
        name = 'Community',
        tip = "The game's own keys as the community version of the game revised them, without hotbuild keys: Alt-R reclaim labels, G spread the selection's orders, Tab templates for what is under the mouse, Alt-Period the nearest idle tech 1 engineer, F12 objectives. A key whose feature the game does not have yet keeps the game's own order.",
        build = {}, unit = {},
        orders = {
            ['Alt-R'] = 'reforged_reclaim_labels',
            G = 'reforged_distribute_orders', ['Shift-G'] = 'reforged_distribute_orders_shift',
            Tab = 'reforged_cycle_templates', ['Shift-Tab'] = 'reforged_context_template_previous',
            ['Alt-Period'] = 'reforged_select_idle_t1_engineer',
            ['Ctrl-Alt-F1'] = 'reforged_notify_settings',
            ['Shift-F9'] = 'reforged_quick_load',
            F12 = 'reforged_objectives',
        },
        later = {},  -- (TODO 256: this preset had distribute orders on G before; none of its keys is new)
        unbind = { ['Ctrl-Tab'] = 'reforged_cycle_templates' },
    },
    alt = {
        name = 'Reforged (Alt)',
        tip = "Alt and a letter builds, as Reforged had it first: Alt-E an extractor, Alt-R power, Alt-F a land factory. The game's own keys stay as they are.",
        onlyFree = true,  -- (each only where the key is free in the player's map, as at first)
        build = {}, unit = {},
        orders = { G = 'reforged_distribute_orders', ['Shift-G'] = 'reforged_distribute_orders_shift' },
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
        orders = {
            G = 'reforged_distribute_orders', ['Shift-G'] = 'reforged_distribute_orders_shift',
            ['Alt-G'] = 'reforged_distribute_orders', ['Shift-Alt-G'] = 'reforged_distribute_orders_shift',
        },
    },
    hotbuild = {
        name = 'Hotbuild',
        tip = "The classic hotbuild keyboard. With engineers: W factory, E radar, R shield, T missile defense, Y experimental, S extractor, D fabricator, F power, G template, H engineering station, X point defense, C anti-air, V torpedo, B artillery, N missile launcher, M upgrade. At a factory the rows are the tech levels: W to U tech 1, S to L tech 2, X to M tech 3. Q Patrol, A Reclaim, Z Repeat build, Tab Pause, Esc Stop, Ctrl-D land units, Ctrl-Alt-R reclaim labels. Alt and a letter gives the letter's order.",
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
            -- ([Q3-keys] 2026-12-11) the community's hotbuild preset's other keys, each only while the game has its
            -- action (PresetKeys)
            ['Ctrl-D'] = 'select_land', ['Ctrl-Shift-D'] = 'select_nearest_land_factory',
            ['Ctrl-Alt-R'] = 'reforged_reclaim_labels', ['Shift-Z'] = 'reforged_distribute_orders_shift',
            ['Ctrl-Shift-K'] = 'reforged_self_destruct_instant', ['Shift-Esc'] = 'reforged_soft_stop',
            ['Ctrl-Q'] = 'reforged_select_fighters', F9 = 'reforged_network_stats',
            ['Alt-Period'] = 'reforged_select_idle_t1_engineer', ['Ctrl-Alt-F1'] = 'reforged_notify_settings',
            ['Shift-F9'] = 'reforged_quick_load', F12 = 'reforged_objectives',
            G = 'reforged_distribute_orders', ['Shift-G'] = 'reforged_distribute_orders_shift',
        },
        later = { G = true, ['Shift-G'] = true },  -- (TODO 256: keys added to an action the preset had on another key; Landed)
        -- ([Q3-keys] land units and the nearest land factory moved to Ctrl-D and Ctrl-Shift-D)
        unbind = { ['Ctrl-L'] = true, ['Ctrl-Shift-L'] = true },
        alternates = true,
    },
    -- ([Q3-ui2] 2026-12-11) the community's alternative hotbuild preset: see the top of this file
    alternative = {
        name = 'Alternative hotbuild',
        tip = "The community's alternative hotbuild keyboard. With engineers: Z factory, V radar, B sonar, J stealth, H shield, U missile defense, N experimental, X extractor and fabricator, C power, A template, M engineering station, G point defense (buildings selected: their upgrade), D anti-air, F torpedo, S artillery, Y missile launcher. At a factory each letter is a role, the highest tier first. W Move, R Attack, Q Reclaim, T Repair, E Overcharge, Alt-W Patrol, Alt-Q Capture, Esc Stop, Tab Pause, Tilde Repeat build.",
        build = {
            Z = 'reforged_hb_factory', V = 'reforged_ha_radar', B = 'reforged_ha_sonar', J = 'reforged_ha_stealth',
            H = 'reforged_ha_shield', U = 'reforged_hb_antimissile', N = 'reforged_hotbuild_experimental',
            X = 'reforged_ha_mass', C = 'reforged_hb_power', A = 'reforged_hb_template', M = 'reforged_hb_station',
            G = 'reforged_ha_defense', D = 'reforged_hb_antiair', F = 'reforged_hb_torpedo', S = 'reforged_hb_artillery',
            Y = 'reforged_hb_missile',
        },
        unit = {
            Z = 'reforged_hau_builders', V = 'reforged_hau_scouts', B = 'reforged_hau_hover', J = 'reforged_hau_stealth',
            H = 'reforged_hau_shields', N = 'reforged_hau_bomb', X = 'reforged_hau_main', C = 'reforged_hau_bots',
            M = 'reforged_hau_field', D = 'reforged_hau_antiair', F = 'reforged_hau_navy', S = 'reforged_hau_artillery',
            Y = 'reforged_hau_missiles', A = 'reforged_hau_templates',
        },
        orders = {
            W = 'move', ['Shift-W'] = 'shift_move', R = 'attack', ['Shift-R'] = 'shift_attack',
            Q = 'reclaim', ['Shift-Q'] = 'shift_reclaim', T = 'repair', ['Shift-T'] = 'shift_repair',
            E = 'overcharge', ['Shift-E'] = 'shift_overcharge',
            ['Alt-W'] = 'patrol', ['Shift-Alt-W'] = 'shift_patrol', ['Alt-Q'] = 'capture', ['Shift-Alt-Q'] = 'shift_capture',
            ['Alt-R'] = 'reforged_distribute_orders', ['Shift-Alt-R'] = 'reforged_distribute_orders_shift',
            Esc = 'reforged_stop_or_escape', ['Shift-Esc'] = 'reforged_soft_stop', Tab = 'pause_unit',
            Tilde = 'reforged_repeat_build', ['Ctrl-K'] = 'reforged_self_destruct_instant',
            ['Ctrl-D'] = 'select_land', ['Ctrl-Shift-D'] = 'select_nearest_land_factory',
            ['Ctrl-Q'] = 'reforged_select_fighters', F9 = 'reforged_network_stats',
            ['Alt-Period'] = 'reforged_select_idle_t1_engineer', ['Ctrl-Alt-F1'] = 'reforged_notify_settings',
            ['Shift-F9'] = 'reforged_quick_load', F12 = 'reforged_objectives',
            G = 'reforged_distribute_orders', ['Shift-G'] = 'reforged_distribute_orders_shift',
        },
        later = { G = true, ['Shift-G'] = true },  -- (TODO 256, as in Hotbuild)
        -- (the game's orders this preset has on no key, and the keys it moved away)
        unbind = {
            A = true, ['Shift-A'] = true, C = true, ['Shift-C'] = true, S = true, ['Shift-S'] = true,
            D = true, ['Shift-D'] = true, F = true, ['Shift-F'] = true, I = true, ['Shift-I'] = true,
            U = true, ['Shift-U'] = true, L = true, ['Shift-L'] = true, O = true, ['Shift-O'] = true,
            M = true, ['Shift-M'] = true, N = true, ['Shift-N'] = true, P = true, ['Shift-P'] = true,
            B = true, Z = true, H = true, V = true, ['Alt-L'] = true,
            ['Ctrl-L'] = true, ['Ctrl-Shift-L'] = true,
        },
    },
}
for _, f in HB.Families do
    if f.key then
        if f.kind == 'unit' then Presets.alt.unit[f.key] = f.action else Presets.alt.build[f.key] = f.action end
    end
end
-- [wishes2, PR-69] (2026-12-19) WASD camera: Reforged (Alt) with the camera on W, A, S and D (the key actions Move Camera Up,
-- Left, Down and Right, which move the view while the key is held, as the arrow keys do, which keep working). The game's own
-- orders on those four keys, and their Shift twins, move to the keys the game leaves free: Attack to G, Stop to X, Dive to K,
-- and Zoom Out (W) to J (Zoom In stays on Q); the Shift twins of W, A, S and D are left free. The tip says so, and Key
-- Bindings shows the orders on their new keys. Any key can still be changed by the player. The hotbuild keys are Reforged (Alt)'s
-- (Alt and a letter, each only where that key is free).
Presets.wasd = {
    name = 'WASD camera',
    tip = "W A S D move the camera. Their orders moved: Attack to G, Stop to X, Dive to K, Zoom Out to J (and their Shift twins). Shift-Z distributes orders. Otherwise Reforged (Alt).",
    onlyFree = true,
    build = Copy(Presets.alt.build), unit = Copy(Presets.alt.unit),
    orders = {
        W = 'reforged_camera_move_up', A = 'reforged_camera_move_left', S = 'reforged_camera_move_down', D = 'reforged_camera_move_right',
        G = 'attack', ['Shift-G'] = 'shift_attack', X = 'stop', ['Shift-X'] = 'shift_stop',
        K = 'dive', ['Shift-K'] = 'shift_dive', J = 'zoom_out', ['Shift-J'] = 'zoom_out_fast',
        ['Shift-Z'] = 'reforged_distribute_orders',  -- (TODO 256: G is Attack here)
    },
    unbind = { ['Shift-W'] = true, ['Shift-A'] = true, ['Shift-S'] = true, ['Shift-D'] = true },
}
-- [cmd] (2026-12-11, task AQ item 3) Self-Destruct at Once on Ctrl-Shift-K in the Hotbuild preset, as that layout has
-- it (free in the game's own keys; Ctrl-K stays the countdown). The other presets leave it unbound: Key Bindings puts
-- it on any key.
Presets.hotbuild.orders['Ctrl-Shift-K'] = 'reforged_self_destruct_instant'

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

-- (TODO 256) The keys with a build key of the player's own (not the preset's) from before distribute orders came onto them:
-- he set that key to do nothing else, so distribute stays off it, and off its Shift twin, which builds too. Noted
-- (`yielded`) when his build keys are next written: one bound from then on was asked about, and keeps the order below it.
local function Yielded(name)
    local def, p = Presets[name], Record().presets[name] or {}
    local out = {}
    local function His(layer, k)
        local own = p[layer] and p[layer][k]
        if not own then return false end
        for key, a in def[layer] or {} do
            if a == own and Normalize(key) == k then return false end
        end
        return true
    end
    for key, action in def.orders or {} do
        local k = Normalize(key)
        if k and Distributes(action) and not (p.yielded and not p.yielded[k]) then
            for _, layer in { 'build', 'unit' } do
                if His(layer, k) or (HasShift(k) and His(layer, Unshift(k))) then out[k] = true end
            end
        end
    end
    return out
end

-- ([Q3-keys] 2026-12-11) A preset's own order keys (`orders`: in place of what the game has on them) and the keys it
-- leaves free (`unbind`: true always, or an action's name: once the game has that action), as they are now: each order
-- only while the game has its action. So the key actions other work adds come onto their keys by their names when they
-- land, and until then such a key keeps what the game's own keys give there. Returns key -> action, key -> true.
function PresetKeys(name, includeDebugKeys, actions)
    local def = Presets[name]
    local put, off = {}, {}
    if not def then return put, off end
    local KM = import('/lua/keymap/keymapper.lua')
    actions = actions or KM.GetKeyActions(includeDebugKeys)
    for key, action in def.orders or {} do
        local k = Normalize(key)
        if k and actions[action] then put[k] = action end
    end
    -- (TODO 256) The keys distribute orders came onto are only those nobody has: not one of the game's own map (a mod's; nor
    -- the Alt twin such an order gets), not one with a build key the player put there before (Yielded)
    local base, yielded = {}, Yielded(name)
    for key, a in KM.RemasterGameDefaultKeyMap(includeDebugKeys) do
        local k = Normalize(key)
        if k then base[k] = a end
    end
    local alternates = Alternates(def, base)
    for key, action in def.orders or {} do
        local k = Normalize(key)
        if k and put[k] and Distributes(action) and (not def.later or def.later[k]) and (base[k] or alternates[k] or yielded[k]) then
            put[k] = nil
        end
    end
    for key, when in def.unbind or {} do
        local k = Normalize(key)
        if k and not put[k] and (when == true or actions[when]) then off[k] = true end
    end
    return put, off
end

-- (a key taken out of a map whatever order its modifiers are written in)
local function Clear(map, k)
    for key in map do
        if Normalize(key) == k then map[key] = nil end
    end
end

-- The default order map of a preset: the game's own (and the program's own keys), with the preset's alternates where
-- their keys are free. (`gameDefault`: keymapper's GetDefaultKeyMap before ours; RemasterAddOwnKeys adds the own keys)
function DefaultOrders(name, includeDebugKeys, actions)
    local KM = import('/lua/keymap/keymapper.lua')
    local map = KM.RemasterAddOwnKeys(KM.RemasterGameDefaultKeyMap(includeDebugKeys))
    local def = Presets[name] or Presets.alt
    -- [hotbuild layout] the preset's own order keys, in place of what the game had there ([Q3-keys] each while the
    -- game has its action; and the keys the preset leaves free)
    local put, off = PresetKeys(Presets[name] and name or 'alt', includeDebugKeys, actions)
    for k in off do Clear(map, k) end
    for k, action in put do
        Clear(map, k)
        map[k] = action
    end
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

-- ([Q3-keys] 2026-12-11) A map of the player's own (written once they changed a key of this preset) with the preset's
-- keys whose actions came into the game after it was written (PresetKeys; NoteSeenOrders notes those it was written
-- with): each on its key where the player left that key as the game gives it, unless the action is on a key already;
-- and a key the preset leaves free once an action comes in, where the player left it as the game gives it.
local function Landed(name, raw, debug)
    local def = Presets[name]
    if not (def and (def.orders or def.unbind)) then return raw end
    local KM = import('/lua/keymap/keymapper.lua')
    local actions = KM.GetKeyActions(debug)
    local put = PresetKeys(name, debug, actions)
    local seen = {}
    for _, a in (Record().presets[name] or {}).seenOrders or {} do seen[a] = true end
    raw = Copy(raw)  -- (never the profile's own table)
    local game, have, bound = {}, {}, {}
    for key, a in KM.RemasterAddOwnKeys(KM.RemasterGameDefaultKeyMap(debug)) do
        local k = Normalize(key)
        if k then game[k] = a end
    end
    for key, a in raw do
        local k = Normalize(key)
        if k then have[k] = a; bound[a] = true end
    end
    -- (TODO 256) Distribute orders comes onto two keys, and in some presets onto new ones beside the key it had (`later`): onto
    -- each that is free, unless the player has it on a key of his own or took it off the preset's
    local later, seenLater, chosen = def.later or {}, {}, false
    for _, k in (Record().presets[name] or {}).seenLater or {} do seenLater[k] = true end
    for k, a in have do
        if Distributes(a) and put[k] ~= a then chosen = true end
    end
    for k, a in put do
        if Distributes(a) and seen[a] and not later[k] and have[k] ~= a then chosen = true end
    end
    for k, action in put do
        local new
        if Distributes(action) then
            if later[k] then new = not seenLater[k] else new = not seen[action] end
            new = new and not chosen
        else
            new = not seen[action] and not bound[action]
        end
        if new and (have[k] == nil or have[k] == game[k]) then
            Clear(raw, k)
            raw[k] = action
        end
    end
    for key, when in def.unbind or {} do
        local k = Normalize(key)
        if k and when ~= true and actions[when] and not seen[when] and not put[k] and have[k] ~= nil and have[k] == game[k] then
            Clear(raw, k)
        end
    end
    return raw
end

-- ([Q3-keys]) The preset's keyed actions the game has now, noted as those the player's own map was written with
-- (keymapper's RemasterNoteSeen calls this whenever that map is written; see Landed)
function NoteSeenOrders()
    local name = Preset()
    local def = Presets[name]
    if not (def and (def.orders or def.unbind)) then return end
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions(true)
    local list = {}
    for _, action in def.orders or {} do
        if actions[action] then table.insert(list, action) end
    end
    for _, when in def.unbind or {} do
        if when ~= true and actions[when] then table.insert(list, when) end
    end
    local r = Record()
    r.presets[name] = r.presets[name] or {}
    r.presets[name].seenOrders = list
    if def.later then
        local keys = {}
        for k in def.later do if actions[def.orders[k]] then table.insert(keys, k) end end
        r.presets[name].seenLater = keys
    end
    SaveRecord(r)
end

-- [fix-hotkeys] (2026-12-23, TODO 58; players: "imported my hotkeys, E should be Reclaim but builds radars") Keys brought
-- from another client: the launcher's import writes its whole key map into UserKeyMap, the hotbuild families too, but a
-- family counts only in its preset's layers, so every imported build key was lost and the preset's own stayed (Hotbuild's E:
-- radar). A first start on a PC with the other client takes its map as it is, in that client's own names, and there
-- nothing named otherwise did anything. Both are put right here, once: afterwards the map holds no family and no
-- such name. The names become ours (importnames.lua); the families move into the preset's layers:
--   - a whole hotbuild layout takes the place of the preset's build and unit keys, each building family with the
--     factory units its letter has in that layout (one action there, two here); single families come on top of them;
--   - build keys the player set in Key Bindings before are kept (an import after that replaces them: `imported`).
-- The orders stay as they were. What happened is noted for the player (ShowImportNote). Only UserKeyMap, the record and
-- the note are written; without such a key nothing is.
local NOTE = 'ReforgedImportNote'
local function TakeImported(name)
    local saved = Prefs.GetFromCurrentProfile('UserKeyMap')
    if type(saved) ~= 'table' then return end
    local names = import('/moho64ui/reforged/importnames.lua').Names
    local any = false
    for _, a in saved do
        if HB.Family(a) or names[a] then any = true break end
    end
    if not any then return end
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions(true)
    local map, families, left = {}, {}, {}
    local renamed, layout, alternative = false, false, false
    for key, a in saved do
        local k = Normalize(key)
        if k and type(a) == 'string' then
            if names[a] and not actions[a] then a = names[a]; renamed = true end
            map[k] = a
            local f = HB.Family(a)
            if f then
                families[k] = a
                if f.group == 'layout' or f.group == 'altlayout' then layout = true end
                if f.group == 'altlayout' then alternative = true end
            elseif not actions[a] then
                table.insert(left, { k, a })
            end
        end
    end
    local moving = next(families) ~= nil
    if not moving and not renamed then return end
    -- (the preset's own order keys only where the map brought has nothing: E stays that client's Reclaim in every preset)
    local orders = Landed(name, map, false)
    for k, a in map do orders[k] = a end
    for k in families do
        orders[k] = nil
        -- (TODO 256: nor distribute orders under the Shift twin of a build key brought along)
        local shift = ShiftOf(k)
        if Distributes(orders[shift]) and not map[shift] then orders[shift] = nil end
    end
    local note = Prefs.GetFromCurrentProfile(NOTE)
    if type(note) ~= 'table' then note = {} end
    if moving then
        local r = Record()
        local p = r.presets[name] or {}
        if (p.build or p.unit) and not p.imported then
            note.kept = true
        else
            local def = Presets[name]
            local build = layout and {} or DefaultLayer(def, 'build', orders)
            local unit = layout and {} or DefaultLayer(def, 'unit', orders)
            for k, a in families do
                if LayerOf(a) == 'unit' then unit[k] = a else build[k] = a end
            end
            if layout then
                local pair = Presets[alternative and 'alternative' or 'hotbuild']
                for letter, a in pair.build do
                    for k, b in build do
                        if a == b and not unit[k] then unit[k] = pair.unit[letter] end
                    end
                end
            end
            p.build, p.unit = build, unit
            note.moved = Presets[name].name
        end
        p.imported = true
        r.presets[name] = p
        SaveRecord(r)
    end
    if left[1] then note.left = left end
    Prefs.SetToCurrentProfile('UserKeyMap', orders)
    NoteSeenOrders()
    Prefs.SetToCurrentProfile(NOTE, note)
    Save()
    LOG("Reforged hotkeys: another client's keys taken into the preset " .. name .. (note.kept and " (the player's own build keys kept)" or ""))
end

-- The note's words for the player, or nil (nothing to tell). `left`: { { key, that client's name }, ... }, written above or
-- by the launcher's import.
function ImportNoteText()
    local note = Prefs.GetFromCurrentProfile(NOTE)
    if type(note) ~= 'table' then return nil end
    local parts = {}
    if note.moved then
        table.insert(parts, string.format(LOC("The build keys you brought from the other client work now, in place of the build keys of the preset %s."), LOC(tostring(note.moved))))
    elseif note.kept then
        table.insert(parts, LOC("You brought build keys from another client, but you had set build keys of your own: yours were kept. To use the others, import them again in the launcher."))
    end
    local list = {}
    for _, e in type(note.left) == 'table' and note.left or {} do
        if type(e) == 'table' and e[1] and e[2] then table.insert(list, tostring(e[1]) .. ' (' .. tostring(e[2]) .. ')') end
    end
    table.sort(list)
    local n = table.getn(list)
    if n > 0 then
        while table.getn(list) > 12 do table.remove(list) end
        local text = table.concat(list, ', ') .. (n > 12 and ' ... +' .. (n - 12) or '')
        table.insert(parts, string.format(LOC("These imported keys have no match in this game and do nothing: %s. You can put another action on them in Key Bindings."), text))
    end
    return parts[1] and table.concat(parts, ' ') or nil
end

-- Told once, in the first Reforged game after it (the game runs on behind it)
ImportNoteDialog = false  -- (for the tests)
local function ShowImportNote()
    if Vanilla() or SessionIsReplay() or not Prefs.GetFromCurrentProfile(NOTE) then return end
    local GM = import('/lua/ui/game/gamemain.lua')
    while GetGameTimeSeconds() < 5 or GM.IsNISMode() do WaitSeconds(0.5) end
    local text = ImportNoteText()
    Prefs.SetToCurrentProfile(NOTE, nil)
    Save()
    if not text then return end
    LOG("Reforged hotkeys: told: " .. text)
    ImportNoteDialog = import('/lua/ui/uiutil.lua').QuickDialog(GetFrame(0), text, "<LOC _Ok>", nil, nil, nil, nil, nil, true,
        { worldCover = false, enterButton = 1, escapeButton = 1 })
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
    if not vanilla then
        local ok, why = pcall(TakeImported, name)
        if not ok then WARN("Reforged hotkeys: the imported keys: " .. tostring(why)) end
    end
    local KM = import('/lua/keymap/keymapper.lua')
    local orders = {}
    local raw
    if vanilla then
        -- (the game as it shipped: its own key mapper's map, and the program's own keys; no preset, no family)
        -- (PR-66a: the player's map through GetUserKeyMap, which knows which own actions the player's map has seen, so
        -- one the player unbound stays unbound; the game's default map otherwise)
        -- ([keys149] PR-149) the saved map is the player's, but a Reforged preset wrote most of it: the keys it moved, the
        -- keys it left free and the keys it put on an action only Reforged has were dead here. The game's own keys are the
        -- ground; on it go the player's own keys, that is every saved key whose action this game has and which is not just
        -- what the active preset gives there (the saved map's own actions are the program's own keys, which come where the
        -- key is free). A clean profile: the game's own map and the program's own keys, as before.
        local saved = KM.GetUserKeyMap(debug)
        if not saved then
            raw = KM.RemasterAddOwnKeys(KM.RemasterGameDefaultKeyMap(debug))
        else
            local actions = KM.GetKeyActions(debug)
            local ground, preset, ours = {}, {}, {}
            raw = Copy(KM.RemasterGameDefaultKeyMap(debug))
            for key, action in raw do
                local k = Normalize(key)
                if k then ground[k] = action end
            end
            for key, action in DefaultOrders(name, debug) do
                local k = Normalize(key)
                if k then preset[k] = action end
            end
            for _, own in KM.RemasterOwnKeys do ours[own.action] = true end
            -- ([keys149b] PR-149 / ui-73 finding A) a game key the player took off on purpose stays off: the active preset
            -- gives the action a key, the saved map (the preset's, written by the dialog's Bind / Unbind) has it on none.
            -- (A preset that moved the action puts it on its new key in the saved map; one it leaves without a key is not
            -- in the preset's map either, so those stay on the game's own keys. A program's own action counts only once the
            -- profile has noted it as seen: UserKeyMapRemasterActions, written with every saved map.)
            -- (a saved map with no key of the game's own in it, an import or a reset that left an empty table, is no
            -- record of anything: the game's own keys stay)
            local held, seenOwn, any = {}, {}, false
            for _, action in saved do
                if type(action) == 'string' then
                    held[action] = true
                    if not ours[action] then any = true end
                end
            end
            for _, action in Prefs.GetFromCurrentProfile('UserKeyMapRemasterActions') or {} do seenOwn[action] = true end
            -- (what the preset gives a Reforged game: with its own actions counted as there, as the saved map was made)
            local every = Copy(actions)
            local def = Presets[name]
            for _, a in (def and def.orders) or {} do every[a] = true end
            for _, when in (def and def.unbind) or {} do
                if when ~= true then every[when] = true end
            end
            local given = {}
            for _, action in DefaultOrders(name, debug, every) do given[action] = true end
            for k, action in ground do
                if any and given[action] and not held[action] and (not ours[action] or seenOwn[action]) then
                    Clear(raw, k)
                end
            end
            for key, action in saved do
                local k = Normalize(key)
                if k and type(action) == 'string' and actions[action] and not (preset[k] == action and ground[k] ~= action)
                    and not (ours[action] and ground[k] and ground[k] ~= action) then
                    Clear(raw, k)
                    raw[k] = action
                end
            end
        end
    else
        raw = KM.GetUserKeyMap(debug)
        if raw and debug and not Prefs.GetFromCurrentProfile('UserDebugKeyMap') then
            -- (a map of the player's own written without debug keys: the game's debug keys where free)
            local plain = KM.RemasterGameDefaultKeyMap(false)
            for key, action in KM.RemasterGameDefaultKeyMap(true) do
                if raw[key] == nil and not plain[key] then raw[key] = action end
            end
        end
        if raw then raw = Landed(name, raw, debug) end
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

-- What the selection can build, asked once for a whole map: Builds(family) as Key's HB.Try finds it
local function BuildsNow()
    local sel = nil
    pcall(function() sel = GetSelectedUnits() end)
    local active = sel and sel[1] and HB.Active()
    local can = nil  -- (what the selection can build, asked once)
    return function(action)
        local f = HB.Family(action)
        if not f or not active then return false end
        if f.kind == 'upgrade' or f.kind == 'template' or f.kind == 'queuetemplate' then return HB.CanBuild(f, sel) end
        if not can then
            can = {}
            local ok, buildable = pcall(function() local _, _, b = GetUnitCommandData(sel); return b end)
            for _, id in (ok and buildable and EntityCategoryGetUnitList(buildable)) or {} do table.insert(can, id) end
        end
        return HB.CanBuild(f, sel, can)
    end
end

-- ([ui-58] 2026-12-11) What a key gives for the selection now, by the rule Key below follows (the engine's key map
-- sends every key of a family, and its Shift twin, to Key): 'build' or 'unit' and the family it places or queues,
-- 'order' and its order, or nil and the family it refuses. One rule for the labels, the tooltips and the keys.
local function Gives(L, key, Builds)
    local shift = HasShift(key)
    local base = shift and Unshift(key) or key
    local b = L.build[key] or (shift and L.build[base]) or nil
    local u = L.unit[key] or (shift and L.unit[base]) or nil
    if b and Builds(b) then return 'build', b end
    if u and Builds(u) then return 'unit', u end
    local order = L.orders[key]
    if order then return 'order', order end
    return nil, b or u
end

-- The keys as one map, as the game's scripts read it (keymapper's GetCurrentKeyMap: the order buttons' labels, the
-- tooltips' keys): each key with what it does for the selection now. A key with a family and an order shows the
-- family while the selection can build something of it (a builder's Reclaim button shows Alt-E in Reforged (single
-- key), whose E builds then), its order otherwise (a transport's Ferry button shows F); a key with a family only shows
-- the family. ([ui-58] the Shift twins too: Shift and a family's key builds as the key does, so Shift-E is no
-- Reclaim with Shift while E builds.)
function MergedMap(includeDebugKeys)
    local L = Current(includeDebugKeys)
    local map = {}
    for key, action in L.orders do map[key] = action end
    local Builds = BuildsNow()
    local keys = {}
    for _, layer in { L.build, L.unit } do
        for key in layer do
            keys[key] = true
            keys[ShiftOf(key)] = true
        end
    end
    for key in keys do
        local did, action = Gives(L, key, Builds)
        if did then map[key] = action
        elseif L.build[key] or L.unit[key] then map[key] = action end
    end
    return map
end

-- ([ui-58]) The key that gives an order now for the selection, the shortest (an order button's label, its tooltip's
-- key), or nil when no key gives it. `map`: a MergedMap already made (for many orders at once).
function OrderKey(action, map)
    if not action then return nil end
    map = map or MergedMap()
    local best
    for key, a in map do
        if a == action and (not best or string.len(key) < string.len(best) or (string.len(key) == string.len(best) and key < best)) then
            best = key
        end
    end
    return best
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
    -- ([Q3-ui2] 2026-12-11; keys.md 9a) each family key's Alt companion, where nothing else is on Alt and the key: the
    -- family's previous choice (the Alternative hotbuild preset; the others give their orders there)
    for _, layer in { L.build, L.unit } do
        for key in layer do
            local ak = AltOf(key)
            if ak and not out[ak] and not L.orders[ak] and not L.build[ak] and not L.unit[ak] then Dispatch(ak) end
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
    -- ([keys149] PR-149) always: a lobby maps the keys before a game exists, as a Reforged game's (and with the debug keys
    -- when the cheats are on), and a Vanilla game with cheats on kept that map
    engineDebug = want
    cache = {}
    ApplyToEngine()
    ForkThread(ShowImportNote)  -- [fix-hotkeys]
end

-- After any change: the cache, the engine's map, and the build icons' labels at once
function Changed()
    version = version + 1
    cache = {}
    ApplyToEngine()
    RefreshLabels()
end

-- The build icons' keys and the order buttons' labels made again (after a change of the keys; [ui-58 follow-up] and
-- after the Options' "Hotkey Labels" changed: shown or taken off at once, not at the next selection)
function RefreshLabels()
    pcall(function()
        local C = import('/lua/ui/game/construction.lua')
        if C.controls and C.controls.choices and not C.controls.choices:IsHidden() then C.controls.choices:CalcVisible() end
    end)
    -- ([ui-58] 2026-12-11, a player's report: an order button's key that gave something else) the order buttons'
    -- labels too: they were made only when the selection changed, so a preset or a key changed with units selected
    -- left the old keys on them (in a game only)
    pcall(function()
        if not SessionGetScenarioInfo() then return end
        local refresh = rawget(import('/lua/ui/game/orders.lua'), 'ReforgedRefreshKeyLabels')
        if refresh then refresh() end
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
        if a == action or a == Same[action] then table.insert(out, key) end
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
    if f and import('/moho64ui/reforged/locru.lua').Russian() then
        -- (the families' names are Russian in their descriptions only: "Постройка: экстрактор массы (...)")
        local text = string.gsub(string.gsub(Describe(action), '^[^:]*: ', ''), ' %(.*$', '')
        return text
    end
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
            table.insert(out, string.format(LOC("%s gives %s now: it will give %s instead."), key, Describe(order), desc))
        end
        local fam = L.build[key] or L.unit[key]
        if fam then
            table.insert(out, string.format(LOC("%s builds %s while the selection can build one; %s will be what it gives otherwise."), key, Describe(fam), desc))
        end
    else
        local other = L[layer][key]
        if other and other ~= action then
            table.insert(out, string.format(LOC("%s builds %s now: it will build %s instead."), key, Describe(other), desc))
        end
        if order then
            table.insert(out, string.format(LOC("%s gives %s: it still will, whenever the selection cannot build %s."), key, Describe(order), desc))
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
    local yielded = Yielded(name)
    yielded.noted = true  -- (so the table is never empty)
    r.presets[name].yielded = yielded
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
        local same = Same[action]
        local twin = same or (not HasShift(key)) and TwinOf(action) or nil
        for k, a in L.orders do
            if a == action or (twin and a == twin) then map[k] = nil end
        end
        map[key] = action
        -- (TODO 256: a twin that does the same never takes a key that has an order)
        if twin and not HasShift(key) and not (same and map[ShiftOf(key)]) then map[ShiftOf(key)] = twin end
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
        local twin = Same[action] or TwinOf(action)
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
    -- ([Q3-ui2] Alt and a family's key, nothing else there: the family backwards)
    local backwards = false
    if not b and not u and not order and HasAlt(key) and not shift then
        local plain = string.gsub(key, 'Alt%-', '')
        b, u = L.build[plain], L.unit[plain]
        backwards = (b or u) and true or false
    end
    if held and held.key == key then
        Last = { key = key, did = 'held' }
        return
    end
    if (b or u) and HB.Active() then
        local selection = GetSelectedUnits()
        if selection and selection[1] then
            for _, fam in { b, u } do
                if fam and HB.Try(fam, selection, shift, backwards) then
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
            if f and f.kind ~= 'upgrade' and f.kind ~= 'template' and f.kind ~= 'queuetemplate' and HB.Holds(f, id) and not (f.noUpgrade and IsUpgrade())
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
        -- ([Q3-ui2] orderkeys.lua: a missile silo's part-built missile kept)
        import('/moho64ui/reforged/orderkeys.lua').Stop(sel)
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
