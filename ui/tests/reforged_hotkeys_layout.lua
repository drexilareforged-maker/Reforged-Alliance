-- [hotbuild layout] (2026-12-10) The hotkey preset Hotbuild (/moho64ui/reforged/hotkeys.lua, its families in
-- hotbuild.lua with group 'layout'): every key of the classic hotbuild keyboard pressed in a game. The preset chosen in
-- Key Bindings (every preset's button in the panel); the engine's map (each letter W..M and its Shift twin to the dispatcher,
-- Esc, Tab, Q, A, Z, comma, period, the number keys); a tech 3 engineer and the commander on every building key (the
-- order of each family, the highest tier first where the picture says so, the template key with a saved template);
-- the UEF tech 3 land, air and naval factories on every unit key (the keyboard's rows tech 1, 2, 3; Shift: 5), the
-- other factions' factories and a quantum gateway for their own units; every unit those factories can build has a key;
-- M upgrades and W at a factory does not; the orders Q, A, Z, Tab, Esc (Stop; Escape as always while placing, with a
-- dialog's handler, with nothing selected), comma and period, Ctrl-1 and 1, Alt and a letter; the build icons' keys.
-- Run as tools/reforged_tests.ps1 runs reforged_hotkeys.lua: Seton's Clutch, 1 the player (UEF), 2 an allied Reforged
-- AI, 3 an enemy Rush AI; cheats on; the test callback TestSpawn. Every check logs "TEST ok ..." or "TEST FAIL ...";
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
    local KM = import('/lua/keymap/keymapper.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local HB = import('/moho64ui/reforged/hotbuild.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local KB = import('/lua/ui/dialogs/keybindings.lua')
    local C = import('/lua/ui/game/construction.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local actions = KM.GetKeyActions()
    local function act(name) return actions[name] and actions[name].action end
    local function mode()
        local m = CM.GetCommandMode()
        if not (m and m[1]) then return 'none' end
        return tostring(m[1]) .. ' ' .. tostring(m[2] and m[2].name)
    end
    local function dispatches(key)
        return has(moho64ui_KeyMapAction(key), 'reforged/hotkeys.lua")') and has(moho64ui_KeyMapAction(key), '.Key("' .. key .. '")')
    end
    local function press(char, mods, windowsKey)
        HK.Last = {}
        if windowsKey then moho64ui_Key(char, mods or '', '', windowsKey) else moho64ui_Key(char, mods or '') end
        WaitSeconds(0.2)
        return HK.Last
    end
    local function pick(units)
        SelectUnits(units)
        WaitSeconds(0.4)
    end
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local home = cdr:GetPosition()
    GetCamera('WorldCamera'):SnapTo(home, nil, 90)
    WaitSeconds(1)

    -- the units: a tech 3 engineer, a tech 1 land factory, a tech 1 extractor, a tank sent far off, two power
    -- generators side by side (a template made of them), and twelve tech 3 factories of the four factions with a
    -- UEF quantum gateway in the middle of the map
    local function spawn(bp, x, z, extra)
        local args = { bp = bp, army = 1, x = x, z = z, count = 1 }
        for k, v in extra or {} do args[k] = v end
        SimCallback({ Func = 'TestSpawn', Args = args }, false)
    end
    spawn('uel0309', home[1] + 8, home[3] + 8)
    spawn('ueb0101', home[1] - 20, home[3] + 14)
    spawn('ueb1103', home[1] + 20, home[3] + 6)
    local size = (SessionGetScenarioInfo() or {}).size or { 512, 512 }
    local cx, cz = size[1] / 2, size[2] / 2
    spawn('uel0201', home[1] + 10, home[3] - 12, { tox = cx, toz = cz })
    spawn('ueb1101', home[1] - 30, home[3] - 20, { count = 2, dx = 2 })
    local factoryBps = { 'ueb0301', 'ueb0302', 'ueb0303', 'uab0301', 'uab0302', 'uab0303',
                         'urb0301', 'urb0302', 'urb0303', 'xsb0301', 'xsb0302', 'xsb0303' }
    for i, bp in factoryBps do
        spawn(bp, cx - 45 + math.mod(i - 1, 3) * 30, cz - 60 + math.floor((i - 1) / 3) * 30)
    end
    spawn('ueb0304', cx + 60, cz)
    WaitSeconds(3)
    local byBp = {}
    for _, u in ours('ALLUNITS') do
        local bp = u:GetBlueprint().BlueprintId
        byBp[bp] = byBp[bp] or {}
        table.insert(byBp[bp], u)
    end
    local function one(bp) return byBp[bp] and byBp[bp][1] end
    local eng, fac1, mex, tank = one('uel0309'), one('ueb0101'), one('ueb1103'), one('uel0201')
    local pgens = byBp['ueb1101'] or {}
    local missing = {}
    for _, bp in factoryBps do if not one(bp) then table.insert(missing, bp) end end
    if not one('ueb0304') then table.insert(missing, 'ueb0304') end
    check("the units to try the keys on", eng ~= nil and fac1 ~= nil and mex ~= nil and tank ~= nil and table.getn(pgens) >= 2, true)
    check("the twelve factories and the gateway", joined(missing), '')
    if not (eng and fac1 and mex and tank) then
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- 1. Key Bindings: the fourth preset, its buttons inside the panel, its families under headings of their own
    pick({ cdr })
    KB.CreateUI()
    WaitSeconds(0.5)
    local st = KB.ReforgedKeyState()
    local buttons = st.presetButtons or {}
    -- ([keys112]: one button a preset, in the presets' order, whichever is the last)
    local n = table.getn(buttons)
    check("Key Bindings opens with every preset", n, table.getn(HK.PresetOrder))
    local names, hbButton = {}, nil
    for _, b in buttons do
        table.insert(names, b.preset)
        if b.preset == 'hotbuild' then hbButton = b end
    end
    check("in the presets' order", joined(names), joined(HK.PresetOrder))
    check("Hotbuild's button's text", hbButton and hbButton.label and hbButton.label:GetText(), 'Hotbuild')
    local inside = buttons[n] and st.panel and buttons[n].Right() <= st.panel.Right() - 8
    LOG("TEST note: the last button ends at " .. tostring(buttons[n] and buttons[n].Right()) .. ", the panel at " .. tostring(st.panel and st.panel.Right()))
    check("all the buttons inside the panel", inside, true)
    check("the preset chosen there", KB.ReforgedKeyPreset('hotbuild'), true)
    check("the preset now", HK.Preset(), 'hotbuild')
    check("and in the Options' value", Prefs.GetOption('reforged_hotkeys'), 'hotbuild')
    local lit = {}
    for _, b in buttons do if b.lit then table.insert(lit, b.preset) end end
    check("its button lit", joined(lit), 'hotbuild')
    local headers = {}
    for _, line in KB.ReforgedKeyLines() do if line.type == 'header' then table.insert(headers, line.text) end end
    check("its buildings' heading third", headers[3], 'Hotbuild preset: buildings')
    check("its units' heading fourth", headers[4], 'Hotbuild preset: units (factories; the keyboard rows are tech 1, 2, 3)')
    local byAction = {}
    for _, line in KB.ReforgedKeyLines() do if line.action then byAction[line.action] = line end end
    check("Key Bindings: the factory family on W", byAction['reforged_hb_factory'] and byAction['reforged_hb_factory'].keys, 'W')
    check("Key Bindings: the tech 3 heavy assault bots on V", byAction['reforged_hu_t3_heavy'] and byAction['reforged_hu_t3_heavy'].keys, 'V')
    check("Key Bindings: Patrol on Q (and P)", byAction['patrol'] and has(byAction['patrol'].keys, 'Q'), true)
    check("Key Bindings: Esc's Stop", byAction['reforged_stop_or_escape'] and byAction['reforged_stop_or_escape'].keys, 'Escape')
    LOG("TEST note: Key Bindings' tip: " .. tostring(st.tip and st.tip:GetText()))
    KB.ReforgedKeyClose()
    WaitSeconds(0.3)

    -- 2. the engine's key map
    local letters = { 'W', 'E', 'R', 'T', 'Y', 'U', 'S', 'D', 'F', 'G', 'H', 'J', 'K', 'L', 'X', 'C', 'V', 'B', 'N', 'M' }
    local notDispatched = {}
    for _, k in letters do
        if not dispatches(k) then table.insert(notDispatched, k) end
        if not dispatches('Shift-' .. k) then table.insert(notDispatched, 'Shift-' .. k) end
    end
    check("the engine: each of W..M and its Shift twin go to the keys' dispatcher", joined(notDispatched), '')
    check("the engine: Esc is our Stop or Escape", moho64ui_KeyMapAction('Esc'), act('reforged_stop_or_escape'))
    check("the engine: Tab is Pause", moho64ui_KeyMapAction('Tab'), act('pause_unit'))
    check("the engine: Q is Patrol", moho64ui_KeyMapAction('Q'), act('patrol'))
    check("the engine: Shift-Q is Patrol with Shift", moho64ui_KeyMapAction('Shift-Q'), act('shift_patrol'))
    check("the engine: A is Reclaim", moho64ui_KeyMapAction('A'), act('reclaim'))
    check("the engine: Shift-A is Reclaim with Shift", moho64ui_KeyMapAction('Shift-A'), act('shift_reclaim'))
    check("the engine: Z is repeat build", moho64ui_KeyMapAction('Z'), act('reforged_repeat_build'))
    check("the engine: comma selects the commander", moho64ui_KeyMapAction('Comma'), act('goto_commander'))
    check("the engine: period selects an engineer", moho64ui_KeyMapAction('Period'), act('cycle_engineers'))
    check("the engine: 1 is group 1", moho64ui_KeyMapAction('1'), act('group1'))
    check("the engine: Ctrl-1 sets group 1", moho64ui_KeyMapAction('Ctrl-1'), act('set_group1'))
    check("the engine: Alt-E is Reclaim (the letter's order)", moho64ui_KeyMapAction('Alt-E'), act('reclaim'))
    check("the engine: Alt-S is Stop", moho64ui_KeyMapAction('Alt-S'), act('stop'))
    check("the engine: P is still Patrol", moho64ui_KeyMapAction('P'), act('patrol'))

    -- 3. the building keys with a tech 3 engineer: each key's first press and the ones after it (within 2 s)
    local function sequence(char, n, mods)
        local got = {}
        for i = 1, n do
            local last = press(char, mods)
            local m = mode()
            table.insert(got, (last.did == 'build' and string.sub(m, 1, 6) == 'build ') and string.sub(m, 7) or (tostring(last.did) .. ':' .. tostring(last.action)))
        end
        -- ([Q3-ui2] the placing ended starts the cycle again: so only after the last press)
        CM.EndCommandMode(true)
        WaitSeconds(2.1)
        return joined(got)
    end
    -- ([keys112] the order since PR-09, 2026-12-12: the family's kinds in their order, of each kind the highest tier first.
    -- The factories: with the three tech 3 HQs standing, the support factories too (rules/20-factories.lua))
    pick({ eng })
    check("W: land, air, naval factories, each from tech 3 down, then the quantum gateway, then round", sequence('w', 11),
        'ueb0311,ueb0211,ueb0101,ueb0312,ueb0212,ueb0102,ueb0313,ueb0213,ueb0103,ueb0304,ueb0311')
    check("E: omni first (the highest tier), then the sonar platform, radar, sonar", sequence('e', 6), 'ueb3104,ues0305,ueb3201,ueb3202,ueb3101,ueb3102')
    check("R: the heavy shield, the shield, then the stealth field", sequence('r', 3), 'ueb4301,ueb4202,ueb4203')
    check("T: missile defense from tech 3 (strategic) down, then round", sequence('t', 3), 'ueb4302,ueb4201,ueb4302')
    local y = press('y')
    local yBuilt = HB.State.built
    check("Y: an experimental", tostring(y.did) .. ' ' .. tostring(yBuilt and EntityCategoryContains(categories.EXPERIMENTAL, yBuilt)), 'build true')
    LOG("TEST note: Y placed " .. tostring(yBuilt) .. " (" .. mode() .. ")")
    CM.EndCommandMode(true)
    WaitSeconds(2.1)
    check("S: the extractors from tech 3 down, then mass storage", sequence('s', 4), 'ueb1302,ueb1202,ueb1103,ueb1106')
    check("D: the tech 3 mass fabricator first", sequence('d', 2), 'ueb1303,ueb1104')
    check("F: power from tech 3 down, then hydrocarbon, energy storage", sequence('f', 5), 'ueb1301,ueb1201,ueb1101,ueb1102,ueb1105')
    check("H: the engineering station", sequence('h', 1), 'xeb0104')
    check("X: point defense from tech 3 down, then wall", sequence('x', 4), 'xeb2306,ueb2301,ueb2101,ueb5101')
    check("C: anti-air from tech 3 down, then air staging", sequence('c', 4), 'ueb2304,ueb2204,ueb2104,ueb5202')
    check("V: torpedo defense", sequence('v', 2), 'ueb2205,ueb2109')
    check("B: artillery", sequence('b', 2), 'ueb2302,ueb2303')
    check("N: tactical, then strategic missile launcher", sequence('n', 2), 'ueb2108,ueb2305')
    check("Shift-W places a factory too (Shift keeps placing)", sequence('w', 1, 'Shift'), 'ueb0311')
    -- ([keys112]) the Novax Center is a factory with the AIR category in Reforged, but no air factory: it is on no factory
    -- key, only on the experimentals' key
    local function choices(action) return HB.Choices(HB.Family(action), { eng }) end
    local function holds(list, id)
        for _, x in list do if x == id then return true end end
        return false
    end
    check("the tech 3 engineer's air factory key: tech 3 to 1, no Novax Center", joined(choices('reforged_hotbuild_air')), 'ueb0312,ueb0212,ueb0102')
    check("nor on Hotbuild's factory key", holds(choices('reforged_hb_factory'), 'xeb2402'), false)
    check("it is on the experimentals' key", holds(choices('reforged_hotbuild_experimental'), 'xeb2402'), true)
    -- the keys with no building family for an engineer: their orders (M Move, U Transport, L Launch Tactical), J and K
    -- none at all (the error sound)
    check("M with an engineer: Move (nothing to upgrade, no unit)", sequence('m', 1), 'order:move')
    check("U with an engineer: Transport", sequence('u', 1), 'order:transport')
    check("J with an engineer: nothing (no order on J)", sequence('j', 1), 'refused:reforged_hu_t2_missile')
    check("K with an engineer: nothing", sequence('k', 1), 'refused:reforged_hu_t2_shield')
    check("L with an engineer: Launch Tactical", sequence('l', 1), 'order:launch_tactical')
    check("G with no saved template: the order on G, distribute orders (TODO 256, since ui-107)", sequence('g', 1), 'order:reforged_distribute_orders')
    -- a template of the two power generators, then G with the engineer
    -- (no wait inside the pcall: a coroutine cannot yield across it)
    local made = false
    pick(pgens)
    LOG("TEST note: power generators selected for the template: " .. table.getn(GetSelectedUnits() or {}))
    local okT, errT = pcall(function()
        GenerateBuildTemplateFromSelection()
        local t = GetActiveBuildTemplate()
        ClearBuildTemplates()
        if t and table.getsize(t) > 0 then
            import('/lua/ui/game/build_templates.lua').AddTemplate(t)
            made = true
        end
    end)
    if not okT then LOG("TEST note: the template's error: " .. tostring(errT)) end
    check("a template made of the two power generators (the game's own way)", made, true)
    pick({ eng })
    local g = press('g')
    local active = GetActiveBuildTemplate()
    check("G with the template saved: placing it", tostring(g.did) .. ' ' .. mode(), 'build build ueb1101')
    check("the template on the cursor", active ~= nil and table.getsize(active) > 2, true)
    CM.EndCommandMode(true)
    ClearBuildTemplates()
    WaitSeconds(2.1)

    -- the commander (tech 1, no upgrade): W, E (it builds no intel structure: E's own order, Reclaim), S, F, X
    pick({ cdr })
    check("the commander: W the land factory first", sequence('w', 1), 'ueb0101')
    check("the commander: E (no radar until its engineering upgrade): Reclaim", sequence('e', 1), 'order:reclaim')
    check("the commander: X point defense, then wall (no tech 2 or 3)", sequence('x', 3), 'ueb2101,ueb5101,ueb2101')
    check("the commander: S the tech 1 extractor", sequence('s', 1), 'ueb1103')
    check("the commander: F the tech 1 power generator", sequence('f', 1), 'ueb1101')

    -- 4. the factories: the keyboard's rows are the tech levels
    local function queueOf(char, mods)
        local last = press(char, mods)
        local got = last.did == 'unit' and HB.State.built or (tostring(last.did) .. ':' .. tostring(last.action))
        return got, last
    end
    local function rows(f, expect, label, skip)
        pick({ f })
        local _, _, buildable = GetUnitCommandData({ f })
        local can = {}
        for _, id in (buildable and EntityCategoryGetUnitList(buildable)) or {} do can[id] = true end
        local wrong = {}
        for _, k in letters do
          if not (skip and skip[k]) then
            local want = expect[k]
            if want == 'eng1' then want = can['uel0105'] and 'uel0105' or nil end
            if want == 'eng2' then want = can['uel0208'] and 'uel0208' or nil end
            if want == 'eng3' then want = can['uel0309'] and 'uel0309' or nil end
            local got = queueOf(string.lower(k))
            if want then
                if got ~= want then table.insert(wrong, k .. '=' .. tostring(got) .. '(want ' .. want .. ')') end
            elseif string.sub(tostring(got), 1, 5) ~= 'order' and string.sub(tostring(got), 1, 7) ~= 'refused' then
                table.insert(wrong, k .. '=' .. tostring(got) .. '(want no unit)')
            end
            CM.EndCommandMode(true)
          end
        end
        check(label, joined(wrong), '')
        WaitSeconds(2.1)
    end
    local landF, airF, navalF = one('ueb0301'), one('ueb0302'), one('ueb0303')
    if landF and airF and navalF then
        rows(landF, { W = 'eng1', E = 'uel0101', R = 'uel0106', T = 'uel0201', Y = 'uel0104', U = 'uel0103',
                      S = 'eng2', D = 'del0204', F = 'uel0202', G = 'uel0203', H = 'uel0205', J = 'uel0111', K = 'uel0307', L = 'xel0209',
                      X = 'eng3', C = 'uel0303', V = 'xel0305', B = 'uel0304', N = 'xel0306', M = 'rel0311' },
             "the UEF tech 3 land factory: every key's unit (W..U tech 1, S..L tech 2, X..M tech 3)")
        rows(airF, { W = 'eng1', E = 'uea0101', R = 'uea0102', T = 'uea0103', Y = 'uea0107',
                     S = 'eng2', D = 'dea0202', F = 'uea0204', G = 'uea0203', H = 'uea0104', L = 'xel0209',
                     X = 'eng3', C = 'uea0302', V = 'uea0303', B = 'uea0304', N = 'uea0305', M = 'xea0306' },
             "the UEF tech 3 air factory: every key's unit (L the field engineer, rules/20-factories.lua; U, J, K none)")
        rows(navalF, { W = 'eng1', E = 'ues0203', R = 'ues0103', S = 'eng2', D = 'xes0102', F = 'ues0201', G = 'ues0202', H = 'xes0205', L = 'xel0209',
                       X = 'eng3', C = 'ues0304', V = 'ues0302', B = 'xes0307' },
             "the UEF tech 3 naval factory: every key's unit (Y not pressed: its order is the radial ping menu)", { Y = true })
        pick({ navalF })
        -- ([Q3-keys] the attack submarine on E, with the scouts, as the community's hotbuild preset has it)
        local r1 = queueOf('r')
        WaitSeconds(2.1)
        local e1 = queueOf('e')
        check("at the naval factory: R the frigate, E the attack submarine", r1 .. ',' .. e1, 'ues0103,ues0203')
        WaitSeconds(2.1)
        pick({ landF })
        local t5, last = queueOf('t', 'Shift')
        check("Shift-T at the land factory: five tanks", tostring(t5) .. ' ' .. tostring(HB.State.count), 'uel0201 5')
        WaitSeconds(2.1)
    else
        check("the UEF tech 3 factories", false, true)
    end
    -- the other factions' own units on the keys (spot checks: the coloured icons of the picture and the counterparts)
    local function firsts(bp, chars, label, want)
        local f = one(bp)
        if not f then check(label, 'no ' .. bp, want); return end
        pick({ f })
        local got = {}
        for _, ch in chars do
            table.insert(got, (queueOf(ch)))
            WaitSeconds(0.05)
        end
        check(label, joined(got), want)
        WaitSeconds(2.1)
    end
    firsts('uab0302', { 't', 'd', 'j', 'n', 'm' }, "the Aeon air factory: T bomber, D combat fighter, J guided missile, N anti-air gunship, M torpedo bomber",
           'uaa0103,xaa0202,daa0206,xaa0305,xaa0306')
    firsts('uab0303', { 't', 'b', 'n', 'c' }, "the Aeon naval factory: T anti-air boat, B carrier, N missile ship, C missile submarine",
           'uas0102,uas0303,xas0306,uas0304')
    firsts('uab0303', { 'd', 'f' }, "the Aeon naval factory: D the submarine hunter, F the destroyer", 'xas0204,uas0201')
    firsts('uab0301', { 'c', 'v', 'n', 'g' }, "the Aeon land factory: C sniper bot, V heavy assault bot, N shield disruptor, G hover tank",
           'xal0305,ual0303,dal0310,xal0203')
    firsts('urb0301', { 't', 'r', 'k', 'c', 'v' }, "the Cybran land factory: T assault bot, R light assault bot, K stealth, C siege bot, V armored bot",
           'url0107,url0106,url0306,url0303,xrl0305')
    firsts('urb0301', { 'j', 'j' }, "the Cybran land factory: J the missile launcher, again the mobile bomb", 'url0111,xrl0302')
    firsts('urb0302', { 'u', 'n', 'd' }, "the Cybran air factory: U light gunship, N heavy gunship, D fighter/bomber", 'xra0105,xra0305,dra0202')
    firsts('urb0303', { 'h', 'b' }, "the Cybran naval factory: H counter-intelligence boat, B carrier", 'xrs0205,urs0303')
    firsts('xsb0301', { 'e', 't', 'd', 'g', 'n', 'c', 'v' }, "the Seraphim land factory: E combat scout, T tank, D assault bot, G hover tank, N mobile shield, C sniper, V siege tank",
           'xsl0101,xsl0201,xsl0202,xsl0203,xsl0307,xsl0305,xsl0303')
    firsts('xsb0303', { 'c', 'b' }, "the Seraphim naval factory: C submarine hunter, B carrier", 'xss0304,xss0303')
    firsts('ueb0304', { 'w' }, "the quantum gateway: W a support commander", 'uel0301')
    -- every unit these factories and the gateway can build has a key in the preset
    local L = HK.Current()
    local unkeyed = {}
    local total = 0
    local seen = {}
    for _, bp in { 'ueb0301', 'ueb0302', 'ueb0303', 'uab0301', 'uab0302', 'uab0303', 'urb0301', 'urb0302', 'urb0303',
                   'xsb0301', 'xsb0302', 'xsb0303', 'ueb0304' } do
        local f = one(bp)
        if f then
            local _, _, buildable = GetUnitCommandData({ f })
            for _, id in (buildable and EntityCategoryGetUnitList(buildable)) or {} do
                if not seen[id] and EntityCategoryContains(categories.MOBILE, id) then
                    seen[id] = true
                    total = total + 1
                    local keyed = false
                    for _, action in L.unit do
                        if HB.Holds(HB.Family(action), id) then keyed = true end
                    end
                    -- (the support commanders with their upgrades, <id>_rf_<preset>, have no key here on purpose: 2026-12-31)
                    if not keyed and not string.find(id, '_rf_', 1, true) then table.insert(unkeyed, id) end
                end
            end
        end
    end
    table.sort(unkeyed)
    LOG("TEST note: " .. total .. " units the twelve factories and the gateway can build")
    check("every one of them on a key of the preset", joined(unkeyed), '')

    -- 5. M upgrades; the building keys never do (W at a factory queues an engineer)
    pick({ fac1 })
    local w1 = queueOf('w')
    check("W with a tech 1 land factory: an engineer, not its upgrade", w1, 'uel0105')
    WaitSeconds(2.1)
    pick({ mex })
    local s1 = press('s')
    check("S with a tech 1 extractor: no upgrade (S only places extractors)", s1.did ~= 'build' or HB.State.upgrade ~= true, true)
    CM.EndCommandMode(true)
    check("the upgrade icon's key there is M", HK.LabelFor('ueb1202'), 'M')
    local m1 = press('m')
    check("M with a tech 1 extractor: its upgrade", tostring(m1.did) .. ' ' .. tostring(HB.State.built) .. ' ' .. tostring(HB.State.upgrade), 'build ueb1202 true')
    WaitSeconds(2.1)
    pick({ fac1 })
    local m2 = press('m')
    check("M with a tech 1 land factory: its upgrade", tostring(m2.did) .. ' ' .. tostring(HB.State.built) .. ' ' .. tostring(HB.State.upgrade), 'build ueb0201 true')
    WaitSeconds(2.1)

    -- 6. the orders
    pick({ cdr })
    press('a')
    check("A with the commander: Reclaim", mode(), 'order RULEUCC_Reclaim')
    CM.EndCommandMode(true)
    press('q')
    check("Q with the commander: Patrol", mode(), 'order RULEUCC_Patrol')
    CM.EndCommandMode(true)
    press('e', 'Alt')
    check("Alt-E with the commander: Reclaim", mode(), 'order RULEUCC_Reclaim')
    CM.EndCommandMode(true)
    -- Tab: pause and unpause a factory; Z: its repeat build on and off
    pick({ landF or fac1 })
    local pf = landF or fac1
    press(9)
    WaitSeconds(0.5)
    check("Tab with a factory: paused", GetIsPaused({ pf }), true)
    press(9)
    WaitSeconds(0.5)
    check("Tab again: going on", GetIsPaused({ pf }), false)
    local z1 = press('z')
    WaitSeconds(0.6)
    check("Z with a factory: repeat build on", tostring(HK.RepeatState) .. ' ' .. tostring(pf:IsRepeatQueue()), 'true true')
    press('z')
    WaitSeconds(0.6)
    check("Z again: off", tostring(HK.RepeatState) .. ' ' .. tostring(pf:IsRepeatQueue()), 'false false')
    -- Esc: a tank on its way stops and stays selected (a fresh one, sent to the middle of the map: the first has
    -- arrived long ago)
    local function sendTank(sx, sz)
        spawn('uel0201', sx, sz, { tox = cx, toz = cz })
        WaitSeconds(1.5)
        local found
        for _, u in ours('ALLUNITS') do
            if u ~= tank and u:GetBlueprint().BlueprintId == 'uel0201' then
                local p = u:GetPosition()
                if (p[1] - sx) * (p[1] - sx) + (p[3] - sz) * (p[3] - sz) < 400 then found = u end
            end
        end
        return found
    end
    local moving = sendTank(home[1] + 14, home[3] - 14)
    check("a fresh tank on its way", moving ~= nil, true)
    moving = moving or tank
    pick({ moving })
    local queueBefore = table.getn(moving:GetCommandQueue() or {})
    local e1 = press(27)
    WaitSeconds(0.6)
    check("the tank had its order", queueBefore > 0, true)
    check("Esc with the tank: Stop", tostring(e1.action), 'stop')
    check("its orders gone", table.getn(moving:GetCommandQueue() or {}), 0)
    local sel = GetSelectedUnits() or {}
    check("and still selected", sel[1] == moving, true)
    -- Alt-S, the game's own Stop key action (its console command IssueCommand was never there: our keyactions hook)
    local moving2 = sendTank(home[1] - 14, home[3] - 14) or tank
    pick({ moving2 })
    local q2 = table.getn(moving2:GetCommandQueue() or {})
    press('s', 'Alt')
    WaitSeconds(0.6)
    check("Alt-S with a second tank on its way: Stop, its orders gone", tostring(q2 > 0) .. ' ' .. table.getn(moving2:GetCommandQueue() or {}), 'true 0')
    -- Esc while placing: the placing ends (the selection stays), as Escape always did
    pick({ eng })
    press('s')
    check("S: placing an extractor (the highest tier)", mode(), 'build ueb1302')
    local e2 = press(27)
    check("Esc while placing: Escape (the placing ends)", tostring(e2.action) .. ' ' .. mode(), 'escape none')
    sel = GetSelectedUnits() or {}
    check("the engineer still selected", sel[1] == eng, true)
    WaitSeconds(2.1)
    -- Esc with a dialog's own handler: that handler, not Stop
    local handled = false
    local UM = import('/lua/ui/uimain.lua')
    UM.SetEscapeHandler(function() handled = true end)
    pick({ tank })
    local e3 = press(27)
    check("Esc with a dialog's handler: the dialog's Escape", tostring(e3.action) .. ' ' .. tostring(handled), 'escape true')
    UM.SetEscapeHandler(nil)
    check("the handler let go again", UM.ReforgedEscapeHandlerSet(), false)
    -- Esc with nothing selected: Escape
    SelectUnits(nil)
    WaitSeconds(0.3)
    local e4 = press(27)
    check("Esc with nothing selected: Escape", tostring(e4.action), 'escape')
    -- comma: the commander; period: an engineer
    SelectUnits(nil)
    WaitSeconds(0.3)
    press(',', '', 188)
    WaitSeconds(0.5)
    sel = GetSelectedUnits() or {}
    check("comma: the commander selected", sel[1] == cdr, true)
    SelectUnits(nil)
    WaitSeconds(0.3)
    press('.', '', 190)
    WaitSeconds(0.5)
    sel = GetSelectedUnits() or {}
    LOG("TEST note: period selected " .. tostring(sel[1] and sel[1]:GetBlueprint().BlueprintId))
    check("period: an engineer selected", sel[1] ~= nil and EntityCategoryContains(categories.ENGINEER, sel[1]:GetBlueprint().BlueprintId), true)
    -- Ctrl-1 and 1: a squad
    pick({ tank })
    press('1', 'Ctrl')
    SelectUnits(nil)
    WaitSeconds(0.3)
    press('1')
    WaitSeconds(0.3)
    sel = GetSelectedUnits() or {}
    check("Ctrl-1, then 1: the tank again", sel[1] == tank and table.getn(sel) == 1, true)

    -- 7. the build icons' keys
    pick({ cdr })
    if C.controls and C.controls.constructionTab then C.controls.constructionTab:SetCheck(true) end
    WaitSeconds(0.5)
    local keys = C.ReforgedBuildKeys()
    check("the commander's extractor icon shows S", keys['ueb1103'], 'S')
    check("its land factory icon shows W", keys['ueb0101'], 'W')
    check("its power generator icon shows F", keys['ueb1101'], 'F')
    if landF then
        pick({ landF })
        check("the land factory's tank shows T", HK.LabelFor('uel0201'), 'T')
        check("its Percival shows V", HK.LabelFor('xel0305'), 'V')
        check("its field engineer shows L", HK.LabelFor('xel0209'), 'L')
    end

    -- 8. ([keys112]) each faction's tech 3 land factory: its tech 3 mobile anti-air on M here (queued at once) and first on
    -- D in the Alternative preset (the choosing: a click on the map queues it)
    local aa = { ueb0301 = 'rel0311', uab0301 = 'ral0311', urb0301 = 'rrl0311', xsb0301 = 'rsl0311' }
    local function countOf(f, id)
        local total = 0
        for _, o in GetQueueOrders(f) or {} do if o.id == id then total = total + (o.count or 0) end end
        return total
    end
    for _, preset in { 'hotbuild', 'alternative' } do
        HK.SetPreset(preset)
        WaitSeconds(0.3)
        for _, bp in { 'ueb0301', 'uab0301', 'urb0301', 'xsb0301' } do
            local f, id = one(bp), aa[bp]
            pick({ f })
            IssueCommand('Stop')   -- (the queue of the checks before)
            WaitSeconds(0.6)
            local n0 = countOf(f, id)
            local got = queueOf(preset == 'hotbuild' and 'm' or 'd')
            if HB.Choose.open then
                local view = import('/lua/ui/game/worldview.lua').viewLeft
                local x, y = (view.Left() + view.Right()) / 2, view.Top() + (view.Bottom() - view.Top()) * 0.3
                moho64ui_MouseMove(x, y)
                WaitSeconds(0.2)
                moho64ui_MouseButton("Left", true, x, y)
                moho64ui_MouseButton("Left", false, x, y)
                WaitSeconds(0.2)
                moho64ui_MouseButton("Right", true, x, y)
                moho64ui_MouseButton("Right", false, x, y)
            end
            WaitSeconds(0.6)
            check(preset .. ": " .. bp .. (preset == 'hotbuild' and ", M" or ", D") .. ": its tech 3 anti-air queued", tostring(got) .. ' ' .. (countOf(f, id) - n0), id .. ' 1')
        end
    end

    -- back to the default for whatever runs next
    HK.SetPreset('alt')
    WaitSeconds(0.3)
    check("Reforged (Alt) again: E is Reclaim", moho64ui_KeyMapAction('E'), act('reclaim'))
    check("and Esc Escape again", moho64ui_KeyMapAction('Esc'), act('escape'))
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
