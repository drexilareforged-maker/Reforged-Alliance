-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-060) What the reclaim labels cost the frame with 500 and with 1,000 wrecks on
-- the screen, each wreck its own label (closer in than the zoom combining starts from), in the colour and size of its
-- mass: the frames of the live window (a hidden one) with the labels off and on, held by the keys as a player holds
-- them, the camera standing still (every wreck its own label) and then moving along the map as a player scrolls (the
-- biggest 150 while it moves). After ui/tests/reclaim_overlay_perf.lua (game fix 42's measurement): off and on in turns,
-- five rounds (the PC is shared); the frame times are the PC's clock between frames (moho64ui_WallSeconds). Logs
-- "TEST perf ..." lines.
-- work/ui3/checks/run_test_ui3.ps1 -Window -SimTest reclaim_field_sim.lua (UI3WreckField), on an engine with the labels'
-- own colour and size (this tree's: build_ui3.ps1).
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

local Group = import('/lua/maui/group.lua').Group
local stamps, recording = {}, false
local pan = nil  -- { at, pitch, zoom, t0 }: the camera moved along the map every frame while set
local function startTicker()
    local ticker = Group(GetFrame(0))
    ticker.Left:Set(0) ticker.Top:Set(0) ticker.Width:Set(1) ticker.Height:Set(1)
    ticker:DisableHitTest()
    ticker.OnFrame = function(self, delta)
        if recording then table.insert(stamps, moho64ui_WallSeconds()) end
        if pan then
            local t = moho64ui_WallSeconds() - pan[4]
            local d = math.mod(t * 20, 40)  -- (20 a second, there and back over 20: the field stays on the screen)
            if d > 20 then d = 40 - d end
            GetCamera('WorldCamera'):SnapTo({ pan[1][1] - 10 + d, pan[1][2], pan[1][3] }, { 0, pan[2], 0 }, pan[3])
        end
    end
    ticker:SetNeedsFrameUpdate(true)
end
local function measure(seconds)
    stamps = {}
    recording = true
    local t0 = moho64ui_WallSeconds()
    while moho64ui_WallSeconds() - t0 < seconds do WaitSeconds(0.05) end
    recording = false
    local d = {}
    for i = 2, table.getn(stamps) do table.insert(d, (stamps[i] - stamps[i - 1]) * 1000) end
    table.sort(d)
    local n = table.getn(d)
    if n == 0 then return { n = 0, mean = 0, p95 = 0, max = 0, fps = 0 } end
    local sum = 0
    for _, v in d do sum = sum + v end
    return { n = n, mean = sum / n, p95 = d[math.max(1, math.floor(n * 0.95))], max = d[n],
             fps = n / math.max(0.001, stamps[n + 1] - stamps[1]) }
end
local function median(t)
    table.sort(t)
    local n = table.getn(t)
    if n == 0 then return 0 end
    if math.mod(n, 2) == 1 then return t[(n + 1) / 2] end
    return (t[n / 2] + t[n / 2 + 1]) / 2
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
    if not (cdr and view and rawget(RL, "ColorOf")) then
        check("a commander, a world view and the finished labels", false, true)
        return done()
    end
    startTicker()
    local home = cdr:GetPosition()
    local camera = GetCamera('WorldCamera')
    moho64ui_MouseMove(view.Left() + view.Width() / 2, view.Top() + view.Height() / 2)
    local Rounds = 5
    local function rounds(name, what, want, wanted)
        local ratios, offMs, onMs, offP95, onP95, labels, drawn = {}, {}, {}, {}, {}, 0, 0
        for r = 1, Rounds do
            local off = measure(1.5)
            keys(true)
            WaitSeconds(0.5)
            local on = measure(1.5)
            if r == 1 then check(name .. ", " .. what .. ": the labels show", RL.Showing(), true) end
            labels = RL.LabelCount()
            drawn = table.getn(RL.Laid())
            keys(false)
            WaitSeconds(0.3)
            table.insert(ratios, (on.fps or 0) / math.max(0.001, off.fps or 1))
            table.insert(offMs, off.mean)
            table.insert(onMs, on.mean)
            table.insert(offP95, off.p95)
            table.insert(onP95, on.p95)
        end
        local s = RL.Stats()
        LOG(string.format("TEST perf %s %s: on/off frame rate %.3f (median of %d rounds), frame %.2f -> %.2f ms (medians of the means), p95 %.2f -> %.2f ms; %d labels (cap %s), %d drawn on the screen; a working-out %.2f ms (the last), %s",
            name, what, median(ratios), Rounds, median(offMs), median(onMs), median(offP95), median(onP95), labels,
            tostring(s.cap), drawn, (s.lastWork or 0) * 1000, tostring(s.level)))
        check(name .. ", " .. what .. ": " .. wanted, drawn >= want, true)
    end
    local spots = { { home[1] + 60, home[3] - 80 }, { home[1] - 120, home[3] + 120 } }
    local away = {}
    for i, sc in { { n = 500, rows = 20, cols = 25, step = 2.4 }, { n = 1000, rows = 25, cols = 40, step = 1.6 } } do
        local step = sc.step
        -- (on dry ground clear of props, found by the simulation: reclaim_field_sim.lua)
        SimCallback({ Func = 'UI3WreckField', Args = { id = sc.n, army = 2, bp = 'uel0201', x = spots[i][1], z = spots[i][2],
            rows = sc.rows, cols = sc.cols, step = step, away = away } })
        local field
        for k = 1, 50 do
            field = fields[sc.n]
            if field then break end
            WaitSeconds(0.1)
        end
        check(sc.n .. " wrecks: a clear stretch of dry ground", field ~= nil and field.x ~= nil, true)
        if not (field and field.x) then return done() end
        local x, z = field.x, field.z
        table.insert(away, { x, z })
        WaitSeconds(10)
        local told = RL.MassNear(x, z, math.max(sc.rows, sc.cols) * step)
        LOG(string.format("TEST note: %d wrecks asked for, %d units made at %.0f, %.0f, %d props told about the field", sc.n,
            field.made, x, z, told))
        -- the closest zoom (below 150: not combined) at which the whole field is drawn
        keys(true)
        local zoom
        for _, zt in { 80, 95, 110, 125, 140, 149 } do
            camera:SnapTo({ x, home[2], z }, { 0, 1.2, 0 }, zt)
            WaitSeconds(0.8)
            local drawn = table.getn(RL.Laid())
            LOG(string.format("TEST note: zoom %d: %d labels, %d drawn", zt, RL.LabelCount(), drawn))
            if drawn >= sc.n then zoom = zt break end
        end
        keys(false)
        check(sc.n .. " wrecks: a zoom below 150 shows them all", zoom ~= nil, true)
        zoom = zoom or 149
        WaitSeconds(1)
        rounds(sc.n .. " wrecks", 'still', sc.n, "every wreck its own label on the screen")
        pan = { { x, home[2], z }, 1.2, zoom, moho64ui_WallSeconds() }
        WaitSeconds(0.3)
        rounds(sc.n .. " wrecks", 'moving', 150, "the biggest 150 on the screen while the camera moves")
        pan = nil
        WaitSeconds(0.3)
    end
    done()
end)
