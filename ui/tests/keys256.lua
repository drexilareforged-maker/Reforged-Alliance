-- (ours, 2026-12-29; TODO 256) Distribute orders on G and Shift-G in every preset, old profiles too; the Key Bindings window in
-- Russian. Saved maps "of an older version": the preset's own map without the new keys, and no note of having seen them. In a
-- Vanilla game: G is nobody's. Pictures: keys256-*.png beside the program's log.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local D, DS = 'reforged_distribute_orders', 'reforged_distribute_orders_shift'
local function Run()
    WaitSeconds(4)
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local KM = import('/lua/keymap/keymapper.lua')
    local KB = import('/lua/ui/dialogs/keybindings.lua')
    local Prefs = import('/lua/user/prefs.lua')
    if import('/moho64ui/reforged/mode.lua').Vanilla() then
        for _, k in { 'G', 'Shift-G', 'Alt-G', 'Shift-Z' } do check("Vanilla: nothing on " .. k, moho64ui_KeyMapAction(k) or '', '') end
        -- (a map a Reforged game saved, with the new keys in it)
        local map = {}
        for k, a in KM.RemasterAddOwnKeys(KM.RemasterGameDefaultKeyMap(false)) do map[k] = a end
        map.G, map['Shift-G'] = D, DS
        Prefs.SetToCurrentProfile('UserKeyMap', map)
        HK.Changed() WaitSeconds(0.3)
        check("Vanilla: nor with a saved map that has it", moho64ui_KeyMapAction('G') or '', '')
        check("Vanilla: E is Reclaim", KM.GetCurrentKeyMap()['E'], 'reclaim')
        return
    end
    local function on(k) return HK.Current(false).orders[k] end
    -- 1. a new profile, every preset
    check("a new profile has the default preset", HK.Preset(), 'alt')
    for _, p in HK.PresetOrder do
        HK.SetPreset(p) WaitSeconds(0.2)
        local wasd = p == 'wasd'
        check(p .. ": G", on('G'), wasd and 'attack' or D)
        check(p .. ": Shift-G", on('Shift-G'), wasd and 'shift_attack' or DS)
        if wasd or p == 'hotbuild' then check(p .. ": Shift-Z", on('Shift-Z'), wasd and D or DS) end
        if p == 'single' then check("single: Alt-G", on('Alt-G'), D) end
        if p == 'alternative' then check("alternative: Alt-R stays", on('Alt-R'), D) end
    end
    -- 2. old profiles. `edit(map)`: the player's changes
    local function Old(p, edit, seen)
        HK.SetPreset(p) HK.Reset()
        local map = {}
        for k, a in HK.Current(false).orders do map[k] = a end
        map.G, map['Shift-G'] = nil, nil
        if p == 'single' then map['Alt-G'], map['Shift-Alt-G'] = nil, nil end
        if p == 'wasd' then map.G, map['Shift-G'], map['Shift-Z'] = 'attack', 'shift_attack', nil end
        edit(map)
        Prefs.SetToCurrentProfile('UserKeyMap', map)
        local r = Prefs.GetFromCurrentProfile('ReforgedHotkeys') or {}
        r.presets = r.presets or {}
        r.presets[p] = { seenOrders = seen }
        Prefs.SetToCurrentProfile('ReforgedHotkeys', r)
        HK.Changed() WaitSeconds(0.2)
    end
    local function none() end
    local both = { D, DS }
    for _, p in { 'original', 'alt', 'single' } do
        Old(p, none)
        check(p .. ", an old saved map: G", on('G'), D)
        check(p .. ", an old saved map: Shift-G", on('Shift-G'), DS)
    end
    Old('wasd', none)
    check("wasd, an old saved map: Shift-Z", on('Shift-Z'), D)
    check("wasd, an old saved map: G is Attack", on('G'), 'attack')
    for _, p in { 'hotbuild', 'alternative' } do
        Old(p, none, both)
        check(p .. ", an old saved map: G", on('G'), D)
        check(p .. ", an old saved map: Shift-G", on('Shift-G'), DS)
        check(p .. ", an old saved map: its old key stays", on(p == 'hotbuild' and 'Shift-Z' or 'Shift-Alt-R'), DS)
        Old(p, function(m) for k, a in m do if a == D or a == DS then m[k] = nil end end end, both)
        check(p .. ", taken off by the player: G stays free", on('G'), nil)
        Old(p, function(m) for k, a in m do if a == D or a == DS then m[k] = nil end end m['Ctrl-Y'] = DS end, both)
        check(p .. ", on a key of his own: only there", tostring(on('G')) .. ' ' .. tostring(on('Shift-Z')) .. ' ' .. tostring(on('Ctrl-Y')), 'nil nil ' .. DS)
    end
    Old('community', function(m) m.G, m['Shift-G'] = nil, nil end, both)
    check("community, taken off by the player: G stays free", on('G'), nil)
    Old('alt', function(m) m['Shift-G'] = 'reforged_attack_move' end)
    check("Shift-G bound to something else: it stays", on('Shift-G'), 'reforged_attack_move')
    check("Shift-G bound to something else: G distributes", on('G'), D)
    Old('alt', function(m) m['Shift-G'] = D end)
    check("Shift-G bound to distribute by hand: it stays", on('Shift-G'), D)
    check("and G is not taken", on('G'), nil)
    Old('alt', function(m) m['Ctrl-Y'] = D end)
    check("distribute on Ctrl-Y by hand: it stays", on('Ctrl-Y'), D)
    check("and neither G nor Shift-G is taken", tostring(on('G')) .. tostring(on('Shift-G')), 'nilnil')
    HK.SetPreset('hotbuild') WaitSeconds(0.2)
    HK.SetPreset('alt') WaitSeconds(0.2)
    check("another preset and back: Ctrl-Y stays", on('Ctrl-Y'), D)
    check("another preset and back: G stays free", on('G'), nil)
    -- (review) a build key the player put on G, Shift-G or Z before this version: distribute stays off it (the record
    -- without this version's note of it, as the older one wrote it)
    local function Family(p, key, saved, seen)
        HK.SetPreset(p) HK.Reset()
        HK.Bind('reforged_hotbuild_land', key)
        local r = Prefs.GetFromCurrentProfile('ReforgedHotkeys')
        r.presets[p].yielded = nil
        Prefs.SetToCurrentProfile('ReforgedHotkeys', r)
        HK.Changed()
        if saved then
            local map = {}
            for k, a in HK.Current(false).orders do if k ~= 'G' and k ~= 'Shift-G' then map[k] = a end end
            Prefs.SetToCurrentProfile('UserKeyMap', map)
            r = Prefs.GetFromCurrentProfile('ReforgedHotkeys')
            r.presets[p].seenOrders = seen
            Prefs.SetToCurrentProfile('ReforgedHotkeys', r)
            HK.Changed()
        end
        WaitSeconds(0.2)
    end
    local function GS() return tostring(on('G')) .. ' ' .. tostring(on('Shift-G')) end
    for _, p in { 'original', 'alt', 'single', 'hotbuild', 'alternative' } do
        Family(p, 'G')
        check(p .. ", his build key on G: no order below it", GS(), 'nil nil')
        check(p .. ", his build key on G: it is there", HK.Current(false).build.G, 'reforged_hotbuild_land')
        Family(p, 'G', true, (p == 'hotbuild' or p == 'alternative') and both or nil)
        check(p .. ", the same with a saved order map", GS(), 'nil nil')
    end
    check("alternative: Alt-R still distributes", on('Alt-R'), D)
    Family('community', 'G')
    check("community, his build key on G: distribute stays below it, as before", GS(), D .. ' ' .. DS)
    Family('alt', 'Shift-G')
    check("his build key on Shift-G: only G distributes", GS(), D .. ' nil')
    Family('wasd', 'Z')
    check("wasd, his build key on Z: not on Shift-Z", on('Shift-Z'), nil)
    Family('alt', 'G')
    HK.Bind('reforged_hotbuild_air', 'Ctrl-Y')
    check("another build key set now: G stays his", GS(), 'nil nil')
    HK.Bind('reforged_attack_move', 'Ctrl-Shift-Y')
    check("an order set now: G stays his", GS(), 'nil nil')
    HK.Bind(D, 'G')
    check("distribute put on G by himself: below his build key", on('G'), D)
    HK.Reset()
    HK.Bind('reforged_hotbuild_land', 'G')
    check("a build key put on G now: distribute below it, as the question says", GS(), D .. ' ' .. DS)
    HK.Reset()
    -- (review) a key a mod put on G in the game's own map stays the mod's
    local KA, GM = import('/lua/keymap/keyactions.lua').keyActions, import('/lua/keymap/defaultKeyMap.lua').defaultKeyMap
    KA.mod_thing = { action = 'UI_Lua LOG("mod_thing")', category = 'user' }
    GM.G, GM['Shift-G'] = 'mod_thing', 'mod_thing'
    HK.Changed()
    for _, p in { 'original', 'alt', 'single', 'hotbuild' } do
        HK.SetPreset(p) HK.Reset() WaitSeconds(0.2)
        check(p .. ", a mod's key on G", GS(), 'mod_thing mod_thing')
        if p == 'single' then check("single, a mod's key: also on Alt-G", on('Alt-G'), 'mod_thing') end
        HK.Bind('reforged_attack_move', 'Ctrl-Shift-Y')
        check(p .. ", a mod's key on G, with a saved map", GS(), 'mod_thing mod_thing')
        HK.Reset()
    end
    HK.SetPreset('wasd') HK.Reset()
    check("wasd, a mod's key on G: Attack, as before", on('G'), 'attack')
    GM.G, GM['Shift-G'], KA.mod_thing = nil, nil, nil
    HK.SetPreset('alt') HK.Reset() WaitSeconds(0.2)
    check("the mod gone: G distributes", GS(), D .. ' ' .. DS)
    -- 3. changes made now
    HK.Reset() WaitSeconds(0.2)
    HK.Bind('reforged_attack_move', 'Shift-G')
    check("Shift-G given to attack-move: G still distributes", on('G'), D)
    HK.Bind(D, 'Ctrl-Y')
    check("distribute moved to Ctrl-Y: the old key free", on('G'), nil)
    check("and its twin goes along", on('Ctrl-Shift-Y'), DS)
    check("Shift-G keeps attack-move", on('Shift-G'), 'reforged_attack_move')
    HK.Bind(D, 'G')
    check("back on G: Shift-G still attack-move", on('Shift-G'), 'reforged_attack_move')
    HK.Unbind(D)
    check("taken off: on no key", table.getn(HK.KeysOf(D)), 0)
    HK.SetPreset('single') HK.SetPreset('alt') WaitSeconds(0.2)
    check("taken off: still so after another preset", table.getn(HK.KeysOf(D)), 0)
    HK.Reset() WaitSeconds(0.2)
    check("Reset: G and Shift-G", table.concat(HK.KeysOf(D), ' '), 'G Shift-G')
    -- 4. the keys pressed: single, no builder selected, and the commander selected (G is its air factory)
    HK.SetPreset('single') WaitSeconds(0.3)
    local cdr = GetArmyAvatars()[1]
    SelectUnits({ cdr }) WaitSeconds(0.5)
    HK.Last = {} moho64ui_Key('g') WaitSeconds(0.4)
    check("single, the commander: G builds", HK.Last.did, 'build')
    import('/lua/ui/game/commandmode.lua').EndCommandMode(true)
    local DI = import('/moho64ui/reforged/distribute.lua')
    DI.Said = false
    moho64ui_Key('g', 'Alt') WaitSeconds(0.4)
    check("single, the commander: Alt-G distributes", DI.Said, "No orders to distribute")
    HK.SetPreset('alt') WaitSeconds(0.3)
    DI.Said = false moho64ui_Key('g', 'Shift') WaitSeconds(0.4)
    check("the default preset: Shift-G pressed distributes", DI.Said, "No orders to distribute")
    -- four tanks with the same four moves, Shift-G in the default preset: one move each
    local home = cdr:GetPosition()
    SimCallback({ Func = 'Keys256', Args = { army = GetFocusArmy(), x = home[1], z = home[3] } }, false)
    WaitSeconds(1.5)
    UISelectionByCategory('TANK', false, false, false, false) WaitSeconds(0.3)
    local tanks = GetSelectedUnits() or {}
    local function Queues() local t = {} for _, u in tanks do table.insert(t, tostring(table.getn(u:GetCommandQueue() or {}))) end return table.concat(t, ' ') end
    check("four tanks, four moves each", Queues(), '4 4 4 4')
    Family('alt', 'G')
    HK.Last = {} moho64ui_Key('g') WaitSeconds(0.6)
    check("his build key on G, tanks selected: nothing", HK.Last.did, 'refused')
    HK.Last = {} moho64ui_Key('g', 'Shift') WaitSeconds(0.6)
    check("and with Shift", HK.Last.did, 'refused')
    check("the queues as they were", Queues(), '4 4 4 4')
    HK.Reset() WaitSeconds(0.2)
    moho64ui_Key('g', 'Shift') WaitSeconds(0.6)
    check("Shift-G: said", DI.Said, "Distributing orders")
    check("Shift-G: one move each", Queues(), '1 1 1 1')
    SelectUnits(nil)
    -- the launcher's list and the command palette: one line, both keys
    local line = nil
    local n = 0
    for _, l in import('/moho64ui/reforged/keyfile.lua').Make().list do
        if string.find(l, 'E|' .. D, 1, true) == 1 then line = l n = n + 1 end
    end
    check("the launcher's list: one line", n, 1)
    check("with both keys", line and string.find(line, '|G Shift-G|', 1, true) ~= nil, true)
    -- 5. the window, English then Russian
    local L = import('/moho64ui/reforged/locru.lua')
    local function rows(text)
        local out = {}
        for _, l in KB.ReforgedKeySearch(text) do if l.type == 'entry' then table.insert(out, l) end end
        WaitSeconds(0.3)
        return out
    end
    local function Cy(s) return string.find(s or '', '[\208\209]') ~= nil end
    KB.CreateUI() WaitSeconds(0.5)
    for _, t in { 'distr', 'Shift+G', 'distribute orders' } do
        local r = rows(t)
        check("'" .. t .. "': first", r[1] and r[1].text, 'Distribute orders among the selected units')
        check("'" .. t .. "': its keys", r[1] and r[1].keys, 'G, Shift + G')
    end
    rows('distr')
    moho64ui_CaptureForTests('D:/sc64-build/r107/h/out/keys-pics/keys256-en.png') WaitSeconds(0.3)
    KB.CreateUI()
    L.Config.language = 'ru' L.Install()
    KB.CreateUI() WaitSeconds(0.5)
    local st = KB.ReforgedKeyState()
    local left, game = {}, 0
    local names = import('/lua/keymap/keydescriptions.lua').keyDescriptions
    for _, l in st.lines do
        if not Cy(l.text) then
            if l.type == 'entry' and string.sub(names[l.action] or '', 1, 5) == '<LOC ' or l.type == 'header' then game = game + 1
            else table.insert(left, l.text) end
        end
    end
    LOG("TEST note: " .. game .. " lines of the game's own strings (English on this PC)")
    check("no line of ours without Russian", table.concat(left, ' | '), '')
    for _, b in st.presetButtons do
        KB.ReforgedKeyPreset(b.preset)
        check("the preset's line in Russian: " .. b.preset, Cy(st.tip:GetText()), true)
    end
    check("the last preset button inside the window", st.presetButtons[7].Right() <= st.panel.Right() - 8, true)
    KB.ReforgedKeyPreset('alt')
    moho64ui_CaptureForTests('D:/sc64-build/r107/h/out/keys-pics/keys256-ru-all.png') WaitSeconds(0.3)
    for _, t in { 'distr', 'распредел', 'РАСПРЕДЕЛ', 'shift+g' } do
        local r = rows(t)
        check("Russian, '" .. t .. "': first", r[1] and r[1].text, 'Распределить приказы между выбранными юнитами')
    end
    rows('distr')
    check("the count in Russian", st.count:GetText(), 'Действий: 3')
    moho64ui_CaptureForTests('D:/sc64-build/r107/h/out/keys-pics/keys256-ru.png') WaitSeconds(0.3)
    KB.ReforgedKeySelect(D) KB.ReforgedKeyAssign()
    KB.ReforgedKeyCaptureKey('Alt-E') WaitSeconds(0.3)
    check("the question in Russian", Cy(st.capture.note:GetText()), true)
    moho64ui_CaptureForTests('D:/sc64-build/r107/h/out/keys-pics/keys256-ru-ask.png') WaitSeconds(0.3)
    KB.ReforgedKeyCaptureKey('E') WaitSeconds(0.3)
    LOG("TEST note: " .. st.capture.note:GetText())
    moho64ui_CaptureForTests('D:/sc64-build/r107/h/out/keys-pics/keys256-ru-ask2.png') WaitSeconds(0.3)
    KB.ReforgedKeyClose()
    L.Uninstall() L.Config.language = nil
end
local over = false
ForkThread(function()
    Run()
    over = true
    LOG("TEST done: " .. failed .. " failed")
end)
-- (a limit of its own: an error ends the thread above without a word)
ForkThread(function()
    WaitSeconds(240)
    if not over then LOG("TEST FAIL not at its end after 240 s") LOG("TEST done: 1 failed") end
end)
