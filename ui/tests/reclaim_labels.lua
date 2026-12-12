-- The reclaim labels show the right amounts after their mend (game fix 42, ui/data/reforged/reclaimlabels.lua: sums
-- kept in a grid, worked out only when the camera or the props change, the labels drawn by the world view itself where
-- their props are, view:SetWorldLabels). Close up a wreck alone gets its own label with its mass, drawn where the wreck
-- is; a field of wrecks close up is labelled with all its mass and no more; from higher up the field's mass is in the
-- labels over it and the big wreck is always in one; the labels follow the camera; standing still nothing is worked out
-- again; a wreck that appears in view while the labels show gets its label; with every tree group of the map broken (a
-- hundred thousand props) the far view still shows the big wreck's and the field's mass and at most 150 labels
-- ([ui3] 2026-12-11: 1,000 with the view's own labels).
-- Needs the live window (a hidden one: work/reclaim/run_test.ps1 -Window -Callbacks) and the test callbacks (TestSpawn,
-- and work/reclaim/test_callbacks.lua's TestWreckField and TestBreakTrees).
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
local function keys(down)
    if down then
        moho64ui_Key(306, "Shift", "down")
        moho64ui_Key(308, "Shift Ctrl", "down")
    else
        moho64ui_Key(308, "Shift", "up")
        moho64ui_Key(306, "", "up")
    end
end
-- the module's own way of writing an amount
local function massText(m)
    if m >= 10000 then return string.format("%dk", math.floor(m / 1000 + 0.5)) end
    if m >= 1000 then return string.format("%.1fk", m / 1000) end
    return string.format("%d", math.floor(m + 0.5))
end

ForkThread(function()
    WaitSeconds(5)
    local RL = import('/moho64ui/reforged/reclaimlabels.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    if not (cdr and view and rawget(RL, "Laid")) then
        check("a commander, a world view and the mended labels (RL.Laid)", false, true)
        return done()
    end
    local home = cdr:GetPosition()
    local camera = GetCamera('WorldCamera')
    -- a place on the map with no tree, rock or wreck within `r`
    local function clearSpot(fromX, fromZ, r, notNear)
        for ring = 0, 10 do
            for k = 0, 11 do
                local a = k * math.pi / 6
                local x, z = fromX + math.cos(a) * ring * 10, fromZ + math.sin(a) * ring * 10
                local far = not notNear or (x - notNear[1]) * (x - notNear[1]) + (z - notNear[2]) * (z - notNear[2]) > 60 * 60
                if far and not moho64ui_ReclaimableAt(x, z, r) then return x, z end
                if ring == 0 then break end
            end
        end
    end
    local function look(x, z, pitch, zoom)
        camera:SnapTo({ x, home[2], z }, { 0, pitch, 0 }, zoom)
        WaitSeconds(0.6)
    end
    -- the labels' sums within `r` of (x, z): how many, their mass
    local function shownNear(x, z, r)
        local n, m = 0, 0
        for _, s in RL.Shown() do
            local dx, dz = s[2] - x, s[4] - z
            if dx * dx + dz * dz <= r * r then n, m = n + 1, m + s[1] end
        end
        return n, m
    end
    -- every label on the screen where its sum is (to a pixel), and written as its mass
    local function laidRight()
        local bad, n = 0, 0
        for _, l in RL.Laid() do
            n = n + 1
            local p = view:Project(l.at)
            local x, y = view.Left() + p.x, view.Top() + p.y
            if math.abs(l.x - x) > 1 or math.abs(l.y - y) > 1 or l.text ~= massText(l.mass) then bad = bad + 1 end
        end
        return n, bad
    end

    -- the scene: a big wreck alone (a Seraphim T3 tank's) and a field of 20 T2 tanks' wrecks, on clear ground
    local ax, az = clearSpot(home[1] + 30, home[3] + 30, 16)
    local bx, bz = clearSpot(home[1] - 30, home[3] + 30, 20, ax and { ax, az })
    check("two clear stretches of ground near the commander", ax ~= nil and bx ~= nil, true)
    if not (ax and bx) then return done() end
    SimCallback({ Func = 'TestSpawn', Args = { army = 2, bp = 'xsl0303', x = ax, z = az, count = 1, kill = true } })
    SimCallback({ Func = 'TestWreckField', Args = { army = 2, bp = 'uel0202', x = bx - 6, z = bz - 4.5, rows = 4, cols = 5, step = 3 } })
    WaitSeconds(8)
    local big = moho64ui_ReclaimableAt(ax, az, 3)
    local bigTold = big and RL.Told(big.idText)
    check("the big wreck lies there, told of", bigTold ~= nil, true)
    if not bigTold then return done() end
    local bigMass, bigX, bigZ = bigTold[1], bigTold[2], bigTold[4]
    local fieldN, fieldMass = RL.MassNear(bx, bz, 10)
    LOG(string.format("TEST note: the big wreck at %.1f %.1f, %.1f mass; the field: %d props told within 10 of %.1f %.1f, %.1f mass",
        bigX, bigZ, bigMass, fieldN, bx, bz, fieldMass))
    check("the field's 20 wrecks are told of", fieldN, 20)

    keys(true)
    WaitSeconds(0.4)
    check("Ctrl and Shift held: the labels show", RL.Showing(), true)
    local okE, setter = pcall(function() return view.SetWorldLabels end)
    check("the world view draws the labels itself (view:SetWorldLabels)", okE and (type(setter) == 'cfunction' or type(setter) == 'function'), true)

    -- 1. close up: the big wreck's own label, its mass, where it is
    look(bigX, bigZ, 1.0, 30)
    local n, m = shownNear(bigX, bigZ, 1.0)
    LOG(string.format("TEST note: close up over the big wreck: %d labels within 1 of it, %.1f mass; level %s", n, m, RL.Stats().level))
    check("close up: one label on the big wreck", n, 1)
    check("with its mass", math.abs(m - bigMass) < 0.05, true)
    local laid, bad = laidRight()
    check("close up: every label on the screen where its props are and written as their mass", laid > 0 and bad == 0, true)
    local found
    for _, l in RL.Laid() do
        if math.abs(l.at[1] - bigX) < 1 and math.abs(l.at[3] - bigZ) < 1 then found = l end
    end
    check("the big wreck's label reads " .. massText(bigMass), found and found.text, massText(bigMass))

    -- 2. the field close up: all its mass in the labels over it, and no more
    look(bx, bz, 1.0, 30)
    n, m = shownNear(bx, bz, 11)
    LOG(string.format("TEST note: close up over the field: %d labels within 11, %.1f mass (told %.1f); level %s", n, m, fieldMass, RL.Stats().level))
    check("the field close up: its labels hold its mass, no more, no less", math.abs(m - fieldMass) < 0.5, true)
    check("the field close up: several labels", n > 1, true)

    -- 3. higher up: the field's mass in fewer labels over it; the big wreck's in one
    for _, z in { 90, 260, 600 } do
        look((ax + bx) / 2, (az + bz) / 2, 1.1, z)
        local fn, fm = shownNear(bx, bz, z / 8 + 12)
        local bn, bm = shownNear(bigX, bigZ, z / 8 + 4)
        LOG(string.format("TEST note: zoom %d: %d labels over the field with %.1f mass, %d over the big wreck with %.1f; %d shown; level %s",
            z, fn, fm, bn, bm, RL.LabelCount(), RL.Stats().level))
        check("zoom " .. z .. ": the field's mass in the labels over it", fm >= fieldMass - 0.5, true)
        check("zoom " .. z .. ": the big wreck's mass in a label", bm >= bigMass - 0.05, true)
        laid, bad = laidRight()
        check("zoom " .. z .. ": the labels where their props are, written as their mass", laid > 0 and bad == 0, true)
    end

    -- 4. the camera moved: the labels follow it; standing still, nothing worked out again and nothing moved
    look(bigX + 10, bigZ, 1.0, 60)
    camera:SnapTo({ bigX - 5, home[2], bigZ + 3 }, { 0.4, 1.0, 0 }, 60)
    WaitSeconds(0.1)
    laid, bad = laidRight()
    check("the camera moved: the labels moved with it", laid > 0 and bad == 0, true)
    check("and none moved by the script (the view draws them where they are)", RL.Stats().moves, 0)
    WaitSeconds(0.5)
    local s = RL.Stats()
    local works, lays = s.works, s.lays
    WaitSeconds(2)
    s = RL.Stats()
    LOG(string.format("TEST note: 2 s standing still: %d workings-out, %d layings", s.works - works, s.lays - lays))
    check("standing still for 2 s: not worked out again (a prop changing in view aside)", s.works - works <= 1, true)
    check("and the labels not laid again but for that", s.lays - lays <= s.works - works, true)

    -- 5. a wreck appearing in view while the labels show: it gets its label (within a second of being told of)
    local cx, cz = bigX + 8, bigZ - 6
    SimCallback({ Func = 'TestSpawn', Args = { army = 2, bp = 'uel0201', x = cx, z = cz, count = 1, kill = true } })
    local w
    for i = 1, 40 do
        WaitSeconds(0.25)
        w = moho64ui_ReclaimableAt(cx, cz, 3)
        if w and string.find(string.lower(w.blueprint), 'wreck', 1, true) and RL.Told(w.idText) then break end
        w = nil
    end
    check("a tank killed in view: its wreck told of", w ~= nil, true)
    if w then
        WaitSeconds(1)
        local t = RL.Told(w.idText)
        local wn, wm = shownNear(t[2], t[4], 1.0)
        LOG(string.format("TEST note: the new wreck %.1f mass: %d labels on it with %.1f", t[1], wn, wm))
        check("the new wreck gets its label with its mass", wn == 1 and math.abs(wm - t[1]) < 0.05, true)
    end

    -- 6. a hundred thousand props: every tree group of the map broken; from far off the big wreck and the field still
    -- in the labels, the biggest first, no more than 150
    keys(false)
    WaitSeconds(0.4)
    local size = SessionGetScenarioInfo().size or { 1024, 1024 }
    SimCallback({ Func = 'TestBreakTrees', Args = { x0 = 0, z0 = 0, x1 = size[1], z1 = size[2] } })
    WaitSeconds(15)
    LOG("TEST note: " .. RL.Count() .. " props told after the tree groups broke")
    keys(true)
    for _, z in { 180, 600 } do
        look((ax + bx) / 2, (az + bz) / 2, 1.2, z)
        local fn, fm = shownNear(bx, bz, z / 8 + 12)
        local bn, bm = shownNear(bigX, bigZ, z / 8 + 4)
        local list = RL.Shown()
        local sorted = true
        for i = 2, table.getn(list) do
            if list[i][1] > list[i - 1][1] + 0.01 then sorted = false end
        end
        LOG(string.format("TEST note: broken trees, zoom %d: %d shown (level %s, %d sums), the field's %.1f in %d, the big wreck's %.1f in %d",
            z, RL.LabelCount(), RL.Stats().level, RL.Stats().sums, fm, fn, bm, bn))
        -- ([ui3] 2026-12-11: at most 1,000 with the view's own labels, 150 with MAUI ones: the module's Stats().cap)
        check("broken trees, zoom " .. z .. ": no more than the labels' cap", RL.LabelCount() <= (RL.Stats().cap or 150), true)
        check("broken trees, zoom " .. z .. ": the biggest sums first", sorted, true)
        check("broken trees, zoom " .. z .. ": the field's mass in the labels over it", fm >= fieldMass - 0.5, true)
        check("broken trees, zoom " .. z .. ": the big wreck's mass in a label", bm >= bigMass - 0.05, true)
        laid, bad = laidRight()
        check("broken trees, zoom " .. z .. ": the labels where their props are, written as their mass", laid > 0 and bad == 0, true)
    end
    keys(false)
    WaitSeconds(0.4)
    check("let go: the labels go", RL.Showing(), false)
    local okD, drawn = pcall(function() return view:WorldLabelsDrawn() end)
    check("and the view draws none", okD and table.getn(drawn), 0)
    done()
end)
