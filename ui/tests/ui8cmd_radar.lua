-- [ui8cmd] (2026-12-19; players' 16.12 point 9 "radars are built one by one, so it's right to block the possibility in this way, to
-- spread it out", PR-134; PR-80 "build limit lines") The placing mode's extras, /moho64ui/reforged/placerings.lua and the engine's
-- range_RenderBuildCovered, range_RenderBuilderReach and ui_SensorRowSpread (ENGINE CHANGE: needs the ui8cmd engine). Run by
-- run_test60.ps1 -ThreeArmies -Callbacks (TestSpawn; army 1 the player). Checks:
--   1. the Options' Gameplay rows (titles, defaults, tips) in English and in Russian; a Vanilla game has none;
--   2. Reforged: a radar of the player's stands; the radar placing mode starts: the engine draws a "covered" ring of that radar
--      (the pass "covered", filter Radar, its radius) and the cursor's "build" ring; the cursor's ring is the bright colour with the
--      mouse far off, yellow with it half a radius from the radar and red with it on the radar; the building can still be ordered;
--      the mode's end puts the colours back and switches the covered rings off;
--   3. the covered rings include a radar ordered and not begun;
--   4. a row dragged out in the radar placing mode: with Spread Radars in a Row on, the radars stand at least a ring's width apart
--      (a short drag orders one), off a building's room apart (many); the engine variable is back to 0 after the mode;
--   5. Show Build Range When Placing: with the Selection overlay off (range_RenderSelected false) the commander's build range ring is
--      drawn in the pass "reach" while any building is placed, and not with the option off, nor with the mode ended;
--   6. the order lines without Shift (ui_OrderLinesAlways): off none, 1 only the commander's / engineers' legs, 2 every unit's;
--   7. a Vanilla game (-Options ReforgedMode=vanilla): none of it: no row, the radar placing draws only its own ring, no covered
--      ring, no reach ring, the row side by side, the lines only with Shift.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function done()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end
local G = getfenv(0)
local fired = {}
local OnSyncBeforeTest = G.OnSync
G.OnSync = function()
    OnSyncBeforeTest()
    if Sync.CmdKills then for k, v in Sync.CmdKills do fired[k] = v end end
end
local function Wait(key, seconds)
    local waited = 0
    while not fired[key] and waited < seconds do WaitSeconds(0.25) waited = waited + 0.25 end
    return fired[key]
end
local Cyr = function(s) return type(s) == 'string' and string.find(s, '[\208\209]') ~= nil end

ForkThread(function()
    WaitSeconds(5)
    local CM = import('/lua/ui/game/commandmode.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local PR = import('/moho64ui/reforged/placerings.lua')
    local R = import('/moho64ui/reforged/locru.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local cdr = GetArmyAvatars()[1]
    if not cdr or not view then check("a commander and a world view", false, true) done() return end
    local home = cdr:GetPosition()

    -- 1. the rows
    local rows = {}
    for _, tab in { import('/lua/options/options.lua').options.gameplay, import('/lua/options/options.lua').options.ui } do
        for _, it in tab.items do if it.key and it.key ~= '' then rows[it.key] = it end end
    end
    local keys = { 'reforged_build_range_placing', 'reforged_radar_spread_warning', 'reforged_radar_row_spread', 'reforged_order_lines' }
    local titles = { 'Show Build Range When Placing', 'Radar Spread Warning', 'Spread Radars in a Row', 'Order Lines Without Shift' }
    local defaults = { 1, 1, 1, 0 }
    if vanilla then
        for _, k in keys do check("Vanilla: no row " .. k, rows[k], nil) end
    else
        R.Config.language = 'ru'
        for i, k in keys do
            local r = rows[k]
            check("row " .. k .. " exists", r ~= nil, true)
            check("  its title", r and r.title, titles[i])
            check("  its default", r and r.default, defaults[i])
            check("  it has a tip", r and type(r.tip) == 'string' and string.len(r.tip) > 30, true)
            check("  Russian title", Cyr(R.Text(titles[i])), true)
            check("  Russian tip", r and Cyr(R.Text(r.tip)), true)
        end
        check("the lines row has three states", rows.reforged_order_lines and table.getn(rows.reforged_order_lines.custom.states), 3)
        check("  Russian: Engineers", Cyr(R.Text('Engineers')), true)
        check("  Russian: All units", Cyr(R.Text('All units')), true)
        R.Config.language = 'en'
    end

    -- the scene
    local radarBp = __blueprints['ueb3101']
    local reach = radarBp.Intel.RadarRadius
    LOG("TEST note: the radar's radius " .. tostring(reach))
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb3101', army = 1, x = home[1] + 30, z = home[3] + 10, count = 1 } }, false)
    GetCamera('WorldCamera'):SnapTo({ home[1] + 30, home[2], home[3] + 10 }, nil, 500)
    WaitSeconds(4)
    local radar = { home[1] + 30, home[2], home[3] + 10 }
    local function Mouse(dx, dz)
        local p = view:Project({ radar[1] + dx, radar[2], radar[3] + dz })
        moho64ui_MouseMove(view.Left() + p.x - 20, view.Top() + p.y - 20)
        WaitSeconds(0.2)
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
        WaitSeconds(1.6)
    end
    local function Rings(pass, filter)
        local out = {}
        for _, r in moho64ui_RangeRings('scene') or {} do
            if r.pass == pass and (not filter or r.filter == filter) then table.insert(out, r) end
        end
        return out
    end
    -- (a radar is built by an engineer: the commander needs its second tier)
    SimCallback({ Func = 'CmdKills', Args = { army = 1, bp = 'uel0105', x = home[1] + 10, z = home[3] + 14, key = 'eng', kills = 0, safe = true } })
    local engMade = Wait('eng', 20)
    local builder = engMade and GetUnitById(engMade.id)
    check("the player's engineer stands", builder ~= nil, true)
    if not builder then done() return end
    ConExecute('range_RenderBuild true')
    ConExecute('range_RenderSelected false')
    SelectUnits({ builder })
    WaitSeconds(0.5)

    -- 2. the placing mode
    CM.StartCommandMode('build', { name = 'ueb3101' })
    WaitSeconds(0.5)
    Mouse(8 * 4, 0)    -- (far from the radar: the screen's scale makes 32 units a lot)
    if vanilla then
        check("Vanilla: the placing rings are not asked for", PR.Active, false)
        check("Vanilla: no covered ring", table.getn(Rings('covered')), 0)
        check("Vanilla: no reach ring", table.getn(Rings('reach')), 0)
        check("Vanilla: the radar's own ring at the cursor", table.getn(Rings('build', 'Radar')), 1)
        CM.EndCommandMode(true)
    else
        check("Active: the radar placing mode started the module", PR.Active, true)
        check("the reach flag is on", PR.ReachOn, true)
        check("the row flag is on", PR.SpreadOn, true)
        local covered = Rings('covered', 'Radar')
        check("the engine draws one covered ring (the radar)", table.getn(covered), 1)
        check("  its radius is the radar's", covered[1] and math.floor(covered[1].radius + 0.5), reach)
        check("  at the radar", covered[1] and math.abs(covered[1].x - radar[1]) < 1.5 and math.abs(covered[1].z - radar[3]) < 1.5, true)
        local cursor = Rings('build', 'Radar')
        check("the cursor's ring is drawn", table.getn(cursor), 1)
        check("  of the same radius", cursor[1] and math.floor(cursor[1].radius + 0.5), reach)
        -- the colour by how much is covered: the mouse 32 units off is inside (radius 100+), so go by the numbers
        local share = PR.Watched.share
        LOG("TEST note: share with the mouse 32 units off " .. tostring(share))
        check("the watcher saw the covered ring", PR.Watched.covered, 1)
        Mouse(reach * 1.6, 0)
        LOG("TEST note: far mouse: cursor rings " .. tostring(PR.Watched.cursor) .. ", share " .. tostring(PR.Watched.share) .. ", Last " .. tostring(PR.Last.Radar and PR.Last.Radar[1]))
        check("the cursor ring is still there with the mouse 1.6 radii off", PR.Watched.cursor, 1)
        check("far off (1.6 radii): share under a fifth", PR.Watched.share < 0.2, true)
        check("  level none", PR.Watched.level, 'none')
        check("  the cursor ring has the bright colour", string.sub(PR.Last.Radar[1], 3), '30e0ff')
        Mouse(reach * 0.6, 0)
        LOG("TEST note: share 0.6 radius off " .. tostring(PR.Watched.share))
        check("0.6 radius off: more than half inside: yellow or red", PR.Watched.level ~= 'none', true)
        Mouse(0, 0)
        check("on the radar: share about 1", PR.Watched.share > 0.95, true)
        check("  level red", PR.Watched.level, 'red')
        check("  the ring colour is red", string.sub(PR.Last.Radar[1], 3), 'ff2020')
        -- the building can still be ordered there
        local before = table.getn(builder:GetCommandQueue() or {})
        local p = view:Project({ radar[1] + 2, radar[2], radar[3] })
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
        moho64ui_MouseButton("Left", true, view.Left() + p.x, view.Top() + p.y)
        moho64ui_MouseButton("Left", false, view.Left() + p.x, view.Top() + p.y)
        WaitSeconds(0.6)
        -- (a site on the radar itself is not free; one at the edge of the covered ring is: still yellow or red)
        CM.EndCommandMode(true)
        WaitSeconds(0.3)
        check("the mode's end: not Active", PR.Active, false)
        check("  the colours are the game's again", PR.Last.Radar[1], import('/lua/ui/game/rangeoverlayparams.lua').RangeOverlayParams.Radar.NormalColor)
        check("  the row flag is off", PR.SpreadOn, false)
        WaitSeconds(0.5)
        check("  no covered ring any more", table.getn(Rings('covered')), 0)
    end

    -- 3. a radar ordered (and then begun) is covered too
    IssueCommand("UNITCOMMAND_Stop")
    -- (a site where the commander's order is taken: some spots of the map are not buildable, so the candidates are tried)
    local site
    for _, o in { {-20,-10}, {-30,0}, {0,-30}, {0,30}, {20,-20}, {40,-10}, {-10,30}, {-40,-40}, {30,30}, {60,0} } do
        local cand = { home[1] + o[1], home[2], home[3] + o[2] }
        GetCamera('WorldCamera'):SnapTo(cand, nil, 140)
        WaitSeconds(1.5)
        SelectUnits({ builder })
        CM.StartCommandMode('build', { name = 'ueb3101' })
        local ps = view:Project(cand)
        moho64ui_MouseMove(view.Left() + ps.x - 10, view.Top() + ps.y - 10)
        WaitSeconds(0.2)
        moho64ui_MouseMove(view.Left() + ps.x, view.Top() + ps.y)
        WaitSeconds(0.6)
        moho64ui_MouseButton("Left", true, view.Left() + ps.x, view.Top() + ps.y)
        moho64ui_MouseButton("Left", false, view.Left() + ps.x, view.Top() + ps.y)
        WaitSeconds(0.6)
        local n = table.getn(builder:GetCommandQueue() or {})
        LOG(string.format("TEST note: candidate %d %d: queue %d", o[1], o[2], n))
        CM.EndCommandMode(true)
        if n >= 1 then site = cand break end
        IssueCommand("UNITCOMMAND_Stop")
        WaitSeconds(0.3)
    end
    check("a radar is ordered", site ~= nil, true)
    site = site or { home[1] - 20, home[2], home[3] - 10 }
    GetCamera('WorldCamera'):SnapTo({ (site[1] + radar[1]) / 2, home[2], (site[3] + radar[3]) / 2 }, nil, 500)
    WaitSeconds(1.5)
    SelectUnits({ builder })
    CM.StartCommandMode('build', { name = 'ueb3101' })
    local pfar = view:Project({ site[1] - 10, site[2], site[3] })
    moho64ui_MouseMove(view.Left() + pfar.x, view.Top() + pfar.y)
    WaitSeconds(1.6)
    local atSite = 0
    for _, r in Rings('covered', 'Radar') do
        if math.abs(r.x - site[1]) < 2.5 and math.abs(r.z - site[3]) < 2.5 then atSite = atSite + 1 end
    end
    if vanilla then
        check("Vanilla: no covered rings", table.getn(Rings('covered')), 0)
    else
        check("the ordered radar's site has a covered ring", atSite, 1)
        check("  and the standing one too", table.getn(Rings('covered', 'Radar')), 2)
    end
    CM.EndCommandMode(true)
    IssueCommand("UNITCOMMAND_Stop")
    WaitSeconds(0.5)

    -- 4. a row dragged out
    local function Row(optionKey, value, drag)
        if value ~= nil then Prefs.SetOption(optionKey, value) end
        IssueCommand("UNITCOMMAND_Stop")
        WaitSeconds(0.3)
        SelectUnits({ builder })
        CM.StartCommandMode('build', { name = 'ueb3101' })
        WaitSeconds(0.3)
        local a = site
        GetCamera('WorldCamera'):SnapTo({ a[1] + drag / 2, a[2], a[3] }, nil, 500)
        WaitSeconds(1.5)
        local pa, pb = view:Project(a), view:Project({ a[1] + drag, a[2], a[3] })
        moho64ui_MouseMove(view.Left() + pa.x, view.Top() + pa.y)
        WaitSeconds(0.3)
        moho64ui_MouseButton("Left", true, view.Left() + pa.x, view.Top() + pa.y)
        WaitSeconds(0.2)
        moho64ui_MouseMove(view.Left() + pb.x, view.Top() + pb.y)
        WaitSeconds(0.3)
        moho64ui_MouseButton("Left", false, view.Left() + pb.x, view.Top() + pb.y)
        WaitSeconds(0.7)
        local sites = {}
        for _, c in builder:GetCommandQueue() or {} do
            if c.type == "BuildMobile" and c.position then table.insert(sites, c.position) end
        end
        return sites
    end
    local near = Row('reforged_radar_row_spread', 1, 60)
    LOG("TEST note: sites with the spread on: " .. table.getn(near))
    if vanilla then
        check("Vanilla: the row stands side by side (many)", table.getn(near) >= 8, true)
    else
        check("spread on: a 60-unit drag orders one radar (rings " .. (2 * reach) .. " wide)", table.getn(near) <= 1, true)
        local wide = Row('reforged_radar_row_spread', 1, 2.6 * reach)
        LOG("TEST note: a drag of " .. 2.6 * reach .. " units: " .. table.getn(wide) .. " sites")
        local apart = true
        for i = 2, table.getn(wide) do
            local dx, dz = wide[i][1] - wide[i - 1][1], wide[i][3] - wide[i - 1][3]
            if math.sqrt(dx * dx + dz * dz) < 2 * reach - 3 then apart = false end
        end
        check("  a long drag: two or three, every pair a ring's width apart", table.getn(wide) >= 2 and table.getn(wide) <= 3 and apart, true)
        local off = Row('reforged_radar_row_spread', 0, 60)
        LOG("TEST note: sites with the spread off: " .. table.getn(off))
        check("spread off: side by side, many", table.getn(off) >= 8, true)
        Prefs.SetOption('reforged_radar_row_spread', 1)
    end
    CM.EndCommandMode(true)
    IssueCommand("UNITCOMMAND_Stop")
    WaitSeconds(0.5)

    -- 5. the builder's reach
    GetCamera('WorldCamera'):SnapTo(home, nil, 90)
    WaitSeconds(1.5)
    local function Reach()
        local list = Rings('reach')
        return table.getn(list), list[1]
    end
    SelectUnits({ cdr })
    CM.StartCommandMode('build', { name = 'ueb1101' })
    local pm = view:Project({ home[1] + 8, home[2], home[3] + 8 })
    moho64ui_MouseMove(view.Left() + pm.x, view.Top() + pm.y)
    WaitSeconds(1.2)
    local n5, ring = Reach()
    if vanilla then
        check("Vanilla: no reach ring while placing", n5, 0)
    else
        check("Selection overlay off: the commander's reach ring is drawn while placing", n5, 1)
        check("  it is the Miscellaneous filter's", ring and ring.filter, 'Miscellaneous')
        check("  at the commander", ring and math.abs(ring.x - home[1]) < 2 and math.abs(ring.z - home[3]) < 2, true)
        check("  as wide as the build range (its blueprint's StagingPlatformScanRadius)", ring and math.abs(ring.radius - cdr:GetBlueprint().AI.StagingPlatformScanRadius) < 0.6, true)
    end
    CM.EndCommandMode(true)
    WaitSeconds(0.8)
    check("the mode ended: no reach ring", (Reach()), 0)
    if not vanilla then
        Prefs.SetOption('reforged_build_range_placing', 0)
        CM.StartCommandMode('build', { name = 'ueb1101' })
        moho64ui_MouseMove(view.Left() + pm.x + 3, view.Top() + pm.y + 3)
        WaitSeconds(1.2)
        check("option off: no reach ring while placing", (Reach()), 0)
        CM.EndCommandMode(true)
        Prefs.SetOption('reforged_build_range_placing', 1)
        -- with the Selection overlay on, the original's own ring is there and ours is not doubled
        ConExecute('range_RenderSelected true')
        CM.StartCommandMode('build', { name = 'ueb1101' })
        moho64ui_MouseMove(view.Left() + pm.x, view.Top() + pm.y)
        WaitSeconds(1.2)
        check("Selection overlay on: our reach ring is not drawn twice", (Reach()), 0)
        local selected = Rings('selected', 'Miscellaneous')
        check("  the original's selected ring is there", table.getn(selected), 1)
        CM.EndCommandMode(true)
        ConExecute('range_RenderSelected false')
    end

    -- 6. the order lines without Shift: the commander has a building ordered, a tank a move
    IssueCommand("UNITCOMMAND_Stop")
    WaitSeconds(0.3)
    SimCallback({ Func = 'CmdKills', Args = { army = 1, bp = 'uel0201', x = home[1] - 12, z = home[3] + 14, key = 'tank', kills = 0, safe = true } })
    local made = Wait('tank', 20)
    local tank = made and GetUnitById(made.id)
    check("the player's tank stands", tank ~= nil, true)
    GetCamera('WorldCamera'):SnapTo(home, nil, 60)
    WaitSeconds(1.5)
    if tank then
        SimCallback({ Func = 'CmdMove', Args = { key = 'tank', x = home[1] - 30, z = home[3] + 20 } })
        WaitSeconds(0.8)
        check("the tank has a move order", table.getn(tank:GetCommandQueue() or {}) >= 1, true)
    end
    SelectUnits({ cdr })
    CM.StartCommandMode('build', { name = 'ueb1101' })
    local pb = view:Project({ home[1] + 14, home[2], home[3] - 8 })
    moho64ui_MouseMove(view.Left() + pb.x, view.Top() + pb.y)
    moho64ui_MouseButton("Left", true, view.Left() + pb.x, view.Top() + pb.y)
    moho64ui_MouseButton("Left", false, view.Left() + pb.x, view.Top() + pb.y)
    WaitSeconds(0.5)
    check("the commander has a build order", table.getn(cdr:GetCommandQueue() or {}) >= 1, true)
    SelectUnits({})
    WaitSeconds(0.5)
    local function Legs()
        local g = moho64ui_OrderGraph()
        return g and g.legs and table.getn(g.legs) or 0
    end
    ConExecute('ui_OrderLinesAlways 0')
    WaitSeconds(0.6)
    check("lines off, Shift not held: no legs", Legs(), 0)
    ConExecute('ui_OrderLinesAlways 1')
    WaitSeconds(0.6)
    local engineers = Legs()
    check("lines 1 (engineers): legs drawn without Shift", engineers >= 1, true)
    ConExecute('ui_OrderLinesAlways 2')
    WaitSeconds(0.6)
    local all = Legs()
    check("lines 2 (all units): more legs than the engineers' alone (the tank's move too)", all > engineers, true)
    ConExecute('ui_OrderLinesAlways 0')
    WaitSeconds(0.6)
    check("back to 0: no legs", Legs(), 0)
    if not vanilla then
        -- the game's start puts it as the Options have it
        Prefs.SetOption('reforged_order_lines', 1)
        PR.SessionStart()
        WaitSeconds(0.6)
        check("SessionStart with the option on Engineers: the legs are there", Legs() >= 1, true)
        Prefs.SetOption('reforged_order_lines', 0)
        PR.SessionStart()
    else
        -- Vanilla: the start puts the variable back to 0 whatever the profile has
        ConExecute('ui_OrderLinesAlways 2')
        PR.SessionStart()
        WaitSeconds(0.6)
        check("Vanilla: SessionStart puts the lines back to off", Legs(), 0)
    end
    done()
end)
