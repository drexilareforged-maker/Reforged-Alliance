-- FA Remastered: the program's own key actions (ui/data/hook/lua/keymap/keyactions.lua) in every key map the game
-- loads (this file is a hook: the program reads it after the game's /lua/keymap/keymapper.lua, which stays as it is).
-- Chris, 2026-10-23: each comes with its key into the player's saved key map and into each of FAF's presets (default,
-- hotbuild, alternative) wherever that key is free there; a key already taken is left alone and the action stays
-- unbound in that map (the key binding screen binds it). Done where the map is read (GetDefaultKeyMap, GetUserKeyMap,
-- so GetCurrentKeyMap and GetKeyMappings), nothing written to the preferences by this alone: a saved map with them
-- added is written only when the key binding screen writes it anyway (its SetUserKeyMapping, ClearUserKeyMapping,
-- SaveUserKeyMap); then the own actions that map has seen are noted beside it (UserKeyMapRemasterActions), so one the
-- player unbound there stays unbound, and only an action newer than the saved map comes into it by itself.
local RemasterPrefs = import("/lua/user/prefs.lua")

-- The own actions and their keys, in order (the first gets its key first).
RemasterOwnKeys = {
    { key = 'Ctrl-Alt-S', action = 'remaster_stats' },
    { key = 'Ctrl-Alt-C', action = 'remaster_cinecam' },
    { key = 'Ctrl-Alt-F12', action = 'remaster_photo' },
    { key = 'Alt-P', action = 'remaster_photo_mode' },
    { key = 'Ctrl-Shift-P', action = 'remaster_palette' },  -- (the command palette; Chris: Ctrl-K stays Self-Destruct)
    { key = 'Ctrl-F1', action = 'remaster_report_ask' },  -- (Report a Problem; F1 is FAF's key bindings, Ctrl-Alt-F1 its notify customiser, Ctrl-F1 free in its three presets)
    { key = 'Ctrl-T', action = 'remaster_timeline' },  -- (the replay timeline, shown or hidden; only while a replay plays)
    { key = 'Ctrl-Alt-V', action = 'remaster_follow_cam' },  -- (the follow camera; the hotbuild and alternative maps' debug key there)
    { key = 'Y', action = 'remaster_radial_ping' },  -- (the radial ping menu; Chris may pick another)
    -- (the replay bookmarks, Chris 2026-11-07: B for bookmark; Ctrl-B is FAF's "select engineers"; < and > the one
    -- before and the next; all three free in FAF's three presets)
    { key = 'Ctrl-Shift-B', action = 'remaster_bookmark_add' },
    { key = 'Ctrl-Shift-Period', action = 'remaster_bookmark_next' },
    { key = 'Ctrl-Shift-Comma', action = 'remaster_bookmark_previous' },
}
-- FAF's own camera spots 1..9 (/lua/usercamera.lua SaveCameraPosition / RestoreCameraPosition, which FAF's presets leave
-- without keys), remembered per map by this program (ui/data/hook/lua/usercamera.lua; Chris, 2026-11-07): Ctrl-Alt-1..9
-- saves, Alt-1..9 goes there. 1..9 alone are FAF's control groups, Ctrl-1..9 set them, Shift-1..9 add to them,
-- Ctrl-Shift-1..9 its factory groups; Alt and Ctrl-Alt with a digit are free in its three presets.
-- [supcom-fork] (no camera spot keys here: saving and restoring camera positions are FAF's actions, which the
-- original game's own scripts don't have. Ours for the stock scripts: later.)
-- The re-test panel (Chris's pick of 2026-11-09; /moho64ui/lua/retest.lua), only in a program started with --retest:
-- Ctrl-Shift-R (R for re-test). Free in FAF's three presets and its debug keys, 3839 and 3840 (Ctrl-R is its
-- "toggle economy", Shift-R and Alt-R its repair / spread attack / reclaim labels, Ctrl-Alt-R the hotbuild preset's
-- reclaim labels). Without --retest the action does not exist, and a saved key map that holds it from a run with
-- --retest is read without it (GetUserKeyMap below), so the game's key mapper never meets an action it does not know.
-- [supcom-fork] Reforged's hotbuild keys (ours, 2026-12-02; /moho64ui/reforged/hotbuild.lua): Alt and a letter for each
-- family of buildings, each only where that key is free (the original's Alt-L life bars, and the debug keys Alt-A and
-- Alt-T, are left alone: none of ours uses them).
do
    local ok, hotbuild = pcall(import, '/moho64ui/reforged/hotbuild.lua')
    if ok and hotbuild and hotbuild.Families then
        for _, f in hotbuild.Families do table.insert(RemasterOwnKeys, { key = f.key, action = f.action }) end
    else
        WARN("Reforged hotbuild: its keys: " .. tostring(hotbuild))
    end
end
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

local RemasterGetDefaultKeyMap = GetDefaultKeyMap
function GetDefaultKeyMap(includeDebugKeys)
    return RemasterAddOwn(RemasterGetDefaultKeyMap(includeDebugKeys))
end

local RemasterGetUserKeyMap = GetUserKeyMap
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
    else
        RemasterPrefs.SetToCurrentProfile(remasterSeenKey, nil)
    end
end
local RemasterSetUserKeyMapping = SetUserKeyMapping
function SetUserKeyMapping(key, oldKey, action)
    RemasterSetUserKeyMapping(key, oldKey, action)
    RemasterNoteSeen()
end
local RemasterClearUserKeyMap = ClearUserKeyMap
function ClearUserKeyMap()
    RemasterClearUserKeyMap()
    RemasterNoteSeen()
end
