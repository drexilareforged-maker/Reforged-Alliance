-- [Q3-ui2] (2026-12-11) The one-role hotbuild actions (ui.md F-ui-021, keys.md 9c; /moho64ui/reforged/hotbuild.lua,
-- `group = 'single'`), keys pressed as a player presses them:
--   1. every one of them: a key action under "Hotbuild: one building each" or "Hotbuild: one unit each (factories)",
--      with its description; every blueprint it names is in the game; on no key in any preset;
--   2. Key Bindings: the two headings after the Alternative hotbuild preset's;
--   3. "Tech 1 tank" put on a free key: a land factory selected, the key queues 1 tank, Shift and the key 5 more;
--   4. "Power generator" on a key: a tech 1 engineer places a tech 1 power generator at once; "Mass extractor" on a
--      key: a tech 2 engineer places the tech 1 extractor, pressed again the tech 2 one;
--   5. the keys taken off again.
-- In a Vanilla game (-Options ReforgedMode=vanilla): none of the actions.
-- Run by run_test58.ps1 -ThreeArmies -Callbacks (TestSpawn). Every check logs "TEST ok ..." or "TEST FAIL ...";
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

ForkThread(function()
    WaitSeconds(5)
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local HB = import('/moho64ui/reforged/hotbuild.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
    local descriptions = import('/lua/keymap/keydescriptions.lua').keyDescriptions
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    local before = HK.Preset()
    local function placing()
        local m = CM.GetCommandMode()
        return m and m[1] == 'build' and m[2] and m[2].name or nil
    end

    -- 1. the actions
    local singles, builds, units = {}, 0, 0
    for _, f in HB.Families do
        if f.group == 'single' then
            table.insert(singles, f)
            if f.kind == 'unit' then units = units + 1 else builds = builds + 1 end
        end
    end
    LOG("TEST note: one-role actions: " .. table.getn(singles) .. " (" .. builds .. " buildings, " .. units .. " units)")
    check("one-role actions: 36 buildings, 66 units", builds .. " " .. units, "36 66")
    if vanilla then
        local any = nil
        for _, f in singles do
            if actions[f.action] then any = f.action end
        end
        check("Vanilla: none of them in Key Bindings", any, nil)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local noAction, badCat, noText, missing = {}, {}, {}, {}
    for _, f in singles do
        local a = actions[f.action]
        if not a then table.insert(noAction, f.action)
        elseif a.category ~= (f.kind == 'unit' and 'reforged_hotunit_single' or 'reforged_hotbuild_single') then table.insert(badCat, f.action) end
        if not descriptions[f.action] then table.insert(noText, f.action) end
        for _, id in f.ids or {} do
            if not __blueprints[id] then table.insert(missing, f.action .. ':' .. id) end
        end
    end
    check("each a key action", table.concat(noAction, ','), '')
    check("each under its heading", table.concat(badCat, ','), '')
    check("each with a description", table.concat(noText, ','), '')
    check("every blueprint named is in the game", table.concat(missing, ','), '')
    check("a description: Tech 1 tank", descriptions['reforged_one_t1_tank'], 'Factory: Tech 1 tank (queued; with Shift 5)')
    check("a description: Mass extractor", descriptions['reforged_one_mass_extractor'], 'Build: Mass extractor (press again for the next)')
    check("a description: Wall", descriptions['reforged_one_wall'], 'Build: Wall')
    local bound = {}
    for name in HK.Presets do
        local def = HK.Presets[name]
        for _, layer in { 'build', 'unit', 'orders' } do
            for k, a in def[layer] or {} do
                if string.sub(tostring(a), 1, 13) == 'reforged_one_' then table.insert(bound, name .. ' ' .. k) end
            end
        end
    end
    check("on no key in any preset", table.concat(bound, ','), '')

    -- 2. Key Bindings' headings
    local KB = import('/lua/ui/dialogs/keybindings.lua')
    local heads = {}
    for i, line in KB.ReforgedKeyLines() do
        if line.type == 'header' then heads[line.text] = i end
    end
    local hb, hu, alt = heads['Hotbuild: one building each'], heads['Hotbuild: one unit each (factories)'], heads['Alternative hotbuild preset: units (factories; the highest tier first)']
    check("Key Bindings: both headings, after the Alternative hotbuild preset's",
        tostring(hb ~= nil) .. " " .. tostring(hu ~= nil) .. " " .. tostring(alt and hb and hu and alt < hb and hb < hu or false), "true true true")

    -- 3. a factory
    HK.SetPreset('original')
    WaitSeconds(0.3)
    local function freeKey(action)
        for _, k in { 'Ctrl-Alt-J', 'Ctrl-Alt-K', 'Ctrl-Alt-U', 'Ctrl-Alt-Y' } do
            if not HK.Conflicts(action, k)[1] then return k end
        end
    end
    local function press(key, shift)
        local mods = {}
        for m in string.gfind(key, '(%a+)%-') do table.insert(mods, m) end
        local _, _, letter = string.find(key, '%-(%a)$')
        if shift then table.insert(mods, 'Shift') end
        moho64ui_Key(string.lower(letter), table.concat(mods, ' '))
        WaitSeconds(0.4)
    end
    local cdr = GetArmyAvatars()[1]
    local home = cdr and cdr:GetPosition() or { 100, 0, 100 }
    local function spawn(bp, dx, dz)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = home[1] + dx, z = home[3] + dz, count = 1 } }, false)
    end
    spawn('ueb0101', -22, 14)
    spawn('uel0105', 10, 10)
    spawn('uel0208', 14, -10)
    WaitSeconds(3)
    local function pick(bp)
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local out = {}
        for _, u in GetSelectedUnits() or {} do
            if string.lower(u:GetBlueprint().BlueprintId) == bp then table.insert(out, u) end
        end
        SelectUnits(out)
        WaitSeconds(0.3)
        return out
    end
    local function queueOf(u)
        local n = 0
        for _, item in SetCurrentFactoryForQueueDisplay(u) or {} do n = n + (item.count or 0) end
        return n
    end
    local tankKey = freeKey('reforged_one_t1_tank')
    LOG("TEST note: Tech 1 tank on " .. tostring(tankKey))
    check("Tech 1 tank put on a free key", tankKey ~= nil and HK.Bind('reforged_one_t1_tank', tankKey), true)
    local fac = pick('ueb0101')[1]
    check("a land factory", fac ~= nil, true)
    if fac and tankKey then
        HB.State.built, HB.State.count = nil, nil
        press(tankKey)
        check("the key: 1 tank queued", tostring(HB.State.built) .. " x" .. tostring(HB.State.count), 'uel0201 x1')
        press(tankKey, true)
        check("Shift and the key: 5 more", tostring(HB.State.count), '5')
        WaitSeconds(0.5)
        check("the factory's queue: 6", queueOf(fac), 6)
    end

    -- 4. builders
    local powerKey = freeKey('reforged_one_power')
    check("Power generator put on a free key", powerKey ~= nil and HK.Bind('reforged_one_power', powerKey), true)
    local mexKey = freeKey('reforged_one_mass_extractor')
    check("Mass extractor put on another", mexKey ~= nil and mexKey ~= powerKey and HK.Bind('reforged_one_mass_extractor', mexKey), true)
    pick('uel0105')
    if powerKey then
        press(powerKey)
        check("a tech 1 engineer, the power key: a tech 1 power generator", placing(), 'ueb1101')
        CM.EndCommandMode(true)
        WaitSeconds(0.3)
    end
    pick('uel0208')
    if mexKey then
        press(mexKey)
        check("a tech 2 engineer, the extractor key: the tech 2 extractor first", placing(), 'ueb1202')
        press(mexKey)
        check("again: the tech 1 extractor", placing(), 'ueb1103')
        CM.EndCommandMode(true)
        WaitSeconds(0.3)
    end

    -- 5. the keys taken off
    for _, a in { 'reforged_one_t1_tank', 'reforged_one_power', 'reforged_one_mass_extractor' } do HK.Unbind(a) end
    WaitSeconds(0.3)
    local left = 0
    for _, a in { 'reforged_one_t1_tank', 'reforged_one_power', 'reforged_one_mass_extractor' } do left = left + table.getn(HK.KeysOf(a)) end
    check("the keys taken off again", left, 0)
    SelectUnits(nil)
    HK.Reset()
    HK.SetPreset(before)
    LOG("TEST done: " .. failed .. " failed")
end)
