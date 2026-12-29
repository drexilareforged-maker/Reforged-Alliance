-- (ours, 2026-12-29; TODO 239, reported points 2, 4, 8 and the wishes about the spawn window) an earlier step of a fitted upgrade is not
-- offered (every unit with upgrades, then real commanders and clicks); the Cybran tier 1 symbols; strokes lie on the hills; the search's case.
-- panel239_sim.lua makes the units. Runs in a Vanilla game too (there the upgrades and the symbols are the original's).
ForkThread(function()
    WaitSeconds(3)
    local van = import('/moho64ui/reforged/mode.lua').Vanilla()
    local bad = 0
    local function check(what, got, want) local ok = got == want if not ok then bad = bad + 1 end
        LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got) .. (ok and '' or ', want ' .. tostring(want))) end
    LOG('TEST note: vanilla ' .. tostring(van))
    local E, EC = import('/moho64ui/reforged/enhance.lua'), import('/lua/enhancementcommon.lua')

    -- 1. every unit with upgrades: each step fitted in turn (a stand-in unit), every earlier step looked at
    if not van then
        local real, have = EC.GetEnhancements, {}
        EC.GetEnhancements = function() return have end
        local units, pairs_, offered, planned, later, other, names = 0, 0, 0, 0, 0, 0, {}
        for id, bp in __blueprints do
            if type(id) == 'string' and type(bp) == 'table' and type(bp.Enhancements) == 'table' then
                units = units + 1
                local all = bp.Enhancements
                local u = { GetBlueprint = function() return bp end, GetEntityId = function() return 'x239' end, GetCommandQueue = function() return {} end, IsDead = function() return false end }
                for fit, e in all do
                    if type(e) == 'table' and e.Slot and not e.RemoveEnhancements then
                        have = { [e.Slot] = fit }
                        local line = E.Line(u, fit)
                        local early = {} for _, s in line do if s ~= fit then early[s] = true end end
                        for ask, a in all do
                            if type(a) == 'table' and a.Slot == e.Slot and ask ~= fit and not a.RemoveEnhancements then
                                local items = { { type = 'enhancement', id = ask } }
                                E.Adjust(items, u)
                                local list, removal = E.Plan(u, ask, {})
                                if early[ask] then
                                    pairs_ = pairs_ + 1
                                    if not items[1].Disabled then offered = offered + 1 table.insert(names, id .. ' ' .. fit .. '>' .. ask) end
                                    if not list or list[1] or removal then planned = planned + 1 end
                                elseif table.find(E.Line(u, ask), fit) then   -- (a later step, the ones between come by themselves)
                                    if items[1].Disabled or not list or list[table.getn(list)] ~= ask or removal then later = later + 1 end
                                elseif items[1].Disabled or not removal then
                                    other = other + 1
                                    LOG('TEST note: not offered: ' .. id .. ' ' .. fit .. '>' .. ask .. ', disabled ' .. tostring(items[1].Disabled) .. ', plan ' .. tostring(list and table.concat(list, ' ')) .. ', its removal in the blueprint ' .. tostring(all[fit .. 'Remove'] ~= nil))
                                end
                            end
                        end
                    end
                end
            end
        end
        EC.GetEnhancements = real
        LOG('TEST note: ' .. units .. ' units with upgrades, ' .. pairs_ .. ' pairs of a fitted step and an earlier one')
        table.sort(names) for i = 1, math.min(12, table.getn(names)) do LOG('TEST note: offered backwards: ' .. names[i]) end
        check('earlier steps offered in the tab', offered, 0)
        check('earlier steps a click would order', planned, 0)
        check('next steps no longer offered', later, 0)
        check('other upgrades of the slot no longer offered', other, 0)
    end

    -- 2. real units: the click itself
    local got, before = nil, OnSync
    function OnSync() before() if Sync.Panel239 then got = Sync.Panel239 end end
    SimCallback({ Func = 'Panel239', Args = {} }, false)
    for k = 1, 80 do if got then break end WaitSeconds(0.25) end
    WaitSeconds(1)
    local UIUtil, asked = import('/lua/ui/uiutil.lua'), 0
    local Dialog = UIUtil.QuickDialog
    UIUtil.QuickDialog = function() asked = asked + 1 end
    if not van then
        for _, c in got.list do
            local u = GetUnitById(c.e)
            SelectUnits({ u }) WaitSeconds(0.4)
            asked = 0
            local slot = u:GetBlueprint().Enhancements[c.ask].Slot
            check(c.bp .. ' wears', (EC.GetEnhancements(c.e) or {})[slot], c.fit)
            import('/lua/ui/game/construction.lua').OnClickHandler({ Data = { type = 'enhancement', id = c.ask, enhTable = u:GetBlueprint().Enhancements[c.ask] } }, { Left = true })
            WaitSeconds(0.4)
            check(c.bp .. ' ' .. c.fit .. ', click on ' .. c.ask .. ': questions, orders', asked .. ' ' .. table.getn(u:GetCommandQueue() or {}), '0 0')
        end
    end
    UIUtil.QuickDialog = Dialog
    SelectUnits(nil)

    -- 3. the symbols
    local bot, tank = __blueprints.url0106.StrategicIconName, __blueprints.url0107.StrategicIconName
    LOG('TEST note: symbols: Hunter ' .. bot .. ', Mantis ' .. tank .. ', the UEF tank ' .. __blueprints.uel0201.StrategicIconName)
    check('the Hunter and the Mantis share a symbol', bot == tank, van)

    -- 4. the spawn window's search
    local F = import('/lua/ui/dialogs/createunitfilters.lua').Filters
    local search, testing
    for _, f in F do if f.key == 'custominput' then search = f.sortFunc elseif f.key == 'testing' then testing = f.choices[1].sortFunc end end
    check('search uel0001', search('uel0001', 'uel0001'), true)
    check('search UEL0001', search('uel0001', 'UEL0001'), true)
    check('search uEl', search('uel0001', 'uEl'), true)
    check('search uel for an Aeon unit', search('ual0001', 'UEL'), false)
    local bp, old = __blueprints.uel0201, __blueprints.uel0201.Description
    local ok = pcall(function() bp.Description = 'Средний танк Ёж' end)
    if ok and bp.Description ~= old then
        for _, t in { 'Средний', 'средний', 'СРЕДНИЙ ТАНК', 'средний танк ёж' } do check('search ' .. t, search('uel0201', t), true) end
        check('search тяжёлый', search('uel0201', 'тяжёлый'), false)
        bp.Description = 'Medium Tank'
        for _, t in { 'medium', 'MEDIUM TANK', 'm*dium' } do check('search ' .. t, search('uel0201', t), true) end
        bp.Description = old
    else LOG('TEST note: the blueprints cannot be written: no Russian case') end
    if testing then
        local n, list = 0, {}
        for _, id in EntityCategoryGetUnitList(categories.ALLUNITS) do if testing(id) then n = n + 1 table.insert(list, id) end end
        table.sort(list) LOG('TEST note: for testing: ' .. table.concat(list, ' '))
        for _, id in { 'xab1401', 'xrb0104', 'xrb0204', 'xrb0304', 'uel0001', 'ual0001', 'url0001', 'xsl0001' } do check('for testing: ' .. id, testing(id), true) end
        check('for testing: not a tank', testing('uel0201'), false)
        local W = import('/lua/ui/dialogs/createunit.lua')
        W.CreateDialog(100, 50) WaitSeconds(0.6)
        local d = W.ReforgedDialogForTests()
        check('the window has room for its list', d.unitList.Height() > 150, true)
        moho64ui_CaptureForTests('D:/sc64-build/r106/h/out/panel-w/window.png') WaitSeconds(1)
        d:Destroy()
    end

    -- 5. a long stroke over the hills: how much of what is drawn lies under the ground
    local P, Set, drawn = import('/moho64ui/reforged/paint.lua'), moho64ui_SetPaint, {}
    _G.moho64ui_SetPaint = function(list) drawn = list Set(list) end
    local mx, mz = SessionGetScenarioInfo().size[1], SessionGetScenarioInfo().size[2]
    local strokes, best, bestHills = {}, nil, -1
    for i = 1, 9 do
        local z, pts, low, high = mz * i / 10, {}, 1e9, -1e9
        for k = 0, 10 do
            local x = mx * (0.1 + 0.08 * k)
            local g, s = moho64ui_TerrainHeightAt(x, z)
            table.insert(pts, x) table.insert(pts, math.max(g, s) + 0.3) table.insert(pts, z)
        end
        table.insert(strokes, pts)
    end
    local own = GetFocusArmy()
    local list = {} for _, p in strokes do table.insert(list, { army = own, points = p, color = 1, tick = 1 }) end
    local t0 = GetSystemTimeSeconds()
    P.Received(list)
    LOG(string.format('TEST note: nine strokes across the map shown in %.1f ms', (GetSystemTimeSeconds() - t0) * 1000))
    local under, all, lines, far = 0, 0, 0, 0
    for _, s in drawn do
        local p = s.points
        for k = 1, table.getn(p) - 5, 3 do
            lines = lines + 1
            local len = math.max(1, math.floor(VDist2(p[k], p[k + 2], p[k + 3], p[k + 5])))
            for j = 0, len do
                local f = j / len
                local x, y, z = p[k] + (p[k + 3] - p[k]) * f, p[k + 1] + (p[k + 4] - p[k + 1]) * f, p[k + 2] + (p[k + 5] - p[k + 2]) * f
                local g, w = moho64ui_TerrainHeightAt(x, z)
                if g then
                    all = all + 1
                    if math.max(g, w) > y then under = under + 1 end
                    far = math.max(far, y - math.max(g, w))
                end
            end
        end
    end
    LOG(string.format('TEST note: %d strokes, %d lines, %d of %d places under the ground (%.1f %%), highest above it %.1f', table.getn(drawn), lines, under, all, 100 * under / math.max(all, 1), far))
    check('under 1 % of the strokes under the ground', under / math.max(all, 1) < 0.01, true)
    check('nowhere more than 2 above it', far < 2, true)
    check('the engine takes the lines (20000)', lines < 20000, true)
    GetCamera('WorldCamera'):SnapTo({ mx * 0.7, 20, mz * 0.3 }, { 3.14159, 1.2, 0 }, 420) WaitSeconds(2)
    moho64ui_CaptureForTests('D:/sc64-build/r106/h/out/panel-w/strokes.png') WaitSeconds(1)
    LOG('TEST done: ' .. bad .. ' failed')
end)
