-- [Q3-ui2] (2026-12-11) The Alternative hotbuild preset against the community's alternative hotbuild preset (keys.md
-- column A):
--   1. its keys as the game reads them: every order of the list on its key (where the game has the action), the
--      orders it has on no key off their keys, every family on its letter;
--   2. keys pressed as a player presses them: with an engineer X places an extractor, C power, G point defense, V a
--      radar; at a land factory X queues a tank (Shift-X five), Z an engineer, S artillery; with an extractor selected
--      G upgrades it; with tanks selected W is Move, R Attack, A refuses (nothing to build, no order), Esc stops;
--   3. the Options' Hotkey Preset and the Key Bindings dialog offer it (its button inside the panel).
-- Run by run_test58.ps1 -ThreeArmies -Callbacks (the test callback TestSpawn). Every check logs "TEST ok ..." or
-- "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

-- keys.md column A: key -> action (nil: no key in this preset)
local orders = {
    { 'W', 'move' }, { 'Shift-W', 'shift_move' }, { 'R', 'attack' }, { 'Shift-R', 'shift_attack' },
    { 'Q', 'reclaim' }, { 'Shift-Q', 'shift_reclaim' }, { 'T', 'repair' }, { 'Shift-T', 'shift_repair' },
    { 'E', 'overcharge' }, { 'Shift-E', 'shift_overcharge' }, { 'Alt-W', 'patrol' }, { 'Shift-Alt-W', 'shift_patrol' },
    { 'Alt-Q', 'capture' }, { 'Shift-Alt-Q', 'shift_capture' }, { 'Esc', 'reforged_stop_or_escape' }, { 'Tab', 'pause_unit' },
    { 'Tilde', 'reforged_repeat_build' }, { 'Ctrl-D', 'select_land' }, { 'Ctrl-Shift-D', 'select_nearest_land_factory' },
    { 'Shift-Tab', 'add_cam_position' }, { 'Ctrl-Tab', 'rem_cam_position' }, { 'Comma', 'goto_commander' },
    { 'Ctrl-L', nil }, { 'Ctrl-Shift-L', nil }, { 'Alt-L', nil },
    { 'A', nil }, { 'Shift-A', nil }, { 'C', nil }, { 'S', nil }, { 'D', nil }, { 'F', nil }, { 'I', nil }, { 'U', nil },
    { 'L', nil }, { 'O', nil }, { 'M', nil }, { 'N', nil }, { 'P', nil }, { 'B', nil }, { 'Z', nil }, { 'H', nil }, { 'V', nil },
}
-- (keys whose action is another builder's: on their key once the game has it, the game's own key until then)
local later = {
    { 'Alt-R', 'reforged_distribute_orders' }, { 'Shift-Alt-R', 'reforged_distribute_orders_shift' },
    { 'Shift-Esc', 'reforged_soft_stop' }, { 'Ctrl-K', 'reforged_self_destruct_instant' },
    { 'Ctrl-Q', 'reforged_select_fighters' }, { 'Alt-Period', 'reforged_select_idle_t1_engineer' },
}
local build = { Z = 'reforged_hb_factory', V = 'reforged_ha_radar', B = 'reforged_ha_sonar', J = 'reforged_ha_stealth',
    H = 'reforged_ha_shield', U = 'reforged_hb_antimissile', N = 'reforged_hotbuild_experimental', X = 'reforged_ha_mass',
    C = 'reforged_hb_power', A = 'reforged_hb_template', M = 'reforged_hb_station', G = 'reforged_ha_defense',
    D = 'reforged_hb_antiair', F = 'reforged_hb_torpedo', S = 'reforged_hb_artillery', Y = 'reforged_hb_missile' }
local unit = { Z = 'reforged_hau_builders', V = 'reforged_hau_scouts', B = 'reforged_hau_hover', J = 'reforged_hau_stealth',
    H = 'reforged_hau_shields', N = 'reforged_hau_bomb', X = 'reforged_hau_main', C = 'reforged_hau_bots',
    M = 'reforged_hau_field', D = 'reforged_hau_antiair', F = 'reforged_hau_navy', S = 'reforged_hau_artillery',
    Y = 'reforged_hau_missiles', A = 'reforged_hau_templates' }

