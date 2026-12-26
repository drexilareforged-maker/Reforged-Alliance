-- (ours, 2026-12-26; TODO 116) the right button held with a group selected: the places shown, turned with the mouse, against where the units stop
ForkThread(function()
    WaitSeconds(4)
    local bad = 0
    local function check(what, ok, more) if not ok then bad = bad + 1 end LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. (more and (': ' .. more) or '')) end
    local got, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.FormView116 then got = Sync.FormView116 end return before() end
    local kinds = { { 'uel0201', 10 }, { 'uel0103', 4 }, { 'uel0104', 3 }, { 'uel0307', 2 }, { 'uel0303', 3 } }
    local AIR = false
    if AIR then table.insert(kinds, { 'uea0102', 6 }) end
    SimCallback({ Func = 'FormView116', Args = { a = GetFocusArmy(), kinds = kinds } }, false)
    for k = 1, 60 do if got then break end WaitSeconds(0.25) end
    if not got or got.none then LOG('TEST FAIL no scene') ExitApplication() return end
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local function ghosts() local out = {} local all = moho64ui_HandedGhosts() for _, g in all do if string.sub(g.blueprint, 3, 3) ~= 'b' then table.insert(out, g) end end return out end
    UISelectionByCategory('MOBILE', false, false, false, false)
    local units = EntityCategoryFilterOut(categories.COMMAND, GetSelectedUnits() or {})
    SelectUnits(units) WaitSeconds(0.3)
    check('the group is selected', table.getn(units) == got.count, table.getn(units) .. ' of ' .. got.count)
    GetCamera('WorldCamera'):SnapTo(got.site, nil, 90)
    WaitSeconds(2)
    local p = view:Project({ got.site[1] + 12, got.site[2], got.site[3] + 12 })
    local q = view:Project({ got.site[1] + 30, got.site[2], got.site[3] + 12 })
    moho64ui_MouseMove(p.x - 6, p.y) WaitSeconds(0.1) moho64ui_MouseMove(p.x, p.y) WaitSeconds(0.2)
    check('nothing shown before the press', table.getn(ghosts()) == 0)
    moho64ui_MouseButton('Right', true, p.x, p.y) WaitSeconds(0.2)
    check('nothing shown in the first half second', table.getn(ghosts()) == 0)
    WaitSeconds(0.8)
    local first = ghosts()
    check('a place for every unit while the button is held', table.getn(first) == got.count, table.getn(first) .. '')
    moho64ui_MouseMove(q.x, q.y) WaitSeconds(0.5)
    local turned = ghosts()
    local moved = 0
    for i, g in turned do if first[i] and VDist2(g.x, g.z, first[i].x, first[i].z) > 1 then moved = moved + 1 end end
    check('the places turn with the mouse', moved > got.count / 2, moved .. ' moved')
    moho64ui_CaptureForTests('D:/sc64-build/round95/pics/formview' .. (AIR and '-air' or '') .. math.mod(GetGameTimeSeconds() * 10, 1000) .. '.png') WaitSeconds(1)
    moho64ui_MouseButton('Right', false, q.x, q.y) WaitSeconds(0.5)
    check('gone after the release', table.getn(ghosts()) == 0)
    local c = (units[1]:GetCommandQueue() or {})[1]
    check('the order is a formation move', c and c.type == 'FormMove', tostring(c and c.type))
    local t0 = GameTick()
    for k = 1, 200 do
        WaitSeconds(0.5)
        local busy = 0
        for _, u in units do if table.getn(u:GetCommandQueue() or {}) > 0 then busy = busy + 1 end end
        if busy == 0 then break end
    end
    WaitSeconds(3)
    LOG('TEST note: arrived after ' .. (GameTick() - t0) .. ' ticks')
    local worst, sum, far = 0, 0, 0
    local free = table.copy(turned)
    for _, u in units do
        local at, id, best, bi = u:GetPosition(), u:GetBlueprint().BlueprintId, 1e9, nil
        for i, g in free do if g.blueprint == id then local d = VDist2(at[1], at[3], g.x, g.z) if d < best then best, bi = d, i end end end
        if bi then free[bi] = nil end
        worst = math.max(worst, best) sum = sum + best if best > 2.5 then far = far + 1 end
    end
    check('the units stop where the places were shown', far == 0, string.format('mean %.2f, worst %.2f, over 2.5: %d of %d', sum / got.count, worst, far, got.count))
    LOG('TEST done: ' .. bad .. ' failed') ExitApplication()
end)
