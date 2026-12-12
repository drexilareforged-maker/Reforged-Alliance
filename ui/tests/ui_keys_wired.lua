-- [Q3-ui2] (2026-12-12) The Reforged interface key actions whose feature came in the ui3 patches, through the real key path
-- (ui.md F-ui-062, F-ui-070, F-ui-082, F-ui-088; keys-reserved.md): reforged_objectives (F12), reforged_notify_settings
-- (Ctrl-Alt-F1), reforged_fabricator_panel, reforged_weapon_ranges_all, reforged_intel_ranges_all (no key in any preset).
--   1. each is a key action of the game's Interface heading, Reforged only, with a description and a console command that
--      calls the feature's own entry point;
--   2. the presets: F12 and Ctrl-Alt-F1 on the Community, Hotbuild and Alternative presets, on none of the others'
--      own keys; the other three on no key in any preset (the keys the player gives them are kept, see key_presets);
--   3. keys pressed as a player presses them: F12 opens the Scenario window and F12 again closes it; Ctrl-Alt-F1 opens
--      the Notify screen and again closes it;
--   4. the three unbound ones run through their console command: the fabricator panel's switch turns over and back, the
--      weapon set and the intel set go on, then the weapon set off again with the intel set staying on.
-- In a Vanilla game (-Options ReforgedMode=vanilla): none of the five is a key action, and F12 and Ctrl-Alt-F1 give nothing.
-- Run by run_test58.ps1 -ThreeArmies -Callbacks. Every check logs "TEST ok ..." or "TEST FAIL ...";
-- the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

local names = {
    'reforged_objectives', 'reforged_notify_settings', 'reforged_fabricator_panel',
    'reforged_weapon_ranges_all', 'reforged_intel_ranges_all',
}
local keyOf = { reforged_objectives = 'F12', reforged_notify_settings = 'Ctrl-Alt-F1' }
local entry = {
    reforged_objectives = '/moho64ui/reforged/scenario.lua',
    reforged_notify_settings = '/moho64ui/reforged/notifyscreen.lua',
    reforged_fabricator_panel = '/moho64ui/reforged/fabpanel.lua',
    reforged_weapon_ranges_all = '/lua/ui/game/multifunction.lua',
    reforged_intel_ranges_all = '/lua/ui/game/multifunction.lua',
}

-- a key's name -> moho64ui_Key's arguments
local function KeyArgs(key)
    local parts = {}
    for token in string.gfind(key, '[^-]+') do table.insert(parts, token) end
    local name = table.remove(parts)
    local mods = table.concat(parts, ' ')
    local _, _, f = string.find(name, '^F(%d+)$')
    if f then return 341 + tonumber(f), mods end
    return nil
end
local function press(key)
    local code, mods = KeyArgs(key)
    moho64ui_Key(code, mods)
    WaitSeconds(0.5)
end

