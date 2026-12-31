-- (ours, 2026-12-30; TODO 114, 274) the option Select Building Sites with real clicks. Off (and always in a Vanilla game): a click takes an
-- unfinished factory, which keeps the orders given to it, and no other site. On: a plain click takes the site too; nothing is offered for it
-- and nothing goes out with it but the self-destruct; boxes, double clicks, selection keys, Shift and control groups never take it.
ForkThread(function()
    local failed = 0
    local function check(what, got, want)
        if got == want then LOG('TEST ok   ' .. what .. ': ' .. tostring(got)) else failed = failed + 1 LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want)) end
    end
    local function run()
        WaitSeconds(6)
        local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
        local LO, Prefs = import('/moho64ui/reforged/lookopts.lua'), import('/lua/user/prefs.lua')
        local view = import('/lua/ui/game/worldview.lua').viewLeft
        local got, before = nil, _G.OnSync
        _G.OnSync = function() if Sync.Sites274 then got = {} for _, t in Sync.Sites274 do got[t.name] = t end end return before() end
        local function ask(args) got = nil SimCallback({ Func = 'Sites274', Args = args }, false) for i = 1, 300 do if got then return got end WaitSeconds(0.1) end error('no answer') end
        local at = ask({ what = 'make' })
        GetCamera('WorldCamera'):SnapTo({ at.middle.x, at.middle.y, at.middle.z }, { 3.14159, 1.45, 0 }, 150)
        WaitSeconds(1.5)
        local function place(n) return view:Project({ at[n].x, at[n].y, at[n].z }) end
        local function click(n, button, times)
            local p = place(n)
            moho64ui_MouseMove(p.x - 5, p.y) WaitSeconds(0.1) moho64ui_MouseMove(p.x, p.y) WaitSeconds(0.3)
            for i = 1, times or 1 do moho64ui_MouseButton(button or 'Left', true, p.x, p.y) moho64ui_MouseButton(button or 'Left', false, p.x, p.y) end
            WaitSeconds(0.4)
        end
        local function sel() -- the names of what is selected
            local out = {}
            for _, u in GetSelectedUnits() or {} do
                local name = '?' .. u:GetUnitId()
                for n, t in at do if t.id == u:GetEntityId() then name = n end end
                table.insert(out, name)
            end
            table.sort(out)
            return table.concat(out, ',')
        end
        local function clear() SelectUnits(nil) WaitSeconds(0.9) end
        local function size_of(t) local n = 0 for _ in t or {} do n = n + 1 end return n end

        check('off at the start', moho64ui_Looks().selectSites, false)
        clear() click('gun') check('off: a click on the site (a gun\'s: taken for its first target, TODO 304)', sel(), vanilla and '' or 'gun')
        clear() click('factory') check('off: a click on the unfinished factory', sel(), 'factory')
        if sel() == 'factory' then
            local f = GetSelectedUnits()[1]
            IssueBlueprintCommand('UNITCOMMAND_BuildFactory', 'uel0201', 2)
            WaitSeconds(1)
            check('the unfinished factory keeps its queue', size_of(SetCurrentFactoryForQueueDisplay(f)), 1)
        end
        Prefs.SetOption('reforged_select_sites', 1) LO.Apply() WaitSeconds(0.3)
        check('the option set', moho64ui_Looks().selectSites, not vanilla)
        clear() click('gun')
        if vanilla then check('Vanilla: a click on the site', sel(), '') return end
        check('on: a click on the site', sel(), 'gun')
        local orders, toggles, build = GetUnitCommandData(GetSelectedUnits())
        check('attack and stop offered, nothing else (TODO 304)', size_of(orders), 2) check('no switches offered', size_of(toggles), 0)
        check('nothing to build offered', size_of(EntityCategoryGetUnitList(build)), 0)
        IssueCommand('Stop') SetPaused(GetSelectedUnits(), true)
        SimCallback({ Func = 'GiveUnitsToPlayer', Args = { From = 1, To = 2 } }, true) WaitSeconds(1)
        local now = ask({ what = 'look' })
        check('not given away', now.gun.army, 1) check('not paused', now.gun.paused, false) check('still a site', now.gun.fraction < 1 and now.gun.fraction > 0, true)
        local p = place('enemy gun') moho64ui_MouseMove(p.x, p.y) WaitSeconds(0.4)
        check("the enemy's site is under the mouse", (GetRolloverInfo() or {}).blueprintId, 'ueb2302')
        click('enemy gun') check("the enemy's site", sel(), '')
        clear() click('radar') check('a building that upgrades', sel(), 'radar')
        clear() click('gun', 'Left', 2) check('a double click', sel(), 'gun')
        clear() UISelectionByCategory('STRUCTURE', false, false, false, false) WaitSeconds(0.3) check('a selection key', sel(), 'factory,power,radar')
        clear() click('power') check('a finished building', sel(), 'power')
        moho64ui_MouseMove(place('gun').x, place('gun').y)
        -- a box over both guns' sites and the power plant, then over the sites alone
        local function box(a, b)
            local p, q = place(a), place(b)
            moho64ui_MouseMove(p.x - 25, p.y - 25) WaitSeconds(0.1) moho64ui_MouseButton('Left', true, p.x - 25, p.y - 25)
            for i = 1, 5 do moho64ui_MouseMove(p.x - 25 + (q.x - p.x + 50) * i / 5, p.y - 25 + (q.y - p.y + 50) * i / 5) WaitSeconds(0.05) end
            moho64ui_MouseButton('Left', false, q.x + 25, q.y + 25) WaitSeconds(0.4)
        end
        clear() box('gun', 'power') check('a box over two sites and a finished building', sel(), 'power')
        clear() box('gun', 'gun2') check('a box over two sites, guns both (TODO 304)', sel(), 'gun,gun2')
        -- a control group made with a site in it brings back nothing while it is unfinished
        clear() click('gun') local groups = import('/lua/ui/game/selection.lua')
        groups.AddSelectionSet('7', GetSelectedUnits()) clear() groups.ApplySelectionSet('7') WaitSeconds(0.3) check('a control group of the site', sel(), '')
        -- the engineer's own click: the right click helps, as before
        clear() click('gun2 builder') check('the engineer', sel(), 'gun2 builder')
        local e = GetSelectedUnits()[1]
        IssueCommand('Stop') WaitSeconds(1) click('gun', 'Right') WaitSeconds(0.5)
        local q = e:GetCommandQueue()[1]
        LOG('TEST note: the right click gave ' .. tostring(q and q.type)) check('the right click on a site helps', q ~= nil and (q.type == 'Repair' or q.type == 'Guard'), true)
        -- a site that is finished while it is selected becomes an ordinary building
        clear() click('shield') check('the shield generator site', sel(), 'shield')
        orders, toggles = GetUnitCommandData(GetSelectedUnits()) check('its switch is not offered', size_of(toggles), 0)
        for i = 1, 120 do now = ask({ what = 'look' }) if now.shield.fraction == 1 then break end WaitSeconds(1) end
        WaitSeconds(1) check('finished, still selected', sel(), 'shield')
        orders, toggles = GetUnitCommandData(GetSelectedUnits()) check('its switch is offered now', size_of(toggles), 1)
        -- the self-destruct
        clear() click('gun') import('/lua/ui/game/confirmunitdestroy.lua').ConfirmUnitDestruction() WaitSeconds(7)
        now = ask({ what = 'look' }) check('the self-destruct destroys the site', now.gun.id, 'dead') check('the other site stands', now.gun2.id ~= 'dead', true)
        for i = 1, 90 do now = ask({ what = 'look' }) if now.factory.fraction == 1 then break end WaitSeconds(1) end
        local n = 0
        for i = 1, 60 do UISelectionByCategory('uel0201', false, false, false, false) n = size_of(GetSelectedUnits()) if n > 0 then break end WaitSeconds(1) end
        check('the factory, once it stands, builds what it was told before', n > 0, true)
    end
    run()
    LOG('TEST done: ' .. failed .. ' failed')
end)
