-- [Q3-keys] (2026-12-11) The Community preset and the Hotbuild preset's keys against the community's key list (its
-- default preset and its hotbuild preset), and the keys of features still to come slotting in by name:
--   1. every key of those lists whose action the game has gives that action (the keys as the game reads them, and the
--      engine's key map); a key whose action the game does not have yet keeps what the game's own keys give there;
--   2. keys pressed as a player presses them: Alt-R (Community) and Ctrl-Alt-R (Hotbuild) the reclaim labels, Ctrl-D
--      (Hotbuild) the land units;
--   3. an action that comes into the game by its name (a key action added while the game runs): onto its key at once,
--      the key pressed runs it; into a map of the player's own too (written before it came), unless the player took
--      it off after it came; a map saved before these keys keeps its own (land units stay on Ctrl-L there);
--   4. the Options' Hotkey Preset and the Key Bindings dialog offer it (its button inside the panel, chosen there).
-- Run by run_test58.ps1 -Callbacks (the test callback TestSpawn). Every check logs "TEST ok ..." or "TEST FAIL ...";
-- the last line is "TEST done: <n> failed".
local failed, oks = 0, 0
local function check(what, got, want)
    if got == want then
        oks = oks + 1
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

-- the lists (keys.md: D the default preset, H the hotbuild preset; our action names)
local community = {
    { 'Alt-R', 'reforged_reclaim_labels' },
    { 'G', 'reforged_distribute_orders' }, { 'Shift-G', 'reforged_distribute_orders_shift' },
    { 'Tab', 'reforged_cycle_templates' }, { 'Shift-Tab', 'reforged_context_template_previous' },
    { 'Alt-Period', 'reforged_select_idle_t1_engineer' },
    { 'Ctrl-Alt-F1', 'reforged_notify_settings' }, { 'Shift-F9', 'reforged_quick_load' }, { 'F12', 'reforged_objectives' },
    -- (and the game's own keys it keeps)
    { 'A', 'attack' }, { 'E', 'reclaim' }, { 'S', 'stop' }, { 'Z', 'pause_unit' }, { 'P', 'patrol' }, { 'M', 'move' },
    { 'Ctrl-K', 'suicide' }, { 'Ctrl-L', 'select_land' }, { 'Comma', 'goto_commander' }, { 'F1', 'toggle_key_bindings' },
}
local hotbuild = {
    { 'Ctrl-D', 'select_land' }, { 'Ctrl-Shift-D', 'select_nearest_land_factory' }, { 'Ctrl-L', nil }, { 'Ctrl-Shift-L', nil },
    { 'Ctrl-Alt-R', 'reforged_reclaim_labels' }, { 'Shift-Z', 'reforged_distribute_orders_shift' },
    { 'Ctrl-Shift-K', 'reforged_self_destruct_instant' }, { 'Shift-Esc', 'reforged_soft_stop' },
    { 'Ctrl-Q', 'reforged_select_fighters' }, { 'F9', 'reforged_network_stats' },
    { 'Alt-Period', 'reforged_select_idle_t1_engineer' }, { 'Ctrl-Alt-F1', 'reforged_notify_settings' },
    { 'Shift-F9', 'reforged_quick_load' }, { 'F12', 'reforged_objectives' },
    { 'Q', 'patrol' }, { 'A', 'reclaim' }, { 'Z', 'reforged_repeat_build' }, { 'Tab', 'pause_unit' },
    { 'Esc', 'reforged_stop_or_escape' }, { 'Shift-Tab', 'add_cam_position' }, { 'Ctrl-Tab', 'rem_cam_position' },
    { 'Ctrl-K', 'suicide' }, { 'I', 'guard' }, { 'O', 'overcharge' },
}

-- a key's name -> moho64ui_Key's arguments
local special = { Esc = 27, Tab = 9, Comma = ',', Period = '.' }
local function KeyArgs(key)
    local parts = {}
    for token in string.gfind(key, '[^-]+') do table.insert(parts, token) end
    local name = table.remove(parts)
    local mods = table.concat(parts, ' ')
    if string.len(name) == 1 then return string.lower(name), mods end
    if special[name] then return special[name], mods end
    local _, _, f = string.find(name, '^F(%d+)$')
    if f then return 341 + tonumber(f), mods end
    return nil
end
local function press(key)
    local code, mods = KeyArgs(key)
    moho64ui_Key(code, mods)
    WaitSeconds(0.4)
end

ForkThread(function()
    WaitSeconds(5)
    local KM = import('/lua/keymap/keymapper.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local KB = import('/lua/ui/dialogs/keybindings.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local keyActions = import('/lua/keymap/keyactions.lua').keyActions
    local before = HK.Preset()
    local actions = KM.GetKeyActions(false)
    local game = {}
    for key, a in KM.RemasterAddOwnKeys(KM.RemasterGameDefaultKeyMap(false)) do game[HK.Normalize(key)] = a end
    local function orders() return HK.Current(false).orders end

    -- what a key should give: the list's action where the game has it, the game's own key otherwise (the hotbuild
    -- preset's moved keys: nothing)
    local function want(key, action, list)
        if action == nil then return nil end
        if actions[action] then return action end
        return game[key]
    end
    local function scan(name, list)
        check(name .. ": chosen", HK.SetPreset(name), true)
        WaitSeconds(0.3)
        local o = orders()
        local engine = KM.GetKeyMappings(false)
        local missing = {}
        for _, e in list do
            local key, action = e[1], e[2]
            local w = want(key, action, list)
            if action and not actions[action] then table.insert(missing, action) end
            check(name .. ": " .. key .. " gives " .. tostring(w), o[key], w)
            -- (the engine's key map: the same console command; a key with a family runs the dispatcher instead)
            if w and not (HK.Current(false).build[key] or HK.Current(false).unit[key]) then
                check(name .. ": the engine's " .. key, engine[key] and engine[key].action, actions[w] and actions[w].action)
            end
        end
        LOG("TEST note: " .. name .. ": actions the game does not have yet: " .. table.concat(missing, ', '))
        local fams = 0
        for _ in HK.Current(false).build do fams = fams + 1 end
        for _ in HK.Current(false).unit do fams = fams + 1 end
        return fams
    end

    -- ([keys112]) a Vanilla game: whatever preset the profile has, every key of the lists gives what the game's own keys
    -- give there, no hotbuild family, and the Options and Key Bindings offer no preset
    if import('/moho64ui/reforged/mode.lua').Vanilla() then
        for name, list in { community = community, hotbuild = hotbuild } do
            HK.SetPreset(name)
            WaitSeconds(0.3)
            local o, wrong = orders(), {}
            for _, e in list do
                if o[e[1]] ~= game[e[1]] then table.insert(wrong, e[1] .. '=' .. tostring(o[e[1]])) end
            end
            check("Vanilla: the profile on " .. name .. ": the game's own keys", table.concat(wrong, ', '), '')
            check("Vanilla: " .. name .. ": no family", next(HK.Current(false).build) == nil and next(HK.Current(false).unit) == nil, true)
        end
        local offered = false
        for _, item in import('/lua/options/options.lua').options.ui.items do
            if item.key == 'reforged_hotkeys' then offered = true end
        end
        check("Vanilla: the Options offer no Hotkey Preset", offered, false)
        KB.CreateUI()
        WaitSeconds(0.5)
        check("Vanilla: Key Bindings opens without preset buttons", tostring(KB.ReforgedKeyState().panel and true) .. ' ' .. tostring(KB.ReforgedKeyState().presetButtons), 'true nil')
        KB.ReforgedKeyClose()
        HK.SetPreset(before)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- 1. the lists
    check("Community: no hotbuild keys", scan('community', community), 0)
    -- (Ctrl-Tab free once the templates key is in the game; the game's own order until then)
    local ctrlTab = 'rem_cam_position'
    if actions['reforged_cycle_templates'] then ctrlTab = nil end
    check("Community: Ctrl-Tab free with the templates key, the game's own without it", orders()['Ctrl-Tab'], ctrlTab)
    check("Community: no action of the game's lost by a key of a feature not there", orders()['Tab'],
        actions['reforged_cycle_templates'] and 'reforged_cycle_templates' or 'next_cam_position')
    local hasHotbuild = rawget(HK, 'Presets') and HK.Presets.hotbuild and true or false
    if hasHotbuild then
        local hbFams = scan('hotbuild', hotbuild)
        check("Hotbuild: its families still on the letters", hbFams > 30, true)
        check("Hotbuild: land units on one key only", table.getn(HK.KeysOf('select_land')), 1)
    else
        LOG("TEST note: this build has no Hotbuild preset: its keys not checked")
    end

    -- 2. pressed: the reclaim labels (the module's toggle counted while the test runs) and the land units
    local cdr = GetArmyAvatars()[1]
    local home = cdr and cdr:GetPosition() or { 100, 0, 100 }
    for i, bp in { 'uel0201', 'uel0201', 'uel0103', 'uea0102' } do
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = home[1] + 10 + i * 6, z = home[3] + 15, count = 1 } }, false)
    end
    WaitSeconds(3)
    local RL = import('/moho64ui/reforged/reclaimlabels.lua')
    local toggle = RL.ToggleAlways
    local toggled = 0
    RL.ToggleAlways = function() toggled = toggled + 1 end
    HK.SetPreset('community')
    WaitSeconds(0.3)
    SelectUnits(nil)
    press('Alt-R')
    check("Community: Alt-R pressed toggles the reclaim labels", toggled, 1)
    HK.SetPreset(hasHotbuild and 'hotbuild' or 'original')
    WaitSeconds(0.3)
    press('Alt-R')
    check((hasHotbuild and "Hotbuild" or "Original") .. ": Alt-R does not", toggled, 1)
    if hasHotbuild then
        press('Ctrl-Alt-R')
        check("Hotbuild: Ctrl-Alt-R pressed toggles the reclaim labels", toggled, 2)
    end
    RL.ToggleAlways = toggle
    SelectUnits(nil)
    if hasHotbuild then
    press('Ctrl-D')
    local sel = GetSelectedUnits() or {}
    local land, other = 0, 0
    for _, u in sel do
        if EntityCategoryContains(categories.LAND * categories.MOBILE, u) then land = land + 1 else other = other + 1 end
    end
    check("Hotbuild: Ctrl-D pressed selects the land units (tanks, artillery), nothing else", land >= 3 and other == 0, true)
    LOG("TEST note: Ctrl-D selected " .. land .. " land units and " .. other .. " others")
    SelectUnits(nil)
    press('Ctrl-L')
    check("Hotbuild: Ctrl-L selects nothing", table.getn(GetSelectedUnits() or {}), 0)
    end

    -- 3. an action coming into the game by its name: the first of these the game does not have yet
    HK.SetPreset('community')
    WaitSeconds(0.3)
    local landing = nil
    for _, e in { { 'reforged_cycle_templates', 'Tab' }, { 'reforged_objectives', 'F12' }, { 'reforged_quick_load', 'Shift-F9' } } do
        if not actions[e[1]] then landing = e break end
    end
    if not landing then
        LOG("TEST note: every action of these keys is in the game: nothing to land")
    else
        local name, key = landing[1], landing[2]
        local templates = name == 'reforged_cycle_templates'
        local function land()
            keyActions[name] = { action = 'UI_Lua import("/moho64ui/reforged/hotkeys.lua").Last = { landed = "' .. key .. '" }', category = 'orders' }
            HK.Changed()
            WaitSeconds(0.3)
        end
        local function leave()
            keyActions[name] = nil
            HK.Changed()
            WaitSeconds(0.3)
        end
        land()
        check("landed: " .. name .. " on " .. key, orders()[key], name)
        if templates then check("landed: Ctrl-Tab free with it", orders()['Ctrl-Tab'], nil) end
        HK.Last = {}
        press(key)
        check("landed: " .. key .. " pressed runs it", HK.Last.landed, key)
        leave()
        check("gone again: " .. key .. " as the game gives it", orders()[key], game[key])
        -- a map of the player's own, written before it came
        check("a key of the player's own", HK.Bind('reforged_attack_move', 'Ctrl-Shift-J'), true)
        check("the player's own map is saved", type(Prefs.GetFromCurrentProfile('UserKeyMap')), 'table')
        land()
        check("landed into the player's map: " .. key, orders()[key], name)
        if templates then check("landed into the player's map: Ctrl-Tab free", orders()['Ctrl-Tab'], nil) end
        check("the player's own key kept", orders()['Ctrl-Shift-J'], 'reforged_attack_move')
        check("taken off by the player", HK.Unbind(name), true)
        check("then off", orders()[key], nil)
        HK.Changed()
        WaitSeconds(0.3)
        check("and it stays off", orders()[key], nil)
        HK.Reset()
        WaitSeconds(0.3)
        check("Reset: on its key again", orders()[key], name)
        check("Reset: the player's own key gone", orders()['Ctrl-Shift-J'], nil)
        leave()
        HK.Reset()
        WaitSeconds(0.3)
    end
    -- a map saved before these keys (Hotbuild as ui-57 had it: land units on Ctrl-L)
    if hasHotbuild then
    HK.SetPreset('hotbuild')
    WaitSeconds(0.3)
    local old = {}
    for key, a in orders() do old[key] = a end
    old['Ctrl-D'], old['Ctrl-Shift-D'], old['Ctrl-Alt-R'] = nil, nil, nil
    old['Ctrl-L'], old['Ctrl-Shift-L'] = 'select_land', 'select_nearest_land_factory'
    Prefs.SetToCurrentProfile('UserKeyMap', old)
    local r = Prefs.GetFromCurrentProfile('ReforgedHotkeys') or {}
    if r.presets and r.presets.hotbuild then r.presets.hotbuild.seenOrders = nil end
    Prefs.SetToCurrentProfile('ReforgedHotkeys', r)
    HK.Changed()
    WaitSeconds(0.3)
    check("an older saved map: land units stay on Ctrl-L", orders()['Ctrl-L'], 'select_land')
    check("an older saved map: Ctrl-D not taken", orders()['Ctrl-D'], nil)
    check("an older saved map: the reclaim labels come onto the free Ctrl-Alt-R", orders()['Ctrl-Alt-R'], 'reforged_reclaim_labels')
    HK.Reset()
    WaitSeconds(0.3)
    check("Reset: land units on Ctrl-D", orders()['Ctrl-D'], 'select_land')
    end

    -- 4. the Options and Key Bindings
    local offered = false
    for _, item in import('/lua/options/options.lua').options.ui.items do
        if item.key == 'reforged_hotkeys' then
            for _, st in (item.custom and item.custom.states) or {} do
                if st.key == 'community' then offered = st.text end
            end
        end
    end
    check("the Options' Hotkey Preset offers it", offered, 'Community')
    KB.CreateUI()
    WaitSeconds(0.5)
    local st = KB.ReforgedKeyState()
    local buttons = st.presetButtons or {}
    local n = table.getn(buttons)
    local mine = nil
    for _, b in buttons do if b.preset == 'community' then mine = b end end
    check("Key Bindings: every preset's button", n, table.getn(HK.PresetOrder))
    check("Key Bindings: its button", mine and mine.label and mine.label:GetText(), 'Community')
    LOG("TEST note: the last button ends at " .. tostring(buttons[n] and buttons[n].Right()) .. ", the panel at " .. tostring(st.panel and st.panel.Right()))
    check("Key Bindings: every button inside the panel", buttons[n] and st.panel and buttons[n].Right() <= st.panel.Right() - 8, true)
    if mine then mine:OnClick() end
    WaitSeconds(0.3)
    check("Key Bindings: chosen there", HK.Preset(), 'community')
    check("Key Bindings: in the Options' value", Prefs.GetOption('reforged_hotkeys'), 'community')
    local lit = nil
    for _, b in buttons do if b.lit then lit = b.preset end end
    check("Key Bindings: its button lit", lit, 'community')
    local byAction = {}
    for _, line in KB.ReforgedKeyLines() do if line.action then byAction[line.action] = line end end
    check("Key Bindings: the reclaim labels on Alt-R", byAction['reforged_reclaim_labels'] and byAction['reforged_reclaim_labels'].keys, 'Alt + R')
    KB.ReforgedKeyClose()
    WaitSeconds(0.3)

    HK.SetPreset(before)
    LOG("TEST done: " .. failed .. " failed")
end)
