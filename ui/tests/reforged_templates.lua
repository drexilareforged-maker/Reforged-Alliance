-- Reforged's context templates (task AQ item 4, F-ui-004, 2026-12-11): the key's action and description (no key in any
-- preset yet), tech 2 engineers over a mass deposit (the three extractor templates in order, round again, the
-- template's pieces where they belong, a left click that orders them all and ends build mode), a tech 1 engineer there
-- (no fabricators: two), the player's own extractor under the mouse ("another" first, then the ring round it, kept on
-- it as the mouse moves over it, a click that orders the storages exactly round it), a radar in build mode (the radar
-- in the middle of its power), open ground (the defences), nothing selected, and in a Vanilla game nothing at all.
-- Run as tools/reforged_tests.ps1's game (three armies, cheats on, TestSpawn), once as it is and once with
-- ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function ours(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end
local function idSet(list)
    local s = {}
    for _, u in list do s[u:GetEntityId()] = true end
    return s
end
local function ofKind(bp)
    local found = {}
    for _, u in ours('ALLUNITS') do
        if u:GetBlueprint().BlueprintId == bp then table.insert(found, u) end
    end
    return found
end

ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local T = import('/moho64ui/reforged/contexttemplates.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local home = cdr:GetPosition()
    local function spawn(bp, n, x, z, step)
        local before = idSet(ours('ALLUNITS'))
        SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = x, z = z, count = n, dx = step or 3 } })
        WaitSeconds(1.5)
        local out = {}
        for _, u in ofKind(bp) do
            if not before[u:GetEntityId()] then table.insert(out, u) end
        end
        return out
    end
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local cam = GetCamera("WorldCamera")
    local function hoverAt(x, z)
        cam:SnapTo({ x, home[2], z }, nil, 60)
        WaitSeconds(0.5)
        local s = view:Project({ x, home[2], z })
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.3)
        return s
    end
    local function leftClick(s)
        moho64ui_MouseButton("Left", true, s.x, s.y, "")
        moho64ui_MouseButton("Left", false, s.x, s.y, "")
        WaitSeconds(1)
    end
    local function mode()
        local m = CM.GetCommandMode()
        return tostring(m[1]) .. " " .. tostring((m[2] and m[2].name) or nil)
    end
    -- the active template's buildings as "id dx,dz" from (cx, cz), where the engine puts them at the mouse now
    local function placed(cx, cz)
        local t = GetActiveBuildTemplate() or {}
        local m = GetMouseWorldPos()
        local bx, bz = math.floor(m[1]) + 0.5, math.floor(m[3]) + 0.5
        local out = {}
        for i = 3, table.getn(t) do
            local b = t[i]
            table.insert(out, string.format("%s %g,%g", b[1], bx + b[3] - cx, bz + b[4] - cz))
        end
        table.sort(out)
        return table.concat(out, " ")
    end
    -- what the pieces should be: "id dx,dz" for each of (id, {offsets}) round (cx, cz), snapped as the sim snaps
    local function expect(cx, cz, groups)
        local out = {}
        for _, g in groups do
            for _, o in g[2] do
                local x, z = T.SnapFor(g[1], cx + o[1], cz + o[2])
                table.insert(out, string.format("%s %g,%g", g[1], x - cx, z - cz))
            end
        end
        table.sort(out)
        return table.concat(out, " ")
    end
    -- the build orders of a unit as "id dx,dz" from (cx, cz)
    local function builds(u, cx, cz)
        local out = {}
        for _, c in u:GetCommandQueue() or {} do
            if c.type == 'BuildMobile' and c.position then
                table.insert(out, string.format("%g,%g", c.position[1] - cx, c.position[3] - cz))
            end
        end
        table.sort(out)
        return table.concat(out, " ")
    end
    local function offsets(groups, cx, cz)
        local out = {}
        for _, g in groups do
            for _, o in g[2] do
                local x, z = T.SnapFor(g[1], cx + o[1], cz + o[2])
                table.insert(out, string.format("%g,%g", x - cx, z - cz))
            end
        end
        table.sort(out)
        return table.concat(out, " ")
    end
    local Sides2 = { { -2, 0 }, { 2, 0 }, { 0, -2 }, { 0, 2 } }

    -- the key's action and description; no key in any preset (the hotkey presets give it one)
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
    local descriptions = import('/lua/keymap/keydescriptions.lua').keyDescriptions
    check("the templates key's action is listed", actions['reforged_cycle_templates'] ~= nil, true)
    check("with a description", descriptions['reforged_cycle_templates'] ~= nil, true)

    -- the builders, and the two nearest mass deposits
    local t2 = spawn('uel0208', 2, home[1] + 10, home[3] + 10)
    local t1 = spawn('uel0105', 1, home[1] + 16, home[3] + 10)
    local deposits = GetDepositsAroundPoint(home[1], home[3], 120, 1) or {}
    table.sort(deposits, function(a, b) return a.Dist < b.Dist end)
    check("two mass deposits near", deposits[2] ~= nil, true)
    if not deposits[2] or not t2[2] or not t1[1] then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local d1, d2 = deposits[1], deposits[2]
    local c1x, c1z = (d1.X1 + d1.X2) * 0.5, (d1.Z1 + d1.Z2) * 0.5
    local c2x, c2z = (d2.X1 + d2.X2) * 0.5, (d2.Z1 + d2.Z2) * 0.5
    LOG(string.format("TEST note: deposits at %g,%g and %g,%g", c1x, c1z, c2x, c2z))

    if vanilla then
        SelectUnits(t2)
        WaitSeconds(0.3)
        hoverAt(c1x, c1z)
        T.Cycle()
        WaitSeconds(0.3)
        check("Vanilla: nothing offered", T.Last, false)
        check("Vanilla: no build mode", mode(), "false nil")
        SelectUnits(nil)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local bound = nil
    for _, preset in { 'alt', 'single', 'hotbuild' } do
        for k, v in HK.DefaultOrders(preset) or {} do
            if v == 'reforged_cycle_templates' then bound = preset .. " " .. k end
        end
    end
    check("the templates key is in no preset yet", bound, nil)

    -- 1. a tech 1 engineer over a mass deposit: no fabricators, a tech 1 extractor
    SelectUnits(t1)
    WaitSeconds(0.3)
    local s = hoverAt(c1x, c1z)
    T.Cycle()
    WaitSeconds(0.2)
    check("tech 1 engineer, deposit: two templates", T.Last, "(1/2) Extractor")
    check("a tech 1 extractor", mode(), "build ueb1103")
    T.Cycle()
    WaitSeconds(0.2)
    check("then the storages", T.Last, "(2/2) Extractor and storages")
    CM.EndCommandMode(true)
    WaitSeconds(0.2)
    check("ended (Escape): the list gone", T.State(), nil)

    -- 2. tech 2 engineers over a mass deposit: the three extractor templates, in order, round again
    SelectUnits(t2)
    WaitSeconds(0.3)
    s = hoverAt(c1x, c1z)
    T.Cycle()
    WaitSeconds(0.2)
    check("deposit, 1st press", T.Last, "(1/3) Extractor")
    check("the best extractor tech 2 engineers can build, in build mode", mode(), "build ueb1202")
    T.Cycle()
    WaitSeconds(0.2)
    check("deposit, 2nd press", T.Last, "(2/3) Extractor and storages")
    check("its pieces on the deposit", placed(c1x, c1z), expect(c1x, c1z, { { 'ueb1202', { { 0, 0 } } }, { 'ueb1106', Sides2 } }))
    T.Cycle()
    WaitSeconds(0.2)
    check("deposit, 3rd press", T.Last, "(3/3) Extractor, storages and fabricators")
    check("its pieces", placed(c1x, c1z), expect(c1x, c1z, { { 'ueb1202', { { 0, 0 } } }, { 'ueb1106', Sides2 },
        { 'ueb1104', { { -2, -2 }, { 2, -2 }, { -2, 2 }, { 2, 2 }, { -4, 0 }, { 4, 0 }, { 0, -4 }, { 0, 4 } } } }))
    T.Cycle()
    WaitSeconds(0.2)
    check("deposit, 4th press: round again", T.Last, "(1/3) Extractor")
    T.Cycle()
    WaitSeconds(0.2)
    -- a left click places the extractor and storages; build mode ends (no Shift)
    leftClick(s)
    check("placed: build mode over", mode(), "false nil")
    check("placed: the list gone", T.State(), nil)
    LOG("TEST note: the engineer's orders: " .. builds(t2[1], c1x, c1z))
    check("placed: the extractor and four storages ordered where they belong", builds(t2[1], c1x, c1z),
        offsets({ { 'ueb1202', { { 0, 0 } } }, { 'ueb1106', Sides2 } }, c1x, c1z))
    IssueUnitCommand(t2, "UNITCOMMAND_Stop")
    WaitSeconds(0.5)

    -- 3. the player's own extractor under the mouse: another first, then the ring round it, kept on it
    local mex = spawn('ueb1202', 1, c2x, c2z)
    check("a tech 2 extractor on the second deposit", mex[1] ~= nil, true)
    if mex[1] then
        local p = mex[1]:GetPosition()
        SelectUnits(t2)
        WaitSeconds(0.3)
        s = hoverAt(p[1] + 0.4, p[3] + 0.4)
        T.Cycle()
        WaitSeconds(0.2)
        check("extractor under the mouse, 1st press: another of it", string.sub(tostring(T.Last), 1, 13), "(1/3) Another")
        check("in build mode for one", mode(), "build ueb1202")
        T.Cycle()
        WaitSeconds(0.2)
        check("2nd press: the storages", T.Last, "(2/3) Storages")
        check("the storages round it", placed(p[1], p[3]), expect(p[1], p[3], { { 'ueb1106', Sides2 } }))
        s = hoverAt(p[1] - 0.4, p[3] - 0.4)
        WaitSeconds(0.3)
        check("the mouse in another cell of it: the storages still round it", placed(p[1], p[3]), expect(p[1], p[3], { { 'ueb1106', Sides2 } }))
        T.Cycle()
        WaitSeconds(0.2)
        check("3rd press: storages and fabricators", T.Last, "(3/3) Storages and fabricators")
        T.Cycle()
        T.Cycle()
        WaitSeconds(0.2)
        check("round to the storages again", T.Last, "(2/3) Storages")
        leftClick(s)
        LOG("TEST note: the engineer's orders: " .. builds(t2[1], p[1], p[3]))
        check("placed: four storages exactly round it", builds(t2[1], p[1], p[3]), offsets({ { 'ueb1106', Sides2 } }, p[1], p[3]))
        IssueUnitCommand(t2, "UNITCOMMAND_Stop")
        WaitSeconds(0.5)
    end

    -- 4. a radar in build mode: the radar in the middle of four power generators
    SelectUnits(t2)
    WaitSeconds(0.3)
    local gx, gz = home[1] - 24, home[3] + 24
    hoverAt(gx, gz)
    CM.StartCommandMode('build', { name = 'ueb3201' })
    WaitSeconds(0.2)
    T.Cycle()
    WaitSeconds(0.2)
    check("a radar in build mode: its power", T.Last, "(1/1) Power generators")
    local st = T.State()
    check("the radar in the middle and four generators", st and table.getn(st.pieces), 5)
    check("the template's first building is the radar", mode(), "build ueb3201")
    CM.EndCommandMode(true)
    WaitSeconds(0.2)

    -- 5. open ground (no deposit near): the defences
    local near = GetDepositsAroundPoint(gx, gz, 6, 0) or {}
    if near[1] then LOG("TEST note: a deposit near the open-ground spot") end
    T.Cycle()
    WaitSeconds(0.2)
    check("open ground, 1st press", T.Last, "(1/3) Point defense")
    st = T.State()
    check("a point defense in a ring of walls", st and table.getn(st.pieces), 9)
    T.Cycle()
    WaitSeconds(0.2)
    check("open ground, 2nd press", T.Last, "(2/3) Torpedo defense")
    T.Cycle()
    WaitSeconds(0.2)
    check("open ground, 3rd press", T.Last, "(3/3) Anti-air defense")
    check("a single anti-air turret: build mode for it", mode(), "build ueb2104")
    CM.EndCommandMode(true)
    WaitSeconds(0.2)

    -- 6. nothing selected
    SelectUnits(nil)
    WaitSeconds(0.3)
    T.Cycle()
    WaitSeconds(0.2)
    check("nothing selected", T.Last, "No templates available")
    check("no build mode", mode(), "false nil")

    LOG("TEST done: " .. failed .. " failed")
end)