ForkThread(function()
    WaitSeconds(5)
    local KM = import('/lua/keymap/keymapper.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local descriptions = import('/lua/keymap/keydescriptions.lua').keyDescriptions
    local raw = import('/lua/keymap/keyactions.lua').keyActions
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    local actions = KM.GetKeyActions(false)
    local before = HK.Preset()

    -- 1. the actions
    if vanilla then
        local any = nil
        for _, n in names do
            if actions[n] then any = n end
        end
        check("Vanilla: none of the five is a key action", any, nil)
        for _, p in { 'community', 'hotbuild' } do
            HK.SetPreset(p)
            WaitSeconds(0.3)
            local o = HK.Current(false).orders
            check("Vanilla: " .. p .. ": F12 gives nothing of ours", o['F12'] == 'reforged_objectives', false)
            check("Vanilla: " .. p .. ": Ctrl-Alt-F1 gives nothing of ours", o['Ctrl-Alt-F1'] == 'reforged_notify_settings', false)
        end
        HK.SetPreset(before)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    for _, n in names do
        local k = actions[n]
        check(n .. ": a key action", k ~= nil, true)
        check(n .. ": Interface heading", k and k.category, 'ui')
        check(n .. ": Reforged only", raw[n] and raw[n].reforgedOnly, true)
        check(n .. ": has a description", descriptions[n] ~= nil and descriptions[n] ~= '', true)
        local want = 'import("' .. entry[n] .. '")'
        check(n .. ": calls the feature's own module", k and k.action and string.find(k.action, want, 1, true) ~= nil, true)
    end

    -- 2. the presets
    local onKey = { community = true, hotbuild = true, alternative = true }
    for _, p in { 'original', 'community', 'hotbuild', 'alternative', 'single', 'alt' } do
        check(p .. ": chosen", HK.SetPreset(p), true)
        WaitSeconds(0.3)
        local o = HK.Current(false).orders
        for _, n in names do
            local key = keyOf[n]
            local got = nil
            for k, a in o do
                if a == n then got = k end
            end
            if key and onKey[p] then
                check(p .. ": " .. n .. " on " .. key, got, key)
            elseif not key then
                check(p .. ": " .. n .. " on no key", got, nil)
            end
        end
    end

    -- 3. keys pressed
    check("community: chosen", HK.SetPreset('community'), true)
    WaitSeconds(0.3)
    local scenario = import(entry.reforged_objectives)
    local notify = import(entry.reforged_notify_settings)
    check("the Scenario window is closed at first", scenario.IsOpen(), false)
    press('F12')
    check("F12 opens the Scenario window", scenario.IsOpen(), true)
    press('F12')
    check("F12 again closes it", scenario.IsOpen(), false)
    check("the Notify screen is closed at first", notify.IsOpen(), false)
    press('Ctrl-Alt-F1')
    check("Ctrl-Alt-F1 opens the Notify screen", notify.IsOpen(), true)
    press('Ctrl-Alt-F1')
    check("Ctrl-Alt-F1 again closes it", notify.IsOpen(), false)
    check("hotbuild: chosen", HK.SetPreset('hotbuild'), true)
    WaitSeconds(0.3)
    press('F12')
    check("hotbuild: F12 opens the Scenario window", scenario.IsOpen(), true)
    press('F12')
    check("hotbuild: F12 again closes it", scenario.IsOpen(), false)

    -- 4. the unbound three, by their console command
    local function run(n)
        ConExecute(actions[n].action)
        WaitSeconds(0.3)
    end
    local function opt() return Prefs.GetOption('reforged_fabricator_panel') end
    local was = opt()
    run('reforged_fabricator_panel')
    check("fabricator panel: the switch turned over", opt() ~= was, true)
    run('reforged_fabricator_panel')
    check("fabricator panel: and back", opt(), was)

    local MF = import('/lua/ui/game/multifunction.lua')
    local weapon = { 'defense', 'antinavy', 'miscellaneous', 'antiair', 'directfire', 'indirectfire' }
    local intel = { 'counterintel', 'omni', 'radar', 'sonar' }
    local function State(set)
        local f = Prefs.GetFromCurrentProfile('activeFilters') or {}
        local n = 0
        for _, k in set do if f[k] then n = n + 1 end end
        return n
    end
    local w0, i0 = State(weapon), State(intel)
    -- start from nothing on
    if w0 > 0 then run('reforged_weapon_ranges_all') end
    if i0 > 0 then run('reforged_intel_ranges_all') end
    check("ranges: weapon set off at the start", State(weapon), 0)
    check("ranges: intel set off at the start", State(intel), 0)
    run('reforged_weapon_ranges_all')
    check("weapon ranges all: the six are on", State(weapon), 6)
    check("weapon ranges all: no intel", State(intel), 0)
    run('reforged_intel_ranges_all')
    check("intel ranges all: the four are on", State(intel), 4)
    check("intel ranges all: the weapon set stays on", State(weapon), 6)
    run('reforged_weapon_ranges_all')
    check("weapon ranges all again: the set is off", State(weapon), 0)
    check("weapon ranges all again: the intel set stays on", State(intel), 4)
    run('reforged_intel_ranges_all')
    check("intel ranges all again: the set is off", State(intel), 0)
    check("the last press is remembered", MF.ReforgedRangesLast, 'off')

    HK.SetPreset(before)
    LOG("TEST done: " .. failed .. " failed")
end)
