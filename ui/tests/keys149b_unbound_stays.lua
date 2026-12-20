-- [keys149b] (2026-12-19, ui-73 finding A of the integrator) a game key the player UNBOUND on purpose (Key Bindings, Unbind;
-- Self-Destruct on Ctrl-K is the one players asked to remove, PR-66) stays unbound in a Vanilla game too. keys149 made a Vanilla
-- game take the game's own default keys as the ground with the player's saved keys on top, which brought such a key back.
-- A game (-Options 'ReforgedMode=vanilla' for the Vanilla run; both run the same file; a scratch profile). The Key Bindings
-- dialog's own calls (Unbind, Bind, SetPreset, Reset) are made as a Reforged game does them, then:
--   1. after Unbind of one game action, with a Reforged preset chosen (Reforged (Alt), Hotbuild, Alternative), the keys of
--      that action (and its Shift twin) are dead in Vanilla and every other key of the game's own map still works (the
--      keys149 rule: what a preset moved or left free works);
--   2. Self-Destruct (Ctrl-K, a program's own action) unbound in the dialog stays unbound in both modes;
--   3. Reset gives every key back; a key bound by the player to another action is kept;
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
    local vanilla = M.Vanilla()
    LOG("TEST note: this game is " .. (vanilla and "Vanilla" or "Reforged"))
    local actions = KM.GetKeyActions(false)
    local game = KM.RemasterGameDefaultKeyMap(false)
    local function GameCmd(key)
        local a = game[key] and actions[game[key]]
        return a and a.action
    end
    -- the actions of the game's own map whose keys do nothing now ("a, b, c"), and how many keys that is
    local function Dead()
        local set, list, n = {}, {}, 0
        for key, action in game do
            if GameCmd(key) and moho64ui_KeyMapAction(key) == nil then
                n = n + 1
                if not set[action] then set[action] = true; table.insert(list, action) end
            end
        end
        table.sort(list)
        return list, n
    end
    -- only `action` (or its Shift twin) may be dead
    local function OnlyDead(action)
        local list, n = Dead()
        local extra = {}
        for _, a in list do
            if a ~= action and a ~= 'shift_' .. action then table.insert(extra, a) end
        end
        return table.concat(extra, ","), n, table.concat(list, ",")
    end
    local realVanilla = M.Vanilla
    local function AsReforged(fn)
        M.Vanilla = function() return false end
        local ok, why = pcall(fn)
        M.Vanilla = realVanilla
        if not ok then LOG("TEST FAIL as Reforged: " .. tostring(why)) failed = failed + 1 end
        HK.Changed()
    end

    -- (whether the preset gives the action a key: where it does not, Unbind has nothing to take off, and the game's own key
    -- stays, as keys149 has it: a key a preset moved or left free works in Vanilla)
    local function Gives(preset, action)
        local given = false
        AsReforged(function()
            for _, a in HK.DefaultOrders(preset, false) do if a == action then given = true end end
        end)
        return given
    end
    for _, preset in { 'alt', 'hotbuild', 'alternative' } do
        for _, action in { 'repair', 'attack', 'suicide' } do
            local gives = Gives(preset, action)
            AsReforged(function() HK.Reset(); HK.SetPreset(preset); HK.Unbind(action) end)
            local extra, n, all = OnlyDead(action)
            LOG("TEST note: " .. preset .. ", Unbind " .. action .. " (the preset " .. (gives and "gives" or "does not give") .. " it a key): " .. n .. " dead keys: " .. all)
            if vanilla then
                check(preset .. ", " .. action .. " unbound: no other key of the game's own map is dead", extra, "")
                check(preset .. ", " .. action .. " unbound: its keys are " .. (gives and "dead" or "the game's own"), n > 0, gives)
            elseif gives then
                check(preset .. ", " .. action .. " unbound (Reforged): the action is on no key", KM.GetCurrentKeyBinding(action), false)
            end
        end
    end

    -- Reset gives them back
    AsReforged(function() HK.Reset(); HK.SetPreset('alternative'); HK.Unbind('suicide'); HK.Unbind('repair') end)
    AsReforged(function() HK.Reset() end)
    local list, n = Dead()
    if vanilla then check("after Reset: no key of the game's own map is dead", n, 0) end
    check("after Reset: Ctrl-K is Self-Destruct", moho64ui_KeyMapAction('Ctrl-K') ~= nil, true)

    -- a key of the player's own on another action, and an unbound one beside it
    AsReforged(function() HK.Reset(); HK.SetPreset('alternative'); HK.Unbind('repair'); HK.Bind('attack', 'Ctrl-Shift-Z') end)
    check("player's key Ctrl-Shift-Z is attack, repair unbound beside it", moho64ui_KeyMapAction('Ctrl-Shift-Z'), actions['attack'].action)
    if vanilla then
        local extra = OnlyDead('repair')
        check("Vanilla: only repair is dead beside the player's own key", extra, "")
    end
    AsReforged(function() HK.Reset(); HK.SetPreset('alt') end)
    LOG("TEST done: " .. failed .. " failed")
end)
