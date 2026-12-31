-- (ours, 2026-12-30; TODO 304) a first target for one's own artillery and missile launchers under construction, with real clicks. In a Vanilla
-- game a click takes no site, as in the original.
ForkThread(function()
    local failed = 0
    local function check(what, got, want)
        if got == want then LOG('TEST ok   ' .. what .. ': ' .. tostring(got)) else failed = failed + 1 LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want)) end
    end
    local function run()
        WaitSeconds(6)
        local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
        local CM = import('/lua/ui/game/commandmode.lua')
        local view = import('/lua/ui/game/worldview.lua').viewLeft
        local got, at, before = nil, nil, _G.OnSync
        _G.OnSync = function() if Sync.Aim304 then got = Sync.Aim304 end if Sync.Aim304At then at = Sync.Aim304At end return before() end
        local function ask(args) got = nil SimCallback({ Func = 'Aim304', Args = args }, false) for i = 1, 600 do if got then return got end WaitSeconds(0.1) end error('no answer') end
        local S = ask({ what = 'make' })
        local function look() S = ask({ what = 'look' }) return S end
        local function home() GetCamera('WorldCamera'):SnapTo({ at.middle[1], at.middle[2], at.middle[3] }, { 3.14159, 1.45, 0 }, 150) WaitSeconds(0.8) end
        home()
        local function place(n) return view:Project({ S[n].x, S[n].y, S[n].z }) end
        local function hold(down) if down then moho64ui_Key(306, 'Shift', 'down') else moho64ui_Key(306, '', 'up') end WaitSeconds(0.3) end
        local function press(p, button, times, shift)
            moho64ui_MouseMove(p.x - 5, p.y) WaitSeconds(0.1) moho64ui_MouseMove(p.x, p.y) WaitSeconds(0.3)
            for i = 1, times or 1 do moho64ui_MouseButton(button or 'Left', true, p.x, p.y, shift and 'Shift' or '') moho64ui_MouseButton(button or 'Left', false, p.x, p.y, shift and 'Shift' or '') end
            WaitSeconds(0.4)
        end
        local function click(n, button, times) press(place(n), button, times) end
        local function sel()
            local out = {}
            for _, u in GetSelectedUnits() or {} do
                local name = '?' .. u:GetUnitId()
                for n, t in S do if t.id == u:GetEntityId() then name = n end end
                table.insert(out, name)
            end
            table.sort(out)
            return table.concat(out, ',')
        end
        local function clear() SelectUnits(nil) WaitSeconds(0.9) end
        local function offered()
            local orders, toggles, build = GetUnitCommandData(GetSelectedUnits())
            table.sort(orders)
            return table.concat(orders, ',') .. '|' .. table.getn(toggles) .. '|' .. table.getn(EntityCategoryGetUnitList(build))
        end
        local function box(a, b)
            local p, q = place(a), place(b)
            moho64ui_MouseMove(p.x - 25, p.y - 25) WaitSeconds(0.1) moho64ui_MouseButton('Left', true, p.x - 25, p.y - 25)
            for i = 1, 5 do moho64ui_MouseMove(p.x - 25 + (q.x - p.x + 50) * i / 5, p.y - 25 + (q.y - p.y + 50) * i / 5) WaitSeconds(0.05) end
            moho64ui_MouseButton('Left', false, q.x + 25, q.y + 25) WaitSeconds(0.4)
        end
        clear() click('gun')
        if vanilla then
            check('Vanilla: a click on an unfinished gun', sel(), '') clear() click('nuke') check('Vanilla: on an unfinished silo', sel(), '')
            box('gun', 'gun2') check('Vanilla: a box over two', sel(), '')
            return
        end
        check('a click on an unfinished gun', sel(), 'gun')
        check('offered: attack and stop alone', offered(), 'RULEUCC_Attack,RULEUCC_Stop|0|0')
        clear() click('plant') check('a click on another unfinished building', sel(), '')
        clear() click('tml') check('the tactical launcher', sel(), 'tml') check('offered', offered(), 'RULEUCC_Stop,RULEUCC_Tactical|0|0')
        clear() click('nuke') check('the strategic launcher', sel(), 'nuke') check('offered', offered(), 'RULEUCC_Nuke,RULEUCC_Stop|0|0')
        clear() box('gun', 'gun2') check('a box over two unfinished guns', sel(), 'gun,gun2')
        clear() box('gun', 'plant') check('a box over them and an unfinished generator', sel(), 'gun,gun2')
        clear() box('gun', 'power') check('a box with a finished building in it', sel(), 'power')
        clear() box('done', 't2') check('a box over a finished and an unfinished gun', sel(), 'done')
        clear() click('done', 'Left', 2) check('a double click on the finished gun', sel(), 'done')
        clear() click('t2', 'Left', 2) check('a double click on the unfinished gun', sel(), 't2')
        clear() UISelectionByCategory('STRUCTURE', false, false, false, false) WaitSeconds(0.3) check('a selection key', sel(), 'done,power')
        -- an order through the order mode and a real click on the map
        local function order(name, cap, where, shift)
            clear() home() click(name)
            GetCamera('WorldCamera'):SnapTo(where, { 3.14159, 1.45, 0 }, 100) WaitSeconds(0.6)
            CM.StartCommandMode('order', { name = cap }) WaitSeconds(0.2)
            if shift then hold(true) end
            press(view:Project(where), 'Left', 1, shift)
            if shift then hold(false) end
            WaitSeconds(0.3) CM.EndCommandMode(true)
        end
        local function q(n, k) look() local c = S[n].q and S[n].q[k or 1] return c and string.format('%d %s', c.type, c.target and 'unit' or 'place') or 'none' end
        local function near(n, k, w) local c = S[n].q[k] return c and VDist2(c.x, c.z, w[1], w[3]) < 6 or false end
        order('gun', 'RULEUCC_Attack', at.A) check('the gun has its target', q('gun'), '10 place') check('at the place clicked', near('gun', 1, at.A), true)
        check('one order', table.getn(S.gun.q), 1)
        local u = GetUnitById(S.gun.id)
        check('the interface shows it', table.getn(u:GetCommandQueue() or {}), 1)
        local g = moho64ui_OrderGraph(u, true) local legs = ''
        for k, v in g do if type(v) == 'table' then legs = legs .. k .. ' ' .. table.getn(v) .. ', ' end end
        LOG('TEST note the order lines: ' .. legs)
        check('its line is drawn with Shift', table.getn(g.legs or g.segments or {}) > 0, true)
        order('gun', 'RULEUCC_Attack', at.B, true) look() check('a second with Shift', table.getn(S.gun.q), 2) check('behind the first', near('gun', 2, at.B), true)
        clear() home() click('gun') IssueCommand('Stop') WaitSeconds(0.6) check('Stop clears them', q('gun'), 'none')
        order('gun', 'RULEUCC_Attack', at.A) order('gun', 'RULEUCC_Attack', at.B) look() check('without Shift the new one replaces', table.getn(S.gun.q) == 1 and near('gun', 1, at.B), true)
        order('gun', 'RULEUCC_Attack', at.A, true)
        order('tml', 'RULEUCC_Tactical', at.C) check('the tactical launcher has its target', q('tml'), '13 place')
        order('nuke', 'RULEUCC_Nuke', at.A) check('the strategic launcher has its target', q('nuke'), '12 place')
        order('nuke', 'RULEUCC_Nuke', at.B, true) look() check('and a second', table.getn(S.nuke.q), 2)
        -- a right click on an enemy's building with the unfinished tier 2 gun
        clear() home() click('t2') GetCamera('WorldCamera'):SnapTo({ S.enemy.x, S.enemy.y, S.enemy.z }, { 3.14159, 1.45, 0 }, 100) WaitSeconds(0.6)
        click('enemy', 'Right') check('a right click on an enemy building', q('t2'), '10 unit')
        -- nothing else reaches a site
        clear() home() click('tml')
        SetPaused(GetSelectedUnits(), true) IssueCommand('BuildSiloTactical') SetAutoMode(GetSelectedUnits(), true) GetSelectedUnits()[1]:ProcessInfo('SetPaused', 'true')
        SimCallback({ Func = 'GiveUnitsToPlayer', Args = { From = 1, To = 2 } }, true) WaitSeconds(1) look()
        check('not paused, not given, no missile ordered', tostring(S.tml.paused) .. S.tml.army .. table.getn(S.tml.q) .. S.tml.tacs, 'false110')
        ask({ what = 'script' }) WaitSeconds(0.5) look()
        check("a script's orders to other sites are refused", table.getn(S.ai.q) + table.getn(S.plant.q), 0)
        check('and no other kind to the gun', table.getn(S.gun.q) .. ' ' .. table.getn(S.tml.q), '2 1')
        WaitSeconds(3) look()
        local fired, unfinished = 0, true
        for n, t in S do if n ~= 'done' then fired = fired + t.shots end end
        for _, n in { 'gun', 'gun2', 'tml', 'nuke', 't2', 'plant' } do if S[n].fraction >= 1 then unfinished = false end end
        check('no shot before they stand', fired, 0) check('all still sites', unfinished, true)
        -- finished
        for _, n in { 'gun', 'tml', 'nuke', 't2' } do ask({ what = 'finish', name = n }) end
        clear() home() click('gun')
        for i = 1, 60 do look() if S.gun.fraction == 1 and S.nuke.fraction == 1 and S.tml.fraction == 1 and S.t2.fraction == 1 then break end WaitSeconds(1) end
        check('they stand', S.gun.fraction + S.nuke.fraction + S.tml.fraction + S.t2.fraction, 4)
        WaitSeconds(1) look() check('the gun keeps its targets', table.getn(S.gun.q), 2) check('and the launcher its two', table.getn(S.nuke.q), 2)
        check('the gun is still selected', sel(), 'gun')
        local all = offered() check('and offers what a finished gun does', all ~= 'RULEUCC_Attack,RULEUCC_Stop|0|0' and string.find(all, 'RULEUCC_RetaliateToggle') ~= nil, true)
        for i = 1, 40 do look() if S.gun.shots > 0 and S.t2.shots > 0 then break end WaitSeconds(1) end
        check('the gun fires by itself', S.gun.shots > 0, true) check('the tier 2 gun too', S.t2.shots > 0, true)
        check('the strategic launcher waits for its missile', S.nuke.shots .. ' ' .. table.getn(S.nuke.q), '0 2') LOG('TEST note its missile under way: ' .. tostring(S.nuke.work))
        ask({ what = 'ammo', name = 'nuke' })
        for i = 1, 40 do look() if S.nuke.shots > 0 then break end WaitSeconds(1) end
        for i = 1, 20 do if table.getn(S.nuke.q) < 2 then break end WaitSeconds(1) look() end -- (the order ends with the launch, seconds after the missile is made)
        check('and launches when it is there', S.nuke.shots .. ' ' .. table.getn(S.nuke.q), '1 1')
        for i = 1, 150 do look() if S.tml.shots > 0 then break end WaitSeconds(1) end
        for i = 1, 20 do if table.getn(S.tml.q) < 1 then break end WaitSeconds(1) look() end
        check('the tactical launcher built one and launched it', S.tml.shots .. ' ' .. table.getn(S.tml.q), '1 0')
        check('the other gun is a site still, without orders', S.gun2.fraction < 1 and table.getn(S.gun2.q) == 0, true)
    end
    run()
    LOG('TEST done: ' .. failed .. ' failed')
end)
