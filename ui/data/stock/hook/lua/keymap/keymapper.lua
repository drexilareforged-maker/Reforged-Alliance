-- FA Remastered: the program's own key actions (ui/data/hook/lua/keymap/keyactions.lua) in every key map the game
-- loads (this file is a hook: the program reads it after the game's /lua/keymap/keymapper.lua, which stays as it is).
-- 2026-10-23: each comes with its key into the player's saved key map and into each of FAF's presets (default,
-- hotbuild, alternative) wherever that key is free there; a key already taken is left alone and the action stays
-- unbound in that map (the key binding screen binds it). Done where the map is read (GetDefaultKeyMap, GetUserKeyMap,
-- so GetCurrentKeyMap and GetKeyMappings), nothing written to the preferences by this alone: a saved map with them
-- added is written only when the key binding screen writes it anyway (its SetUserKeyMapping, ClearUserKeyMapping,
-- SaveUserKeyMap); then the own actions that map has seen are noted beside it (UserKeyMapRemasterActions), so one the
-- player unbound there stays unbound, and only an action newer than the saved map comes into it by itself.
local RemasterPrefs = import("/lua/user/prefs.lua")

-- The own actions and their keys, in order (the first gets its key first).
RemasterOwnKeys = {
    -- (PR-66a) the game's own Self-Destruct key, Ctrl-K: a saved key map without it (one written before, or by the original
    -- game) had it unbound, so Ctrl-K did nothing until the player bound it; now it comes in where Ctrl-K is free, and
    -- a player's own key or an unbinding of it is kept (see RemasterAddOwn)
    { key = 'Ctrl-K', action = 'suicide' },
    { key = 'Ctrl-Alt-S', action = 'remaster_stats' },
    { key = 'Ctrl-Alt-C', action = 'remaster_cinecam' },
    { key = 'Ctrl-Alt-F12', action = 'remaster_photo' },
    { key = 'Alt-P', action = 'remaster_photo_mode' },
    { key = 'Ctrl-Shift-P', action = 'remaster_palette' },  -- (the command palette; requested: Ctrl-K stays Self-Destruct)
    { key = 'Ctrl-F1', action = 'remaster_report_ask' },  -- (Report a Problem; F1 is FAF's key bindings, Ctrl-Alt-F1 its notify customiser, Ctrl-F1 free in its three presets)
    { key = 'Ctrl-T', action = 'remaster_timeline' },  -- (the replay timeline, shown or hidden; only while a replay plays)
    { key = 'Ctrl-Alt-V', action = 'remaster_follow_cam' },  -- (the follow camera; the hotbuild and alternative maps' debug key there)
    { key = 'Y', action = 'remaster_radial_ping' },  -- (the radial ping menu; the user may pick another)
    -- (the replay bookmarks, 2026-11-07: B for bookmark; Ctrl-B is FAF's "select engineers"; < and > the one
    -- before and the next; all three free in FAF's three presets)
    { key = 'Ctrl-Shift-B', action = 'remaster_bookmark_add' },
    { key = 'Ctrl-Shift-Period', action = 'remaster_bookmark_next' },
    { key = 'Ctrl-Shift-Comma', action = 'remaster_bookmark_previous' },
}
-- FAF's own camera spots 1..9 (/lua/usercamera.lua SaveCameraPosition / RestoreCameraPosition, which FAF's presets leave
-- without keys), remembered per map by this program (ui/data/hook/lua/usercamera.lua;, by request): Ctrl-Alt-1..9
-- saves, Alt-1..9 goes there. 1..9 alone are FAF's control groups, Ctrl-1..9 set them, Shift-1..9 add to them,
-- Ctrl-Shift-1..9 its factory groups; Alt and Ctrl-Alt with a digit are free in its three presets.
-- [supcom-fork] (no camera spot keys here: saving and restoring camera positions are FAF's actions, which the
-- original game's own scripts don't have. Ours for the stock scripts: later.)
-- The re-test panel (the pick of 2026-11-09; /moho64ui/lua/retest.lua), only in a program started with --retest:
-- Ctrl-Shift-R (R for re-test). Free in FAF's three presets and its debug keys, 3839 and 3840 (Ctrl-R is its
-- "toggle economy", Shift-R and Alt-R its repair / spread attack / reclaim labels, Ctrl-Alt-R the hotbuild preset's
-- reclaim labels). Without --retest the action does not exist, and a saved key map that holds it from a run with
-- --retest is read without it (GetUserKeyMap below), so the game's key mapper never meets an action it does not know.
-- [supcom-fork] Reforged's hotbuild keys (ours, 2026-12-02; /moho64ui/reforged/hotbuild.lua) are not among these since
-- 2026-12-09: their keys are the hotkey preset's (/moho64ui/reforged/hotkeys.lua: Original, Reforged (Alt), the
-- default, Alt and a letter for each family where that key is free, as at first, or Reforged (single key)) and the
-- player's own, kept in layers of their own beside this map (see GetKeyMappings below).
local remasterRetest = rawget(_G, 'moho64ui_RetestList') and moho64ui_RetestList() and true or false
if remasterRetest then
    table.insert(RemasterOwnKeys, { key = 'Ctrl-Shift-R', action = 'remaster_retest' })
