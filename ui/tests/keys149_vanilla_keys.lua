-- [keys149] (2026-12-19, PR-149 "If the original game mode (Supreme Commander) was selected, then all binds will not work")
-- A Vanilla game's keys must be the original game's own, whatever the profile holds from Reforged. What was wrong, found by
-- these checks: (1) a Vanilla game read the profile's saved key map (UserKeyMap) as the whole map, so every key that a
-- Reforged preset had moved or left free, and every key put on an action only Reforged has (Esc on "stop or escape", the
-- community keys), was dead in Vanilla (hotkeys.lua Current); (2) a game with cheats on, whose lobby had already mapped the
-- keys as a Reforged game (the lobby asks before a game exists), kept that map (hotkeys.lua GameStart).
-- In a game (-Options 'ReforgedMode=vanilla' for the Vanilla run; both run the same file):
--   1. the engine's key map holds a working command on every key of the game's own default map, on a clean profile,
--      after a Reforged preset (Hotbuild, Alternative hotbuild) was chosen and keys changed as the Key Bindings dialog does it,
--      and the player's own key (Ctrl-Shift-Z) is kept;
--      and a saved map that is empty (Vanilla) has the game's own keys;
--   2. in Reforged the presets still do what they did (Alternative leaves S free; Esc is the preset's);
--   3. a lobby's Reforged key map in a game that starts with cheats on is made again at the game's start.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
ForkThread(function()
    WaitSeconds(6)
    local KM = import('/lua/keymap/keymapper.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local M = import('/moho64ui/reforged/mode.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local vanilla = M.Vanilla()
    LOG("TEST note: this game is " .. (vanilla and "Vanilla" or "Reforged"))
    local actions = KM.GetKeyActions(false)
    local game = KM.RemasterGameDefaultKeyMap(false)
    local function GameCmd(key)
        local a = game[key] and actions[game[key]]
        return a and a.action
    end
    local function Dead()
        local n, first = 0, nil
        for key in game do
            if GameCmd(key) and moho64ui_KeyMapAction(key) == nil then
                n = n + 1
                first = first or key
            end
        end
        return n, first
    end
    -- (the Key Bindings dialog's own calls, which a Vanilla game refuses: run as a Reforged game would, then given back)
    local realVanilla = M.Vanilla
    local function AsReforged(fn, keepMap)
        M.Vanilla = function() return false end
        local ok, why = pcall(fn)
        M.Vanilla = realVanilla
        if not ok then LOG("TEST FAIL as Reforged: " .. tostring(why)) failed = failed + 1 end
        if not keepMap then HK.Changed() end
    end

    -- 1. a clean profile
    local n, first = Dead()
    check("clean profile: no key of the game's own map is dead", n, 0)
    check("clean profile: Esc is the game's own", moho64ui_KeyMapAction('Esc'), GameCmd('Esc'))

    -- 1b. the Hotbuild preset chosen and a key of the player's own bound (the dialog's calls)
    AsReforged(function()
        HK.SetPreset('hotbuild')
        HK.Bind('attack', 'Ctrl-Shift-Z')
    end)
    n, first = Dead()
    LOG("TEST note: Hotbuild preset saved: " .. n .. " dead keys of the game's map" .. (first and (", the first " .. first) or ""))
    if vanilla then
        check("Vanilla, Hotbuild saved: no key of the game's own map is dead", n, 0)
        check("Vanilla, Hotbuild saved: Esc is the game's own", moho64ui_KeyMapAction('Esc'), GameCmd('Esc'))
        check("Vanilla, Hotbuild saved: Tab is the game's own", moho64ui_KeyMapAction('Tab'), GameCmd('Tab'))
    else
        check("Reforged, Hotbuild: Esc is the preset's stop-or-escape", moho64ui_KeyMapAction('Esc') == GameCmd('Esc'), false)
    end
    check("the player's own key Ctrl-Shift-Z is attack", moho64ui_KeyMapAction('Ctrl-Shift-Z'), GameCmd('A') or actions['attack'].action)

    -- 1c. the Alternative hotbuild preset, which leaves A S D F ... free for its letters
    AsReforged(function()
        HK.Reset()
        HK.SetPreset('alternative')
        HK.Bind('attack', 'Ctrl-Shift-Z')
    end)
    n, first = Dead()
    LOG("TEST note: Alternative preset saved: " .. n .. " dead keys of the game's map" .. (first and (", the first " .. first) or ""))
    if vanilla then
        check("Vanilla, Alternative saved: no key of the game's own map is dead", n, 0)
        check("Vanilla, Alternative saved: S is Stop", moho64ui_KeyMapAction('S'), GameCmd('S'))
        check("Vanilla, Alternative saved: A is Attack", moho64ui_KeyMapAction('A'), GameCmd('A'))
    else
        check("Reforged, Alternative: S is left free for its letter", moho64ui_KeyMapAction('S') ~= nil and moho64ui_KeyMapAction('S') == GameCmd('S'), false)
    end
    check("the player's own key Ctrl-Shift-Z is attack", moho64ui_KeyMapAction('Ctrl-Shift-Z'), actions['attack'].action)

    -- 1d. the profile back to a clean one
    AsReforged(function()
        HK.Reset()
        HK.SetPreset('alt')
    end)
    n = Dead()
    check("profile put back: no key of the game's own map is dead", n, 0)

    -- 1e. a saved map that is empty (what an import or a reset can leave): Vanilla has the game's own keys, not the program's alone
    if vanilla then
        Prefs.SetToCurrentProfile('UserKeyMap', {})
        HK.Changed()
        n = Dead()
        check("Vanilla, an empty saved map: no key of the game's own map is dead", n, 0)
        Prefs.SetToCurrentProfile('UserKeyMap', nil)
        HK.Changed()
    end

    -- 3. a lobby's map (made before a game exists, so as a Reforged game, with the debug keys), then the game's start
    AsReforged(function()
        IN_ClearKeyMap()
        IN_AddKeyMapTable(HK.EngineTable(true))
    end, true)
    LOG("TEST note: after the lobby's map Alt-E is " .. tostring(moho64ui_KeyMapAction('Alt-E')))
    HK.GameStart()
    if vanilla then
        check("Vanilla, cheats on: the game's start makes the map again (Alt-E, a Reforged key, is not bound)", moho64ui_KeyMapAction('Alt-E'), nil)
        n = Dead()
        check("Vanilla, cheats on: no key of the game's own map is dead", n, 0)
    else
        check("Reforged, cheats on: Alt-E stays bound", moho64ui_KeyMapAction('Alt-E') ~= nil, true)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
