-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-060) The reclaim labels finished (/moho64ui/reforged/reclaimlabels.lua, the
-- view's own labels in ui/maui/worldview.cpp, the Options' rows in our options.lua hook): the three rows and their
-- defaults; colour and size by value; the biggest drawn on top; every prop its own label closer in than the zoom
-- combining starts from, combined farther out, and never with combining off; at most 1,000 labels, the biggest.
-- Needs the live window (a hidden one) and the test callbacks: work/ui3/checks/run_test_ui3.ps1 -Window -Callbacks
-- -SimTest <project>\work\reclaim\test_callbacks.lua,reclaim_field_sim.lua (TestWreckField and
-- UI3WreckField), on an engine with the labels' own colour and size (this tree's: build_ui3.ps1).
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
local Prefs = import('/lua/user/prefs.lua')
local function setOption(key, value)
    local o = Prefs.GetFromCurrentProfile('options') or {}
    o[key] = value
    Prefs.SetToCurrentProfile('options', o)
end
local function rgb(color)
    return tonumber(string.sub(color, 3, 4), 16), tonumber(string.sub(color, 5, 6), 16), tonumber(string.sub(color, 7, 8), 16)
end

-- what the simulation tells of the fields it made (Sync.UI3Field: reclaim_field_sim.lua)
local fields = {}
local G = getfenv(0)
local OnSyncBeforeTest = G.OnSync
G.OnSync = function()
    OnSyncBeforeTest()
    if Sync.UI3Field then
        for id, f in Sync.UI3Field do fields[id] = f end
    end
end