end
local remasterSeenKey = 'UserKeyMapRemasterActions'

-- [supcom-fork] The original game's own key mapper (SupCom 64 step 7, 2026-11-30): it has no IsActionInMap,
-- NormalizeKey, GetCurrentKeyBinding, ClearUserKeyMapping, SaveUserKeyMap or ResetUserKeyMapTo (FAF's additions), so
-- this version asks only for what the game's file has: GetDefaultKeyMap, GetUserKeyMap, GetCurrentKeyMap,
-- SetUserKeyMapping, ClearUserKeyMap and IsKeyInMap.

-- the key an action is on in a map, or false
local function RemasterActionKey(action, map)
    for key, mapped in map do
        if mapped == action then return key end
    end
    return false
end

local function RemasterAddOwn(map, seen)
    if not map then return map end
    for _, own in RemasterOwnKeys do
        if not (seen and seen[own.action]) and not RemasterActionKey(own.action, map) and not IsKeyInMap(own.key, map) then
            map[own.key] = own.action
        end
    end
    return map
end

function RemasterAddOwnKeys(map)
    return RemasterAddOwn(map)
end

-- [supcom-fork] (2026-12-09) the game's own functions as they are, for /moho64ui/reforged/hotkeys.lua (a Vanilla game's
-- keys, a preset's defaults)
RemasterGameDefaultKeyMap = GetDefaultKeyMap
local RemasterGetUserKeyMap = GetUserKeyMap
function RemasterGameUserKeyMap(includeDebugKeys)
    return RemasterGetUserKeyMap(includeDebugKeys)
end
local RemasterGameGetKeyActions = GetKeyActions
local RemasterGameGetKeyMappings = GetKeyMappings

local function RemasterHotkeys()
    local ok, hotkeys = pcall(import, '/moho64ui/reforged/hotkeys.lua')
    if ok and hotkeys then return hotkeys end
    WARN("Reforged hotkeys: " .. tostring(hotkeys))
    return nil
end

-- The default map: the game's own with the program's own keys where free; (2026-12-09) and the hotkey preset's orders
-- that a family's key took, on Alt and that letter (Reforged (single key): Alt-E Reclaim), where free
function GetDefaultKeyMap(includeDebugKeys)
    local hotkeys = RemasterHotkeys()
    if hotkeys and not import('/moho64ui/reforged/mode.lua').Vanilla() then
        local ok, map = pcall(hotkeys.DefaultOrders, hotkeys.Preset(), includeDebugKeys)
        if ok and map then return map end
        WARN("Reforged hotkeys: the default keys: " .. tostring(map))
    end
    return RemasterAddOwn(RemasterGameDefaultKeyMap(includeDebugKeys))
end

function GetUserKeyMap(includeDebugKeys)
    local map = RemasterGetUserKeyMap(includeDebugKeys)
    if not map then return nil end
    if not remasterRetest then  -- (the re-test panel's key from a run with --retest: see RemasterOwnKeys above)
        local left = {}
        for key, action in map do
            if action ~= 'remaster_retest' then left[key] = action end
        end
        map = left
    end
    local seen = {}
    for _, action in RemasterPrefs.GetFromCurrentProfile(remasterSeenKey) or {} do seen[action] = true end
    return RemasterAddOwn(map, seen)
end

-- [supcom-fork] (2026-12-09) The current map as the game's scripts read it (the order buttons' labels, the tooltips'
-- keys): the orders' map with the hotbuild families on their keys, each key as it works for the selection now
-- (hotkeys.lua MergedMap: a builder's Reclaim button shows Alt-E in Reforged (single key), a transport's Ferry button
-- F). The engine's own map is made by GetKeyMappings below, a family's key giving its order whenever the selection
-- cannot build the family.
function GetCurrentKeyMap(includeDebugKeys)
    local hotkeys = RemasterHotkeys()
    local ok, map = false, nil
    if hotkeys then ok, map = pcall(hotkeys.MergedMap, includeDebugKeys) end
    if not ok or not map then
        if hotkeys then WARN("Reforged hotkeys: the current keys: " .. tostring(map)) end
        return GetUserKeyMap(includeDebugKeys) or GetDefaultKeyMap(includeDebugKeys)
    end
    return map
end

-- The engine's key map (the engine calls this at its start; hotkeys.lua after every change): each order on its key,
-- and a key with a family runs hotkeys.lua's Key, which builds or gives the key's order. A Vanilla game: the game's.
function GetKeyMappings(includeDebugKeys)
    local hotkeys = RemasterHotkeys()
    if hotkeys then
        local ok, t = pcall(hotkeys.EngineTable, includeDebugKeys)
        if ok and t then return t end
        WARN("Reforged hotkeys: the engine's keys: " .. tostring(t))
    end
    return RemasterGameGetKeyMappings(includeDebugKeys)
end

-- The key actions; in a Vanilla game without the hotbuild families (nothing of them is offered there)
function GetKeyActions(includeDebugKeys)
    local actions = RemasterGameGetKeyActions(includeDebugKeys)
    if import('/moho64ui/reforged/mode.lua').Vanilla() then
        -- (every action of Reforged's marked so in keyactions.lua: target priorities, distributing orders)
        for name, a in actions do
            if type(a) == 'table' and a.reforgedOnly then actions[name] = nil end
        end
        local ok, hotbuild = pcall(import, '/moho64ui/reforged/hotbuild.lua')
        if ok and hotbuild and hotbuild.Families then
            for _, f in hotbuild.Families do actions[f.action] = nil end
        end
        -- ([hotbuild layout] and that preset's two orders of our own)
        actions['reforged_stop_or_escape'], actions['reforged_repeat_build'] = nil, nil
        -- ([Q3-ui2] the soft stop and the dock keys: orderkeys.lua)
        for _, name in { 'reforged_soft_stop', 'reforged_dock', 'shift_reforged_dock', 'reforged_dock_damaged', 'shift_reforged_dock_damaged' } do
            actions[name] = nil
        end
        -- ([Q3-ui2] the selection keys: selectkeys.lua)
        local okKeys, keys = pcall(import, '/moho64ui/reforged/selectkeys.lua')
        if okKeys and keys and keys.Actions then
            for _, a in keys.Actions do actions[a.name] = nil end
        end
    end
    return actions
end

-- the key an action is on now (FAF's mapper has this; the game's own has not: ours for both kinds of actions)
function GetCurrentKeyBinding(action)
    return RemasterActionKey(action, GetCurrentKeyMap())
end

-- Whenever the player's own map is written, the actions of ours it was written with are noted (see above).
local function RemasterNoteSeen()
    if RemasterPrefs.GetFromCurrentProfile("UserKeyMap") then
        local seen = {}
        for _, own in RemasterOwnKeys do table.insert(seen, own.action) end
        RemasterPrefs.SetToCurrentProfile(remasterSeenKey, seen)
        -- ([Q3-keys] 2026-12-11) and the hotkey preset's own keyed actions it was written with (hotkeys.lua)
        local hotkeys = RemasterHotkeys()
        local note = hotkeys and rawget(hotkeys, 'NoteSeenOrders')
        if note then
            local ok, why = pcall(note)
            if not ok then WARN("Reforged hotkeys: NoteSeenOrders: " .. tostring(why)) end
        end
    else
        RemasterPrefs.SetToCurrentProfile(remasterSeenKey, nil)
    end
end
function RemasterNoteSeenNow()
    RemasterNoteSeen()
end
-- (2026-12-09) a mapping written into the orders' map only, never the families beside it (GetCurrentKeyMap shows them
-- together); a family goes to its layer (hotkeys.lua Bind)
function SetUserKeyMapping(key, oldKey, action)
    local hotkeys = RemasterHotkeys()
    if hotkeys then
        local ok, why = pcall(function()
            local hotbuild = import('/moho64ui/reforged/hotbuild.lua')
            if hotbuild.Family(action) then
                hotkeys.Bind(action, key)
                return
            end
            local map = {}
            for k, a in hotkeys.Current().orders do map[k] = a end
            if oldKey then map[hotkeys.Normalize(oldKey) or oldKey] = nil end
            map[hotkeys.Normalize(key) or key] = action
            RemasterPrefs.SetToCurrentProfile("UserKeyMap", map)
            RemasterNoteSeen()
            hotkeys.Changed()
        end)
        if ok then return end
        WARN("Reforged hotkeys: SetUserKeyMapping: " .. tostring(why))
    end
    local newMap = GetUserKeyMap() or GetDefaultKeyMap()
    newMap[key] = action
    if oldKey then newMap[oldKey] = nil end
    RemasterPrefs.SetToCurrentProfile("UserKeyMap", newMap)
    RemasterNoteSeen()
end
local RemasterClearUserKeyMap = ClearUserKeyMap
function ClearUserKeyMap()
    RemasterClearUserKeyMap()
    RemasterNoteSeen()
    local hotkeys = RemasterHotkeys()
    if hotkeys then pcall(hotkeys.Changed) end
end