local special = { Esc = 27, Tab = 9, Comma = ',', Period = '.', Tilde = '~' }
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
local function mode()
    local m = import('/lua/ui/game/commandmode.lua').GetCommandMode()
    return m and m[1] or nil, m and m[2] and m[2].name or nil
end
local function endMode()
    import('/lua/ui/game/commandmode.lua').EndCommandMode(true)
    WaitSeconds(0.2)
end

ForkThread(function()
    WaitSeconds(5)
    local KM = import('/lua/keymap/keymapper.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local HB = import('/moho64ui/reforged/hotbuild.lua')
    local KB = import('/lua/ui/dialogs/keybindings.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local before = HK.Preset()
    local actions = KM.GetKeyActions(false)
    local game = {}
    for key, a in KM.RemasterAddOwnKeys(KM.RemasterGameDefaultKeyMap(false)) do game[HK.Normalize(key)] = a end

    -- 1. the keys
    check("chosen", HK.SetPreset('alternative'), true)
    WaitSeconds(0.3)
    local L = HK.Current(false)
    local engine = KM.GetKeyMappings(false)
    for _, e in orders do
        local key, action = e[1], e[2]
        check("order: " .. key .. " gives " .. tostring(action), L.orders[key], action)
        if action and not (L.build[key] or L.unit[key]) then
            check("the engine's " .. key, engine[key] and engine[key].action, actions[action] and actions[action].action)
        end
    end
    local missing = {}
    for _, e in later do
        local key, action = e[1], e[2]
        local w = actions[action] and action or game[key]
        if not actions[action] then table.insert(missing, action) end
        check("order: " .. key .. " gives " .. tostring(w), L.orders[key], w)
    end
    LOG("TEST note: actions the game does not have yet: " .. table.concat(missing, ', '))
    local nb, nu = 0, 0
    for key, fam in build do
        nb = nb + 1
        check("builders: " .. key .. " is " .. fam, L.build[key], fam)
        check("the family exists: " .. fam, HB.Family(fam) ~= nil, true)
        check("the engine's " .. key .. " runs the hotkeys", engine[key] and string.find(engine[key].action or '', 'hotkeys.lua', 1, true) ~= nil, true)
    end
    for key, fam in unit do
        nu = nu + 1
        check("factories: " .. key .. " is " .. fam, L.unit[key], fam)
        check("the family exists: " .. fam, HB.Family(fam) ~= nil, true)
    end
    local cb, cu = 0, 0
    for _ in L.build do cb = cb + 1 end
    for _ in L.unit do cu = cu + 1 end
    check("no other building family", cb, nb)
    check("no other unit family", cu, nu)
    check("no Alt and a letter of the game's orders (no alternates)", L.orders['Alt-E'], nil)

    -- 2. pressed
    local cdr = GetArmyAvatars()[1]
    local home = cdr and cdr:GetPosition() or { 100, 0, 100 }
    local function spawn(bp, dx, dz, count)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = home[1] + dx, z = home[3] + dz, count = count or 1 } }, false)
    end
    spawn('uel0105', 8, 8)
    spawn('ueb0101', -20, 10)
    spawn('ueb1103', 15, -15)
    spawn('uel0201', 10, 20, 3)
    WaitSeconds(3)
    local function pick(bp)
        local out = {}
        for _, u in GetSelectedUnits() or {} do end
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        for _, u in GetSelectedUnits() or {} do
            if string.lower(u:GetBlueprint().BlueprintId) == bp then table.insert(out, u) end
        end
        SelectUnits(out)
        WaitSeconds(0.3)
        return out
    end
    local function family(action, id) return HB.Holds(HB.Family(action), id) end

    check("an engineer selected", table.getn(pick('uel0105')), 1)
    for _, e in { { 'X', 'reforged_ha_mass', 'an extractor' }, { 'C', 'reforged_hb_power', 'power' },
                  { 'G', 'reforged_ha_defense', 'point defense' }, { 'V', 'reforged_ha_radar', 'a radar' } } do
        HB.State.built = nil
        press(e[1])
        local m, name = mode()
        check("engineer: " .. e[1] .. " places " .. e[3], m == 'build' and name ~= nil and family(e[2], name), true)
        LOG("TEST note: " .. e[1] .. " placed " .. tostring(name))
        endMode()
    end
    press('A')
    check("engineer: A (templates) without a template refuses", HK.Last.did, 'refused')

    check("the land factory selected", table.getn(pick('ueb0101')), 1)
    for _, e in { { 'X', 'uel0201', 1 }, { 'Shift-X', 'uel0201', 5 }, { 'Z', 'uel0105', 1 }, { 'S', 'uel0103', 1 } } do
        HB.State.built, HB.State.count = nil, nil
        press(e[1])
        check("factory: " .. e[1] .. " queues " .. e[3] .. " " .. e[2], tostring(HB.State.built) .. " x" .. tostring(HB.State.count), e[2] .. " x" .. e[3])
    end
    local q = 0
    pcall(function() for _, item in SetCurrentFactoryForQueueDisplay(GetSelectedUnits()[1]) or {} do q = q + (item.count or 0) end end)
    check("factory: 8 units in its queue", q, 8)

    check("the extractor selected", table.getn(pick('ueb1103')), 1)
    HB.State.upgrade = false
    press('G')
    check("extractor: G upgrades it", HB.State.upgrade and HB.State.built, 'ueb1202')

    check("the tanks selected", table.getn(pick('uel0201')), 3)
    press('W')
    local m, name = mode()
    check("tanks: W is Move", name, 'RULEUCC_Move')
    endMode()
    press('R')
    m, name = mode()
    check("tanks: R is Attack", name, 'RULEUCC_Attack')
    endMode()
    press('A')
    check("tanks: A refuses (no family to build, no order)", HK.Last.did, 'refused')
    press('Esc')
    check("tanks: Esc stops them, still selected", HK.Last.action == 'stop' and table.getn(GetSelectedUnits() or {}) == 3, true)
    SelectUnits(nil)

    -- 3. the Options and Key Bindings
    local offered = false
    for _, item in import('/lua/options/options.lua').options.ui.items do
        if item.key == 'reforged_hotkeys' then
            for _, st in (item.custom and item.custom.states) or {} do
                if st.key == 'alternative' then offered = st.text end
            end
        end
    end
    check("the Options' Hotkey Preset offers it", offered, 'Alternative hotbuild')
    HK.SetPreset('original')
    WaitSeconds(0.3)
    KB.CreateUI()
    WaitSeconds(0.5)
    local st = KB.ReforgedKeyState()
    local buttons = st.presetButtons or {}
    local mine = nil
    for _, b in buttons do if b.preset == 'alternative' then mine = b end end
    check("Key Bindings: its button", mine and mine.label and mine.label:GetText(), 'Alternative hotbuild')
    LOG("TEST note: the last button ends at " .. tostring(buttons[table.getn(buttons)] and buttons[table.getn(buttons)].Right()) .. ", the panel at " .. tostring(st.panel and st.panel.Right()))
    local inside = true
    for _, b in buttons do
        if not (b.Right() <= st.panel.Right() - 8 and b.Left() >= st.panel.Left()) then inside = false end
    end
    check("Key Bindings: every button inside the panel", inside, true)
    if mine then mine:OnClick() end
    WaitSeconds(0.3)
    check("Key Bindings: chosen there", HK.Preset(), 'alternative')
    check("Key Bindings: in the Options' value", Prefs.GetOption('reforged_hotkeys'), 'alternative')
    local byAction, heads = {}, {}
    for _, line in KB.ReforgedKeyLines() do
        if line.action then byAction[line.action] = line end
        if line.type == 'header' then heads[line.text] = true end
    end
    check("Key Bindings: its buildings' heading", heads['Alternative hotbuild preset: buildings'], true)
    check("Key Bindings: the mass family on X", byAction['reforged_ha_mass'] and byAction['reforged_ha_mass'].keys, 'X')
    check("Key Bindings: Move on W", byAction['move'] and byAction['move'].keys, 'W')
    KB.ReforgedKeyClose()
    WaitSeconds(0.3)

    HK.SetPreset(before)
    LOG("TEST done: " .. failed .. " failed")
end)