ForkThread(function()
    WaitSeconds(5)
    local RL = import('/moho64ui/reforged/reclaimlabels.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    if not (cdr and view and rawget(RL, "ColorOf") and rawget(RL, "OptionsNow")) then
        check("a commander, a world view and the finished labels (RL.ColorOf)", false, true)
        return done()
    end
    local home = cdr:GetPosition()
    local camera = GetCamera('WorldCamera')
    local function look(x, z, pitch, zoom)
        camera:SnapTo({ x, home[2], z }, { 0, pitch, 0 }, zoom)
        WaitSeconds(0.7)
    end
    local function shownNear(x, z, r)
        local n, m = 0, 0
        for _, s in RL.Shown() do
            local dx, dz = s[2] - x, s[4] - z
            if dx * dx + dz * dz <= r * r then n, m = n + 1, m + s[1] end
        end
        return n, m
    end
    local function waitField(id)
        for i = 1, 50 do
            if fields[id] then return fields[id] end
            WaitSeconds(0.1)
        end
    end
    local function clearSpot(fromX, fromZ, r, notNear)
        for ring = 0, 12 do
            for k = 0, 11 do
                local a = k * math.pi / 6
                local x, z = fromX + math.cos(a) * ring * 10, fromZ + math.sin(a) * ring * 10
                local far = true
                for _, p in notNear or {} do
                    if (x - p[1]) * (x - p[1]) + (z - p[2]) * (z - p[2]) < 60 * 60 then far = false end
                end
                if far and not moho64ui_ReclaimableAt(x, z, r) then return x, z end
                if ring == 0 then break end
            end
        end
    end

    -- 1. the Options' rows, after Map Painting, and what the labels read of them
    local items = import('/lua/options/options.lua').options.ui.items
    local at, rows = {}, {}
    for i, item in items do
        if type(item.key) == 'string' then at[item.key], rows[item.key] = i, item end
    end
    local combine, zoomRow, sizeRow = rows.reforged_reclaim_combine, rows.reforged_reclaim_combine_zoom, rows.reforged_reclaim_size
    check("the Options: Combine Nearby Reclaim Labels, on at first", combine and combine.default, 1)
    check("the Options: the zoom combining starts from, 150 at first, 150 to 600", zoomRow and zoomRow.default == 150
        and zoomRow.custom.min == 150 and zoomRow.custom.max == 600, true)
    check("the Options: size by value, 10 at first, 0 to 100", sizeRow and sizeRow.default == 10
        and sizeRow.custom.min == 0 and sizeRow.custom.max == 100, true)
    check("the rows follow Map Painting", at.reforged_map_paint and at.reforged_reclaim_combine == at.reforged_map_paint + 1
        and at.reforged_reclaim_size == at.reforged_map_paint + 3, true)
    local o = RL.OptionsNow()
    check("the labels read the rows: combining on, from 150, size by value 10", o.combine == true and o.zoom == 150 and o.size == 10, true)

    -- 2. colour and size by value
    local masses = { 10, 50, 95, 300, 1000, 10000, 30000 }
    local greener, last = true, 99
    for _, m in masses do
        local r, g = rgb(RL.ColorOf(m, 1))
        local ratio = g / math.max(1, r)
        if ratio > last + 0.001 then greener = false end
        last = ratio
    end
    local r1, g1 = rgb(RL.ColorOf(10, 1))
    local r2, g2, b2 = rgb(RL.ColorOf(30000, 1))
    check("colour: a few mass green", g1 > r1, true)
    check("colour: 30,000 red-orange", r2 > 200 and r2 > g2 * 1.8 and b2 < r2, true)
    check("colour: from green towards red-orange as the mass grows", greener, true)
    local _, _, bWhole = rgb(RL.ColorOf(1000, 1))
    local _, _, bMany = rgb(RL.ColorOf(1000, 0.1))
    check("colour: one piece's label deeper than many small ones'", bWhole < bMany, true)
    LOG(string.format("TEST note: colours: 10 %s, 95 %s, 1000 %s (of many pieces %s), 10000 %s, 30000 %s", RL.ColorOf(10, 1),
        RL.ColorOf(95, 1), RL.ColorOf(1000, 1), RL.ColorOf(1000, 0.1), RL.ColorOf(10000, 1), RL.ColorOf(30000, 1)))
    check("size: 12 at 10 mass", RL.SizeOf(10, 10), 12)
    check("size: 15 at 1,000 (by value 10)", RL.SizeOf(1000, 10), 15)
    check("size: 22 at 10,000 (by value 10)", RL.SizeOf(10000, 10), 22)
    check("size: at most 30", RL.SizeOf(1000000, 100), 30)
    check("size: by value 0, every label 12", RL.SizeOf(30000, 0), 12)

    -- 3. a scene: a big wreck alone (a Seraphim T3 tank's) and a field of 20 T2 tanks' wrecks
    local ax, az = clearSpot(home[1] + 30, home[3] + 30, 16)
    local bx, bz = clearSpot(home[1] - 30, home[3] + 30, 20, ax and { { ax, az } })
    check("two clear stretches of ground near the commander", ax ~= nil and bx ~= nil, true)
    if not (ax and bx) then return done() end
    SimCallback({ Func = 'TestSpawn', Args = { army = 2, bp = 'xsl0303', x = ax, z = az, count = 1, kill = true } })
    SimCallback({ Func = 'TestWreckField', Args = { army = 2, bp = 'uel0202', x = bx - 6, z = bz - 4.5, rows = 4, cols = 5, step = 3 } })
    WaitSeconds(8)
    if import('/moho64ui/reforged/mode.lua').Vanilla() then
        -- (a Vanilla game: no reclaim labels, as the original; the rows stay in the Options, as Reforged's others do)
        LOG("TEST note: Vanilla")
        camera:SnapTo({ bx, home[2], bz }, { 0, 1.2, 0 }, 60)
        keys(true)
        WaitSeconds(1)
        check("Vanilla: Ctrl and Shift held, no labels", RL.Showing() == false and RL.LabelCount() == 0, true)
        local ok, drawn = pcall(function() return view:WorldLabelsDrawn() end)
        check("Vanilla: none drawn by the view", (ok and drawn) and table.getn(drawn) or 0, 0)
        keys(false)
        return done()
    end
    local big = moho64ui_ReclaimableAt(ax, az, 3)
    local bigTold = big and RL.Told(big.idText)
    check("the big wreck told of", bigTold ~= nil, true)
    if not bigTold then return done() end
    local bigMass, bigX, bigZ = bigTold[1], bigTold[2], bigTold[4]
    local fieldN, fieldMass = RL.MassNear(bx, bz, 10)
    check("the field's 20 wrecks told of", fieldN, 20)
    keys(true)
    WaitSeconds(0.4)
    check("Ctrl and Shift held: the labels show", RL.Showing(), true)

    -- close in (zoom 60): every wreck its own label, in its colour; the biggest drawn last (on top)
    look(bx, bz, 1.0, 60)
    local s = RL.Stats()
    LOG(string.format("TEST note: zoom asked 60, the camera's %.1f; combining %s, level %s, cap %d", s.zoom or -1, tostring(s.merging), tostring(s.level), s.cap or -1))
    check("zoom 60: not combined (closer in than 150)", s.merging, false)
    check("with the view's own labels: at most 1,000 (the camera standing still)", s.cap, 1000)
    local works = s.works
    WaitSeconds(1)
    check("zoom 60, standing still: nothing worked out again", RL.Stats().works, works)
    local n, m = shownNear(bx, bz, 11)
    check("zoom 60: each of the field's 20 wrecks its own label", n, 20)
    check("with the field's mass", math.abs(m - fieldMass) < 0.5, true)
    local laid = RL.Laid()
    local colours, lastBiggest = true, true
    local most = 0
    for _, l in laid do
        if l.color ~= RL.ColorOf(l.mass, 1) then colours = false end
        most = math.max(most, l.mass)
    end
    check("each label drawn in its mass's colour", table.getn(laid) > 0 and colours, true)
    check("the biggest drawn last (on top)", table.getn(laid) > 0 and laid[table.getn(laid)].mass == most, true)

    -- size by value: at 100 the big wreck's label taller than a T2 wreck's; at 0 all one height
    look((ax + bx) / 2, (az + bz) / 2, 1.0, 110)
    setOption('reforged_reclaim_size', 100)
    RL.OptionsNow()
    WaitSeconds(0.5)
    local bigH, smallH, sizes = 0, 99, {}
    for _, l in RL.Laid() do
        if math.abs(l.at[1] - bigX) < 1 and math.abs(l.at[3] - bigZ) < 1 then bigH = l.h end
        local dx, dz = l.at[1] - bx, l.at[3] - bz
        if dx * dx + dz * dz < 121 then smallH = math.min(smallH, l.h) end
        sizes[l.size] = true
    end
    LOG(string.format("TEST note: by value 100: the big wreck's (%.0f mass) label %.0f high, the T2 wrecks' %.0f", bigMass, bigH, smallH))
    check("by value 100: the big wreck's label taller", bigH > smallH and smallH < 99, true)
    setOption('reforged_reclaim_size', 0)
    RL.OptionsNow()
    WaitSeconds(0.5)
    local heights = {}
    local hn = 0
    for _, l in RL.Laid() do
        if not heights[l.h] then hn = hn + 1 end
        heights[l.h] = true
    end
    check("by value 0: every label the same height", hn, 1)
    setOption('reforged_reclaim_size', 10)
    RL.OptionsNow()

    -- farther out than the zoom combining starts from (260): the field shares labels; from 300 it would not; off, never
    look((ax + bx) / 2, (az + bz) / 2, 1.1, 260)
    s = RL.Stats()
    n, m = shownNear(bx, bz, 46)
    LOG(string.format("TEST note: zoom 260: combining %s, level %s, %d labels over the field with %.1f mass", tostring(s.merging), tostring(s.level), n, m))
    check("zoom 260: combined", s.merging, true)
    check("zoom 260: the field in fewer labels, all its mass", n < 20 and m >= fieldMass - 0.5, true)
    setOption('reforged_reclaim_combine_zoom', 300)
    RL.OptionsNow()
    WaitSeconds(0.5)
    n = shownNear(bx, bz, 11)
    check("combining from 300: zoom 260 not combined, the field's 20 labels", RL.Stats().merging == false and n == 20, true)
    setOption('reforged_reclaim_combine_zoom', 150)
    setOption('reforged_reclaim_combine', 0)
    RL.OptionsNow()
    look((ax + bx) / 2, (az + bz) / 2, 1.2, 500)
    n = shownNear(bx, bz, 11)
    check("combining off: zoom 500 not combined, the field's 20 labels", RL.Stats().merging == false and n == 20, true)
    setOption('reforged_reclaim_combine', 1)
    RL.OptionsNow()

    -- 4. the cap: 1,200 more wrecks, all in view, every one its own label: 1,000 shown, the biggest
    -- (on dry ground clear of props, found by the simulation: reclaim_field_sim.lua)
    SimCallback({ Func = 'UI3WreckField', Args = { id = 'cap', army = 2, bp = 'uel0201', x = home[1], z = home[3] - 90,
        rows = 30, cols = 40, step = 1.5, away = { { ax, az }, { bx, bz } } } })
    local field = waitField('cap')
    check("a clear stretch of dry ground for 1,200 wrecks", field ~= nil and not field.none, true)
    if not (field and field.x) then keys(false) return done() end
    local cx, cz = field.x, field.z
    WaitSeconds(12)
    local cn = RL.MassNear(cx, cz, 45)
    LOG(string.format("TEST note: %d units made at %.0f, %.0f (%d rings out); %d props told within 45 of the field",
        field.made, cx, cz, field.rings, cn))
    look(cx, cz, 1.0, 140)
    s = RL.Stats()
    local list = RL.Shown()
    local sorted = true
    for i = 2, table.getn(list) do
        if list[i][1] > list[i - 1][1] + 0.01 then sorted = false end
    end
    LOG(string.format("TEST note: zoom 140 over the 1,200: combining %s, %d labels, %d drawn on the screen, the working-out %.1f ms",
        tostring(s.merging), RL.LabelCount(), table.getn(RL.Laid()), (s.lastWork or 0) * 1000))
    check("1,200 wrecks in view, not combined: 1,000 labels", RL.LabelCount(), 1000)
    check("the biggest first", sorted, true)
    keys(false)
    WaitSeconds(0.4)
    check("let go: the labels go", RL.Showing(), false)
    done()
end)
