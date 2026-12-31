-- Reforged's hotkey presets and the player's own keys (ours, 2026-12-09; /moho64ui/reforged/hotkeys.lua, hotbuild.lua,
-- our hooks of keymapper.lua and of the Key Bindings dialog): the default preset Reforged (Alt) with today's Alt keys,
-- Reforged (single key) with a plain letter that builds while the selection can build its family and gives its order
-- otherwise (the displaced orders on Alt and the letter), the factories' unit families (Shift: 5) and the upgrades,
-- the Original preset, the player's own keys through the dialog (the capture with what a key would change, a family
-- on an order's key, an order on a family's key), each preset keeping its own changes, Reset, the build icons' keys at
-- once, chat and the rename box (nothing fires), an observer, and (with -Options 'ReforgedMode=vanilla') a Vanilla
-- game: none of it there. Run by tools/reforged_tests.ps1 -Test reforged_hotkeys.lua: Seton's Clutch, 1 the player
-- (UEF), 2 an allied Reforged AI, 3 an enemy Rush AI; cheats on; the test callback TestSpawn. Every check logs
-- "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function has(text, part)
    return type(text) == 'string' and string.find(text, part, 1, true) ~= nil
end
local function ours(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end
local function joined(list)
    return table.concat(list or {}, ',')
end

ForkThread(function()
    WaitSeconds(5)
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    local vanilla = options.ReforgedMode == 'vanilla'
    local KM = import('/lua/keymap/keymapper.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local HB = import('/moho64ui/reforged/hotbuild.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local KB = import('/lua/ui/dialogs/keybindings.lua')
    local C = import('/lua/ui/game/construction.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local actions = KM.GetKeyActions()
    local reclaim = actions['reclaim'] and actions['reclaim'].action
    local function mode()
        local m = CM.GetCommandMode()
        if not (m and m[1]) then return 'none' end
        return tostring(m[1]) .. ' ' .. tostring(m[2] and m[2].name)
    end
    local function dispatches(key)
        return has(moho64ui_KeyMapAction(key), 'reforged/hotkeys.lua")') and has(moho64ui_KeyMapAction(key), '.Key("' .. key .. '")')
    end
    local function press(char, mods)
        HK.Last = {}
        moho64ui_Key(char, mods or '')
        WaitSeconds(0.2)
        return HK.Last
    end
    local function buildTab()
        if C.controls and C.controls.constructionTab then C.controls.constructionTab:SetCheck(true) end
        WaitSeconds(0.5)
    end
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local home = cdr:GetPosition()
    GetCamera('WorldCamera'):SnapTo(home, nil, 90)
    WaitSeconds(2)

    if vanilla then
        -- V. A Vanilla game: the game's own keys, no preset, no family, nothing in the Options or Key Bindings
        check("Vanilla: Alt-E is not bound", moho64ui_KeyMapAction('Alt-E'), nil)
        check("Vanilla: E is Reclaim", moho64ui_KeyMapAction('E'), reclaim)
        check("Vanilla: no hotbuild key action", actions['reforged_hotbuild_extractor'] == nil and actions['reforged_hotunit_direct'] == nil, true)
        check("Vanilla: the current key map has no family", KM.GetCurrentKeyMap()['Alt-E'], nil)
        local items = {}
        for _, item in import('/lua/options/options.lua').options.ui.items do items[item.key] = true end
        check("Vanilla: the Options offer no Hotkey Preset", items['reforged_hotkeys'], nil)
        check("Vanilla: nor the Key Bindings button", items['reforged_key_bindings'], nil)
        KB.CreateUI()
        WaitSeconds(0.5)
        local st = KB.ReforgedKeyState()
        check("Vanilla: Key Bindings opens", st.panel ~= false and st.panel ~= nil, true)
        check("Vanilla: without preset buttons", st.presetButtons, nil)
        local lines = KB.ReforgedKeyLines()
        local fam = 0
        for _, line in lines do if line.action and HB.Family(line.action) then fam = fam + 1 end end
        check("Vanilla: no family in its list", fam, 0)
        check("Vanilla: its list has the game's keys", table.getn(lines) > 20, true)
        check("Vanilla: a preset cannot be chosen there", KB.ReforgedKeyPreset('single'), false)
        KB.ReforgedKeyClose()
        -- (the profile's preset set to single key even so: this game keeps the game's keys)
        HK.SetPreset('single')
        WaitSeconds(0.3)
        check("Vanilla: with the profile on single key, E is still Reclaim", moho64ui_KeyMapAction('E'), reclaim)
        check("Vanilla: and Alt-E still not bound", moho64ui_KeyMapAction('Alt-E'), nil)
        SelectUnits({ cdr })
        WaitSeconds(0.5)
        press('e', 'Alt')
        check("Vanilla: Alt-E with the commander places nothing", mode() == 'build ueb1103', false)
        CM.EndCommandMode(true)
        local last = press('e')
        check("Vanilla: E with the commander is Reclaim", mode(), 'order RULEUCC_Reclaim')
        CM.EndCommandMode(true)
        buildTab()
        local keys = C.ReforgedBuildKeys()
        check("Vanilla: no build icon shows a key", next(keys), nil)
        check("Vanilla: no label for the extractor", HB.KeyFor('ueb1103'), nil)
        SelectUnits(nil)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- the units to try the keys on: a land factory, a tank, two tech 1 extractors
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb0101', army = 1, x = home[1] - 18, z = home[3] + 12, count = 1 } }, false)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0201', army = 1, x = home[1] + 10, z = home[3] - 12, count = 1 } }, false)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb1103', army = 1, x = home[1] + 20, z = home[3] + 6, count = 2, dx = 0, dz = 8 } }, false)
    WaitSeconds(2)
    local factory = ours('STRUCTURE FACTORY LAND TECH1')[1]
    local tank = ours('MOBILE LAND DIRECTFIRE TECH1')[1]
    for _, u in ours('MOBILE LAND DIRECTFIRE TECH1') do
        if u:GetBlueprint().BlueprintId == 'uel0201' then tank = u end
    end
    local mexes = ours('STRUCTURE MASSEXTRACTION TECH1')
    check("the units to try the keys on", factory ~= nil and tank ~= nil and table.getn(mexes) >= 2, true)
    if not (factory and tank and mexes[2]) then
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- 1. the default preset, Reforged (Alt): today's keys where they were
    check("the default preset is Reforged (Alt)", HK.Preset(), 'alt')
    -- ([keys112]) this game has cheats on (for the test callbacks): then the game's debug keys win where they are, on
    -- purpose, and this preset, which takes only free keys, leaves Alt-Q to one. Everything below is a game without cheats:
    -- the key map made again without the debug keys, as such a game's start makes it
    check("cheats on: a debug key wins over the family on Alt-Q", string.find(tostring(HK.Current().orders['Alt-Q']), '^debug_') ~= nil
        and HK.Current().unit['Alt-Q'] == nil, true)
    HK.EngineTable(false)
    HK.Changed()
    WaitSeconds(0.3)
    local map = KM.GetCurrentKeyMap()
    check("Alt-E the extractor's", map['Alt-E'], 'reforged_hotbuild_extractor')
    check("Alt-F the land factory's", map['Alt-F'], 'reforged_hotbuild_land')
    check("Alt-R power's", map['Alt-R'], 'reforged_hotbuild_power')
    check("Alt-Q the engineer's (factories)", map['Alt-Q'], 'reforged_hotbuild_engineer')
    check("Alt-U the upgrade's", map['Alt-U'], 'reforged_hotbuild_upgrade')
    check("E is still Reclaim in the map", map['E'], 'reclaim')
    check("the engine: Alt-E goes to the keys' dispatcher", dispatches('Alt-E'), true)
    check("the engine: Shift-Alt-E too", dispatches('Shift-Alt-E'), true)
    check("the engine: E is Reclaim", moho64ui_KeyMapAction('E'), reclaim)
    check("the engine: Alt-L is still the life bars", moho64ui_KeyMapAction('Alt-L'), actions['toggle_lifebars'] and actions['toggle_lifebars'].action)
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    local last = press('e', 'Alt')
    check("Alt-E pressed with the commander: placing a tech 1 extractor", mode(), 'build ueb1103')
    check("(the dispatcher built)", last.did, 'build')
    CM.EndCommandMode(true)
    press('e')
    check("E pressed with the commander: Reclaim", mode(), 'order RULEUCC_Reclaim')
    CM.EndCommandMode(true)
    HB.Press('reforged_hotbuild_extractor')
    check("the old key action itself still places it (section 9 of reforged_qol)", mode(), 'build ueb1103')
    CM.EndCommandMode(true)
    SelectUnits({ factory })
    WaitSeconds(0.5)
    last = press('q', 'Alt')
    check("Alt-Q with a land factory queues an engineer", last.did .. ' ' .. tostring(HB.State.built) .. ' ' .. tostring(HB.State.count), 'unit uel0105 1')
    SelectUnits({ mexes[2] })
    WaitSeconds(0.5)
    last = press('u', 'Alt')
    check("Alt-U with a tech 1 extractor upgrades it", tostring(last.did) .. ' ' .. tostring(HB.State.built) .. ' ' .. tostring(HB.State.upgrade), 'build ueb1202 true')
    WaitSeconds(0.3)

    -- 2. Reforged (single key), chosen in Key Bindings; saved with the Options' Hotkey Preset
    SelectUnits({ cdr })
    WaitSeconds(0.3)
    KB.CreateUI()
    WaitSeconds(0.5)
    local st = KB.ReforgedKeyState()
    check("Key Bindings opens with every preset", st.presetButtons and table.getn(st.presetButtons), table.getn(HK.PresetOrder))
    local lines = KB.ReforgedKeyLines()
    check("its list starts with the buildings' families", lines[1] and lines[1].type == 'header' and lines[1].text, 'Hotbuild: buildings (engineers and commanders)')
    local headers = {}
    for _, line in lines do if line.type == 'header' then table.insert(headers, line.text) end end
    check("then the factories' units", headers[2], 'Hotbuild: units (factories)')
    check("the single-key preset chosen there", KB.ReforgedKeyPreset('single'), true)
    check("the preset now", HK.Preset(), 'single')
    check("and in the Options' value", Prefs.GetOption('reforged_hotkeys'), 'single')
    local lit = {}
    for _, b in st.presetButtons or {} do if b.lit then table.insert(lit, b.preset) end end
    check("its button lit", joined(lit), 'single')
    local byAction = {}
    for _, line in KB.ReforgedKeyLines() do if line.action then byAction[line.action] = line end end
    check("Key Bindings: Reclaim on E (with a family: *) and on Alt-E", byAction['reclaim'] and byAction['reclaim'].keys, 'E*, Alt + E')
    check("Key Bindings: the tank family on D", byAction['reforged_hotunit_direct'] and byAction['reforged_hotunit_direct'].keys, 'D')
    check("Key Bindings: Build Mode moved to Alt-B", byAction['toggle_build_mode'] and byAction['toggle_build_mode'].keys, 'B*, Alt + B')
    KB.ReforgedKeyClose()
    WaitSeconds(0.3)
    check("the engine: E goes to the dispatcher", dispatches('E'), true)
    check("the engine: Shift-E too", dispatches('Shift-E'), true)
    check("the engine: Alt-E is Reclaim", moho64ui_KeyMapAction('Alt-E'), reclaim)
    check("the engine: Shift-Alt-E is Reclaim with Shift", moho64ui_KeyMapAction('Shift-Alt-E'), actions['shift_reclaim'] and actions['shift_reclaim'].action)
    check("the engine: Alt-R is Repair", moho64ui_KeyMapAction('Alt-R'), actions['repair'] and actions['repair'].action)
    check("the engine: Alt-T is Track Unit", moho64ui_KeyMapAction('Alt-T'), actions['track_unit'] and actions['track_unit'].action)
    check("the engine: Alt-B is Build Mode", moho64ui_KeyMapAction('Alt-B'), actions['toggle_build_mode'] and actions['toggle_build_mode'].action)
    check("the engine: S is still Stop", moho64ui_KeyMapAction('S'), actions['stop'] and actions['stop'].action)
    check("the engine: A is still Attack", moho64ui_KeyMapAction('A'), actions['attack'] and actions['attack'].action)
    check("the engine: Alt-F has no family any more", moho64ui_KeyMapAction('Alt-F'), actions['ferry'] and actions['ferry'].action)
    -- the commander: a plain E places an extractor, Alt-E reclaims; the order buttons show the keys that give them now
    SelectUnits(nil)
    WaitSeconds(0.3)
    SelectUnits({ cdr })
    WaitSeconds(1)
    local olabels = import('/lua/ui/game/orders.lua').ReforgedKeyLabels()
    check("single key: the commander's Reclaim button shows A+E (E builds for it)", olabels['RULEUCC_Reclaim'], 'A+E')
    check("its Repair button A+R", olabels['RULEUCC_Repair'], 'A+R')
    check("its Move button M", olabels['RULEUCC_Move'], 'M')
    last = press('e')
    check("E with the commander: placing a tech 1 extractor", mode(), 'build ueb1103')
    check("(built, not the order)", last.did, 'build')
    CM.EndCommandMode(true)
    press('e', 'Alt')
    check("Alt-E with the commander: Reclaim", mode(), 'order RULEUCC_Reclaim')
    CM.EndCommandMode(true)
    last = press('e', 'Shift')
    check("Shift-E with the commander: placing it too (Shift keeps placing)", mode(), 'build ueb1103')
    CM.EndCommandMode(true)
    -- the tank builds nothing: a plain R repairs, E reclaims, as the letters always did
    SelectUnits({ tank })
    WaitSeconds(0.5)
    last = press('r')
    check("R with a tank (nothing to build): the key's order, Repair", tostring(last.did) .. ' ' .. tostring(last.action), 'order repair')
    CM.EndCommandMode(true)
    last = press('d')
    check("D with a tank: Dive (its order)", tostring(last.did) .. ' ' .. tostring(last.action), 'order dive')
    -- 3. the factory's keys: E an engineer, Shift-E five, D a tank and again the next tank
    SelectUnits({ factory })
    WaitSeconds(0.5)
    last = press('e')
    check("E with a land factory: an engineer queued", tostring(last.did) .. ' ' .. tostring(HB.State.built) .. ' ' .. tostring(HB.State.count), 'unit uel0105 1')
    last = press('e', 'Shift')
    check("Shift-E: five of them", tostring(last.did) .. ' ' .. tostring(HB.State.built) .. ' ' .. tostring(HB.State.count), 'unit uel0105 5')
    WaitSeconds(2.2)
    last = press('d')
    local first = HB.State.built
    last = press('d')
    local second = HB.State.built
    LOG("TEST note: D twice at a land factory: " .. tostring(first) .. ", then " .. tostring(second))
    check("D: the heaviest tech 1 tank first", first, 'uel0201')
    check("D again within 2 s: the next of the family", second ~= nil and second ~= first, true)
    WaitSeconds(1.5)
    local queued = {}
    for _, o in GetQueueOrders(factory) or {} do queued[o.id] = (queued[o.id] or 0) + (o.count or 0) end
    local qlist = {}
    for id, n in queued do table.insert(qlist, id .. '*' .. n) end
    table.sort(qlist)
    LOG("TEST note: the factory's queue " .. joined(qlist))
    check("the factory's queue: seven engineers (Alt-Q's one, E's one, Shift-E's five)", queued['uel0105'], 7)
    check("and the tank", queued['uel0201'], 1)
    -- the build icons show the factory's keys
    buildTab()
    local keys = C.ReforgedBuildKeys()
    check("the tank's icon shows D", keys['uel0201'], 'D')
    check("the engineer's icon shows E", keys['uel0105'], 'E')
    -- 4. an upgrade by the family's key: E with a tech 1 extractor
    SelectUnits({ mexes[1] })
    WaitSeconds(0.5)
    last = press('e')
    check("E with a tech 1 extractor: its upgrade", tostring(last.did) .. ' ' .. tostring(HB.State.built) .. ' ' .. tostring(HB.State.upgrade), 'build ueb1202 true')
    WaitSeconds(1.5)
    local focus = mexes[1]:GetFocus()
    LOG("TEST note: the extractor's focus " .. tostring(focus and focus:GetBlueprint().BlueprintId) .. ", idle " .. tostring(mexes[1]:IsIdle()))
    check("the extractor is upgrading", (focus ~= nil) or not mexes[1]:IsIdle(), true)

    -- 5. the build icons' keys with the commander, and a key of the player's own through the dialog: the extractor
    -- family on L (Launch Tactical's key), pressed in the capture; then Patrol on K (the missile family's key)
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    buildTab()
    keys = C.ReforgedBuildKeys()
    check("the extractor's icon shows E", keys['ueb1103'], 'E')
    check("the land factory's icon shows F", keys['ueb0101'], 'F')
    local c1 = HK.Conflicts('reforged_hotbuild_extractor', 'G')
    check("a family on another family's key: what it would build instead", has(c1[1], 'G builds ') and has(c1[1], 'instead'), true)
    local c2 = HK.Conflicts('patrol', 'M')
    check("an order on another order's key: what it would give instead", has(c2[1], 'M gives ') and has(c2[1], 'instead'), true)
    local c3 = HK.Conflicts('patrol', 'K')
    check("an order on a family's key: the family first, the order otherwise", has(c3[1], 'K builds ') and has(c3[1], 'otherwise'), true)
    check("a free key: nothing to say", table.getn(HK.Conflicts('patrol', 'Ctrl-Alt-J')), 0)
    KB.CreateUI()
    WaitSeconds(0.5)
    check("the extractor's line chosen", KB.ReforgedKeySelect('reforged_hotbuild_extractor'), true)
    check("Assign Key opens the capture", KB.ReforgedKeyAssign(), true)
    WaitSeconds(0.2)
    moho64ui_Key('l')
    WaitSeconds(0.2)
    st = KB.ReforgedKeyState()
    check("the capture took the key pressed", st.capture and st.capture.key, 'L')
    local said = st.capture and st.capture.lines or {}
    LOG("TEST note: the capture says: " .. table.concat(said, ' | '))
    check("and says the key's order stays for when nothing of the family can be built", has(said[1], 'L gives ') and has(said[1], 'it still will'), true)
    check("in plain words: the family's own name", has(said[1], 'cannot build Mass extractor.'), true)
    check("nothing was ordered meanwhile", mode(), 'none')
    moho64ui_Key(13)
    WaitSeconds(0.3)
    check("Enter: done, the capture gone", KB.ReforgedKeyState().capture, false)
    check("the extractor family on L now", joined(HK.KeysOf('reforged_hotbuild_extractor')), 'L')
    check("L is still Launch Tactical for the rest", HK.Current().orders['L'], 'launch_tactical')
    keys = C.ReforgedBuildKeys()
    check("the extractor's icon shows L at once", keys['ueb1103'], 'L')
    KB.ReforgedKeySelect('patrol')
    KB.ReforgedKeyAssign()
    local c4 = KB.ReforgedKeyCaptureKey('K')
    check("Patrol on K: the capture says the family stays first", has(c4 and c4[1], 'K builds '), true)
    check("OK", KB.ReforgedKeyCaptureOK(), true)
    local L = HK.Current()
    check("Patrol on K", L.orders['K'], 'patrol')
    check("its Shift twin along on Shift-K", L.orders['Shift-K'], 'shift_patrol')
    check("P let go", L.orders['P'], nil)
    check("the missile family still on K", L.build['K'], 'reforged_hotbuild_missile')
    check("the binding is in the profile's key map", (Prefs.GetFromCurrentProfile('UserKeyMap') or {})['K'], 'patrol')
    KB.ReforgedKeyClose()
    WaitSeconds(0.3)
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    last = press('l')
    check("L with the commander: the extractor", mode(), 'build ueb1103')
    CM.EndCommandMode(true)
    last = press('e')
    check("E with the commander now: Reclaim (no family of buildings left on E)", mode(), 'order RULEUCC_Reclaim')
    CM.EndCommandMode(true)
    SelectUnits({ tank })
    WaitSeconds(0.5)
    last = press('k')
    check("K with the tank: Patrol", tostring(last.did) .. ' ' .. tostring(last.action), 'order patrol')
    CM.EndCommandMode(true)

    -- 6. each preset keeps its own changes; Reset
    check("Reforged (Alt) chosen again", HK.SetPreset('alt'), true)
    WaitSeconds(0.3)
    check("there: the extractor on Alt-E", joined(HK.KeysOf('reforged_hotbuild_extractor')), 'Alt-E')
    check("there: Patrol on P", HK.Current().orders['P'], 'patrol')
    check("there: K free", HK.Current().orders['K'], nil)
    check("the engine: L is Launch Tactical alone", moho64ui_KeyMapAction('L'), actions['launch_tactical'] and actions['launch_tactical'].action)
    HK.SetPreset('single')
    WaitSeconds(0.3)
    check("single key again: the extractor on L", joined(HK.KeysOf('reforged_hotbuild_extractor')), 'L')
    check("single key again: Patrol on K", HK.Current().orders['K'], 'patrol')
    KB.CreateUI()
    WaitSeconds(0.3)
    check("Reset to Preset", KB.ReforgedKeyReset(), true)
    KB.ReforgedKeyClose()
    WaitSeconds(0.3)
    check("after Reset: the extractor on E", joined(HK.KeysOf('reforged_hotbuild_extractor')), 'E')
    check("after Reset: Patrol on P", HK.Current().orders['P'], 'patrol')
    check("after Reset: K the missile family's, no order", tostring(HK.Current().build['K']) .. ' ' .. tostring(HK.Current().orders['K']), 'reforged_hotbuild_missile nil')

    -- 7. typing: in the chat and in the rename box no key builds or orders
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    local Chat = import('/lua/ui/game/chat.lua')
    if Chat.GUI and Chat.GUI.bg and Chat.GUI.chatEdit and Chat.GUI.chatEdit.edit then
        Chat.ActivateChat({})
        WaitSeconds(0.3)
        HK.Last = {}
        moho64ui_Type('er')
        WaitSeconds(0.3)
        check("typing 'er' in the chat: the text typed", Chat.GUI.chatEdit.edit:GetText(), 'er')
        check("and no key of the map ran", HK.Last.key, nil)
        check("nothing placed or ordered", mode(), 'none')
        Chat.GUI.chatEdit.edit:SetText('')
        Chat.ToggleChat()
        WaitSeconds(0.3)
    else
        check("the chat is there", false, true)
    end
    import('/lua/ui/game/rename.lua').ShowRenameDialog('')
    WaitSeconds(0.3)
    HK.Last = {}
    moho64ui_Type('e')
    WaitSeconds(0.3)
    check("typing in the rename box: no key of the map ran", HK.Last.key, nil)
    check("nothing placed or ordered", mode(), 'none')
    moho64ui_Key(8)
    moho64ui_Key(13)
    WaitSeconds(0.3)
    press('e')
    check("after the rename box: E places again", mode(), 'build ueb1103')
    CM.EndCommandMode(true)

    -- 8. an observer: no family, every key its order
    ConExecute('SetFocusArmy -1')
    WaitSeconds(0.5)
    check("watching (focus army -1)", GetFocusArmy(), -1)
    check("no family is active", HB.Active(), false)
    last = press('e')
    check("E for an observer: its order, not a family", last.did, 'order')
    check("no key label for an observer", HB.KeyFor('ueb1103'), nil)
    CM.EndCommandMode(true)
    ConExecute('SetFocusArmy 0')
    WaitSeconds(0.5)
    check("back to the player's army", GetFocusArmy(), 1)

    -- 9. the Original preset: the game's own keys only
    HK.SetPreset('original')
    WaitSeconds(0.3)
    local found = {}
    for i = string.byte('A'), string.byte('Z') do
        local ch = string.char(i)
        for _, m in { '', 'Shift-', 'Alt-', 'Shift-Alt-' } do
            if dispatches(m .. ch) or has(moho64ui_KeyMapAction(m .. ch) or '', 'hotbuild.lua') then table.insert(found, m .. ch) end
        end
    end
    check("Original: no key builds", joined(found), '')
    check("Original: E is Reclaim", moho64ui_KeyMapAction('E'), reclaim)
    check("Original: Alt-E is not bound", moho64ui_KeyMapAction('Alt-E'), nil)
    check("Original: B is Build Mode", moho64ui_KeyMapAction('B'), actions['toggle_build_mode'] and actions['toggle_build_mode'].action)
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    buildTab()
    keys = C.ReforgedBuildKeys()
    check("Original: no build icon shows a key", next(keys), nil)
    press('e', 'Alt')
    check("Original: Alt-E places nothing", mode(), 'none')
    -- back to the default for whatever runs next
    HK.SetPreset('alt')
    WaitSeconds(0.3)
    check("Reforged (Alt) again: Alt-E builds", dispatches('Alt-E'), true)
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
