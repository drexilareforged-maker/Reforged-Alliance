-- [ui-58] (2026-12-11) The order buttons' key labels (the Options' "Hotkey Labels"; our orders.lua hook) against what
-- the keys really do (a player's report on ui-56: "the hotkeys listed on the bottom-left panel are flat-out wrong; for
-- instance, 'E' is labeled for reclaim, but it doesn't actually work in-game"). For every hotkey preset (all of
-- PresetOrder) and a range of selections (each faction's commander, engineers of
-- every tech, a support commander, a field engineer, tanks, artillery, anti-air, scouts, air units, a transport,
-- submarines, factories, missile launchers, a shield, radar and fabricator, the Fatboy, and mixes):
--   1. every labelled button: its key pressed (the engine's key map, as a player presses it); the key gives that
--      button's order (an order's cursor: the command mode is that order; another action: the action the key ran is
--      the button's key action);
--   2. every button without a label: no key bound to its order gives it for this selection;
--   3. its tooltip's title names the label's key ("Reclaim (Alt + E)"), and no key without a label.
-- Then the labels with the units kept selected: a preset chosen, a key bound, the keys reset (they follow at once).
-- A Vanilla game (-Options 'ReforgedMode=vanilla'): no labels at all.
-- ([keys112] 2026-12-31) Run with -Solo -Callbacks -Frames 400000 -Options 'Victory=sandbox' (no enemy: it is a long game,
-- in which one killed the units; 20000 frames ended in the second preset). OklPresets=<names>: only those presets. Every check logs "TEST ok ..." or
-- "TEST FAIL ..."; the last line is "TEST done: <n> failed".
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
local function has(text, part)
    return type(text) == 'string' and string.find(text, part, 1, true) ~= nil
end

-- a key's name in the engine's key map -> moho64ui_Key's arguments (nil: one the test cannot press)
local special = { Esc = 27, Escape = 27, Tab = 9, Space = 32, Backspace = 8, Delete = 127, Comma = ',', Period = '.',
    Slash = '/', Minus = '-', Equals = '=' }
local function KeyArgs(key)
    local parts = {}
    for token in string.gfind(key, '[^-]+') do table.insert(parts, token) end
    local name = table.remove(parts)
    local mods = table.concat(parts, ' ')
    if not name then return nil end
    if string.len(name) == 1 then return string.lower(name), mods end
    if special[name] then return special[name], mods end
    local _, _, f = string.find(name, '^F(%d+)$')
    if f and tonumber(f) >= 1 and tonumber(f) <= 12 then return 341 + tonumber(f), mods end
    return nil
end
-- "A+E" -> "Alt-E" (a label's text back to its key: the build before the labels kept their keys)
local function TextToKey(text)
    local parts = {}
    for token in string.gfind(text, '[^+]+') do table.insert(parts, token) end
    local name = table.remove(parts)
    local long = { C = 'Ctrl', S = 'Shift', A = 'Alt' }
    for i = table.getn(parts), 1, -1 do name = (long[parts[i]] or parts[i]) .. '-' .. name end
    return name
end

ForkThread(function()
    WaitSeconds(5)
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    local vanilla = options.ReforgedMode == 'vanilla'
    local KM = import('/lua/keymap/keymapper.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local OR = import('/lua/ui/game/orders.lua')
    local TT = import('/lua/ui/game/tooltip.lua')
    local KB = import('/lua/ui/dialogs/keybindings.lua')
    local tips = import('/lua/ui/help/tooltips.lua').Tooltips or {}
    local tooltipTitle = rawget(TT, 'ReforgedTooltipTitle')
    if not tooltipTitle then LOG("TEST note: this build has no tooltip title for the tests: tooltips not checked") end
    local actions = KM.GetKeyActions()
    local function mode()
        local m = CM.GetCommandMode()
        if not (m and m[1]) then return 'none' end
        return tostring(m[1]) .. ' ' .. tostring(m[2] and m[2].name)
    end
    local function endMode()
        if CM.GetCommandMode() and CM.GetCommandMode()[1] then CM.EndCommandMode(true) end
    end

    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local home = cdr:GetPosition()
    GetCamera('WorldCamera'):SnapTo(home, nil, 120)
    local bps = {
        'uel0105', 'uel0208', 'uel0309', 'uel0301', 'xel0209', 'uel0201', 'uel0103', 'uel0104', 'uel0101', 'uel0307',
        'url0001', 'ual0001', 'xsl0001', 'url0105', 'url0301', 'ual0301', 'xsl0301', 'url0306', 'xrl0302',
        'uea0107', 'uea0103', 'uea0102', 'uea0203', 'uea0302', 'ues0203', 'urs0203',
        'ueb0101', 'ueb0102', 'ueb2305', 'ueb2108', 'ueb4202', 'ueb3101', 'ueb1104', 'uel0401',
    }
    for i, bp in bps do
        local col, row = math.mod(i - 1, 9), math.floor((i - 1) / 9)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = home[1] - 50 + col * 13, z = home[3] + 22 + row * 16, count = 1 } }, false)
    end
    WaitSeconds(4)
    UISelectionByCategory('ALLUNITS', false, false, false, false)
    local all = GetSelectedUnits() or {}
    SelectUnits(nil)
    local byBp = {}
    for _, u in all do
        local id = u:GetBlueprint().BlueprintId
        byBp[id] = byBp[id] or {}
        table.insert(byBp[id], u)
    end
    local groups = {}
    local missing = {}
    for _, bp in { 'uel0001' } do if byBp[bp] then table.insert(groups, { name = bp, units = { byBp[bp][1] } }) end end
    for _, bp in bps do
        if byBp[bp] then table.insert(groups, { name = bp, units = { byBp[bp][1] } }) else table.insert(missing, bp) end
    end
    check("every unit to try is there", table.concat(missing, ','), '')
    local function one(bp) return byBp[bp] and byBp[bp][1] end
    local mixes = {
        { name = 'commander+tank', units = { one('uel0001'), one('uel0201') } },
        { name = 'engineer+factory', units = { one('uel0105'), one('ueb0101') } },
        { name = 'tank+bomber', units = { one('uel0201'), one('uea0103') } },
        { name = 'engineer+transport', units = { one('uel0105'), one('uea0107') } },
    }
    for _, m in mixes do if m.units[1] and m.units[2] then table.insert(groups, m) end end

    -- the order buttons now: { [order] = { action, key, text } } (the hook's own list; an older build's labels only)
    local function buttonsNow()
        local list = rawget(OR, 'ReforgedOrderButtons')
        if list then return list(), true end
        -- (a build without that list: its labels only, each with the order its key has in the key map, the order the
        -- label claims)
        local out = {}
        local orders = HK.Current().orders
        for name, text in OR.ReforgedKeyLabels() do
            local key = TextToKey(text)
            local action = (name == 'ReforgedAttackMove') and 'reforged_attack_move' or orders[HK.Normalize(key)]
            out[name] = { action = action, key = key, text = text }
        end
        return out, false
    end

    -- a key pressed: 'yes' when it gave the order of `action` (the button `name`), else what it did
    local function gives(key, action)
        local want = actions[action] and actions[action].action
        local engine = moho64ui_KeyMapAction(key)
        if not engine then return 'nothing (the key is not bound)' end
        local code, mods = KeyArgs(key)
        if not code then return 'not pressed (the test cannot press ' .. key .. ')' end
        endMode()
        HK.Last = {}
        moho64ui_Key(code, mods)
        WaitSeconds(0.25)
        local ran = engine
        local what = engine
        if has(engine, 'reforged/hotkeys.lua")') then
            local last = HK.Last or {}
            what = tostring(last.did) .. ' ' .. tostring(last.action)
            ran = (last.did == 'order' and actions[last.action]) and actions[last.action].action or nil
        end
        local ok = want ~= nil and ran == want
        local _, _, order = string.find(want or '', '^StartCommandMode order (.+)$')
        local m = mode()
        if ok and order and m ~= 'order ' .. order then
            ok = false
            what = what .. ', the cursor ' .. m
        end
        endMode()
        if ok then return 'yes' end
        return what
    end

    -- a button's tooltip as the mouse brings it up: its title (nil: not checked)
    local function tooltipOf(name, b)
        if not tooltipTitle or not b.help or type(b.help) ~= 'string' or not tips[b.help] then return nil end
        -- (the button as the panel has it now: a selection made again makes the buttons anew)
        local now = buttonsNow()[name]
        local parent = now and now.control
        if not parent or IsDestroyed(parent) then return nil end
        TT.CreateMouseoverDisplay(parent, b.help, 0, true)
        local t = tooltipTitle()
        TT.DestroyMouseoverDisplay()
        return t
    end
    local function tooltipWant(b)
        local title = LOC(tips[b.help].title)
        if b.key then return LOCF("%s (%s)", title, KB.formatkeyname(b.key)) end
        return title
    end

    -- ([keys112]) the labels with the units kept selected: first, while the commander is surely there
    if not vanilla then
        -- the labels follow the keys at once, the units kept selected (no new selection)
        local function reclaimNow() return buttonsNow()['RULEUCC_Reclaim'] or {} end
        local function reselect()
            SelectUnits({ cdr })
            WaitSeconds(0.3)
        end
        HK.SetPreset('alt')
        SelectUnits(nil)
        WaitSeconds(0.2)
        SelectUnits({ cdr })
        WaitSeconds(0.6)
        check("kept selected: Reforged (Alt), the commander's Reclaim shows E", reclaimNow().text, 'E')
        HK.SetPreset('single')
        WaitSeconds(0.5)
        local r = reclaimNow()
        check("kept selected: Reforged (single key) chosen, Reclaim shows A+E at once", r.text, 'A+E')
        if r.key then
            check("kept selected: " .. r.key .. " gives Reclaim", gives(r.key, 'reclaim'), 'yes')
            reselect()
        end
        HK.Bind('reclaim', 'Ctrl-Shift-K')
        WaitSeconds(0.5)
        r = reclaimNow()
        check("kept selected: Reclaim bound to Ctrl-Shift-K, its label C+S+K at once", r.text, 'C+S+K')
        if r.key then
            check("kept selected: " .. r.key .. " gives Reclaim", gives(r.key, 'reclaim'), 'yes')
            reselect()
        end
        HK.Reset()
        WaitSeconds(0.5)
        check("kept selected: the keys reset, Reclaim shows A+E again", reclaimNow().text, 'A+E')
        if HK.Presets.hotbuild then
            HK.SetPreset('hotbuild')
            WaitSeconds(0.5)
            r = reclaimNow()
            check("kept selected: Hotbuild chosen, Reclaim shows A at once", r.text, 'A')
            if r.key then
                check("kept selected: " .. r.key .. " gives Reclaim", gives(r.key, 'reclaim'), 'yes')
                reselect()
            end
        end
        HK.SetPreset('alt')
        WaitSeconds(0.5)
        check("kept selected: back to Reforged (Alt), Reclaim shows E", reclaimNow().text, 'E')
    end

    -- the presets: all, or those named by the game option OklPresets (hotbuild,wasd: a run split in parts)
    local presets = vanilla and { false } or HK.PresetOrder
    if not vanilla and options.OklPresets then
        presets = {}
        for name in string.gfind(options.OklPresets, '[^,]+') do table.insert(presets, name) end
    end
    local reached = {}
    local labelled, unlabelled = 0, 0
    for _, preset in presets do
        if preset then
            check(preset .. ": chosen", HK.SetPreset(preset) and HK.Preset(), preset)
            WaitSeconds(0.3)
        end
        local pname = preset or 'vanilla'
        for _, g in groups do
            -- (a dead unit's selection shows no orders of its own: such a run says nothing about the labels)
            local dead = 0
            for _, u in g.units do if u:IsDead() then dead = dead + 1 end end
            if dead > 0 then check(pname .. " " .. g.name .. ": its units still live", false, true) end
            SelectUnits(nil)
            WaitSeconds(0.2)
            SelectUnits(g.units)
            WaitSeconds(0.6)
            -- (the order buttons of a selection come a little at a time, later under load: wait until the same ones
            --  have been there twice in a row, at most 5 seconds)
            do
                local last, same = nil, 0
                for _ = 1, 20 do
                    local now = {}
                    for name in buttonsNow() do table.insert(now, name) end
                    table.sort(now)
                    local sig = table.concat(now, ',')
                    if sig == last then same = same + 1 else same = 0 end
                    last = sig
                    if same >= 2 then break end
                    WaitSeconds(0.25)
                end
            end
            local buttons, full = buttonsNow()
            local names = {}
            for name in buttons do table.insert(names, name) end
            table.sort(names)
            local shown = {}
            for _, name in names do
                local b = buttons[name]
                if b.text then table.insert(shown, name .. '=' .. b.text) end
            end
            LOG("TEST note: " .. pname .. " " .. g.name .. ": " .. table.concat(shown, ' '))
            for _, name in names do
                local b = buttons[name]
                local tag = pname .. " " .. g.name .. " " .. name
                if not vanilla and b.action then
                    local t = tooltipOf(name, b)
                    if t then check(tag .. ": its tooltip names the label's key", t, tooltipWant(b)) end
                end
                if vanilla then
                    check(tag .. ": no label in a Vanilla game", b.text, nil)
                elseif b.key then
                    labelled = labelled + 1
                    check(tag .. ": its label " .. tostring(b.text) .. " (" .. b.key .. ") gives " .. tostring(b.action), gives(b.key, b.action), 'yes')
                    SelectUnits(g.units)
                    WaitSeconds(0.2)
                elseif full and b.action then
                    -- no label: no key on its order gives it for this selection
                    unlabelled = unlabelled + 1
                    local keys = {}
                    for k, a in HK.Current().orders do if a == b.action then table.insert(keys, k) end end
                    table.sort(keys)
                    local giving = {}
                    for _, k in keys do
                        if gives(k, b.action) == 'yes' then table.insert(giving, k) end
                        SelectUnits(g.units)
                        WaitSeconds(0.1)
                    end
                    check(tag .. ": no label, and no key gives " .. tostring(b.action) .. " (tried " .. table.concat(keys, ',') .. ")", table.concat(giving, ','), '')
                end
            end
        end
        if preset then table.insert(reached, preset) end
    end
    LOG("TEST note: presets done: " .. table.concat(reached, ','))
    LOG(string.format("TEST note: %d labelled buttons pressed, %d buttons without a label tried", labelled, unlabelled))
    if not vanilla then check("some labels were pressed", labelled > 50, true) end
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
