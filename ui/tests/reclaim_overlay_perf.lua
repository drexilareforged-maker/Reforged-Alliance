-- The reclaim labels' cost (a player's report of 2026-12-09, a player: "Pressing and holding the Ctrl+Shift key
-- combination (which displays the amount of reclaimable matter) causes a significant drop in performance"). Measures
-- the frames of the live window (a hidden one: work/reclaim/run_test.ps1 -Window -Callbacks) with the labels off and
-- on, held by the keys as a player holds them, in two scenes: the map's trees (every tree group of the map broken into
-- its single trees, as a long battle breaks them) and a battlefield of several hundred wrecks; each close up and from
-- far off; the camera standing still, then moving along the map as a player scrolls (SnapTo every frame, the same with
-- the labels on and off). Off and on in turns, five rounds each (the PC is shared). Logs "TEST perf <scene> <zoom>
-- <still|moving>: on/off frame rate <median> ..." lines (and "TEST stats" lines from the module's Stats, where it has
-- them); the frame times are the PC's clock between frames (moho64ui_WallSeconds), not the game's. Needs work/reclaim/test_callbacks.lua
-- (TestBreakTrees, TestWreckField).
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

-- a control that notes the PC's clock at every frame
local Group = import('/lua/maui/group.lua').Group
local stamps, recording = {}, false
local ticker
local pan = nil  -- { at, pitch, zoom, t0 }: the camera moved along the map every frame while set (a player scrolling)
local function startTicker()
    ticker = Group(GetFrame(0))
    ticker.Left:Set(0) ticker.Top:Set(0) ticker.Width:Set(1) ticker.Height:Set(1)
    ticker:DisableHitTest()
    ticker.OnFrame = function(self, delta)
        if recording then table.insert(stamps, moho64ui_WallSeconds()) end
        if pan then
            local t = moho64ui_WallSeconds() - pan[4]
            local d = math.mod(t * 40, 160)  -- (40 a second, there and back over 80)
            if d > 80 then d = 160 - d end
            GetCamera('WorldCamera'):SnapTo({ pan[1][1] - 40 + d, pan[1][2], pan[1][3] }, { 0, pan[2], 0 }, pan[3])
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
    if n == 0 then return { n = 0, mean = 0, p95 = 0, max = 0 } end
    local sum = 0
    for _, v in d do sum = sum + v end
    return { n = n, mean = sum / n, p95 = d[math.max(1, math.floor(n * 0.95))], max = d[n],
             fps = n / math.max(0.001, stamps[n + 1] - stamps[1]) }
end
local function report(scene, zoom, state, r, labels)
    LOG(string.format("TEST perf %s %s %s frames=%d fps=%.1f mean=%.2f p95=%.2f max=%.2f labels=%d", scene, zoom, state, r.n, r.fps or 0,
        r.mean, r.p95, r.max, labels or 0))
end

-- (an instrumented module, the diagnosis's copy, says where its time goes: RL.Diag)
local function statsLine(RL, what)
    if not rawget(RL, "Stats") then return end
    local s = RL.Stats()
    LOG(string.format("TEST stats %s works=%d work=%.2fms/each last=%.2fms lays=%d level=%s sums=%d labels made=%d; labels moved with the camera %d times, %.2f ms each", what, s.works,
        s.works > 0 and s.workSeconds * 1000 / s.works or 0, s.lastWork * 1000, s.lays, s.level, s.sums, rawget(RL, "LabelsMade") and RL.LabelsMade() or -1,
        s.moves or 0, (s.moves or 0) > 0 and s.moveSeconds * 1000 / s.moves or 0))
end
local function diagLine(RL, what)
    if not rawget(RL, "Diag") then return end
    local d = RL.Diag()
    LOG(string.format("TEST diag %s works=%d work=%.2fms/each max=%.1fms visited=%.0f/each groups=%.0f/each sort=%.2fms/each proj=%.2fms/each frames=%d place=%.2fms/frame max=%.1fms made=%d make=%.1fms",
        what, d.works, d.works > 0 and d.workS * 1000 / d.works or 0, d.maxWorkS * 1000, d.works > 0 and d.visited / d.works or 0,
        d.works > 0 and d.groups / d.works or 0, d.works > 0 and d.sortS * 1000 / d.works or 0, d.works > 0 and d.projS * 1000 / d.works or 0,
        d.frames, d.frames > 0 and d.placeS * 1000 / d.frames or 0, d.maxPlaceS * 1000, d.made, d.makeS * 1000))
    if rawget(RL, "DiagReset") then RL.DiagReset() end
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

ForkThread(function()
    WaitSeconds(5)
    local RL = import('/moho64ui/reforged/reclaimlabels.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    if not (cdr and view) then
        check("a commander and a world view", false, true)
        return done()
    end
    startTicker()
    local home = cdr:GetPosition()
    local size = SessionGetScenarioInfo().size or { 1024, 1024 }
    LOG(string.format("TEST note: map %d x %d, %d props told at the start", size[1], size[2], RL.Count()))
    -- the mouse in the middle of the view, still (the cursor's own work the same in every measurement)
    moho64ui_MouseMove(view.Left() + view.Width() / 2, view.Top() + view.Height() / 2)

    -- One scene at three zooms. The PC is shared with other games (other builders' runs), whose load drifts over seconds:
    -- off and on are measured in turns, Rounds rounds of 1.5 s off, the keys down (their first half second apart), 1.5 s
    -- on; the median of the rounds' on/off frame rates is the result. Then the same with the camera moving.
    local Rounds = 5
    local function median(t)
        table.sort(t)
        local n = table.getn(t)
        if n == 0 then return 0 end
        if math.mod(n, 2) == 1 then return t[(n + 1) / 2] end
        return (t[n / 2] + t[n / 2 + 1]) / 2
    end
    local function rounds(name, zoom, what)
        local ratios, offMs, onMs, downMax, labels = {}, {}, {}, 0, 0
        local downs, offMaxes, shows = {}, {}, {}
        local s0 = rawget(RL, "Stats") and RL.Stats().works or 0
        for r = 1, Rounds do
            local off = measure(1.5)
            keys(true)
            local down = measure(0.5)
            local on = measure(1.5)
            if r == 1 then check(name .. ", " .. zoom .. ", " .. what .. ": Ctrl and Shift held, the labels show", RL.Showing(), true) end
            labels = RL.LabelCount()
            keys(false)
            WaitSeconds(0.25)
            if r == 1 then check(name .. ", " .. zoom .. ", " .. what .. ": let go, they go", RL.Showing(), false) end
            table.insert(ratios, (on.fps or 0) / math.max(0.001, off.fps or 1))
            table.insert(offMs, off.mean)
            table.insert(onMs, on.mean)
            downMax = math.max(downMax, down.max, on.max)
            table.insert(downs, down.max)
            table.insert(offMaxes, off.max)
            if rawget(RL, "Stats") then table.insert(shows, (RL.Stats().lastShow or 0) * 1000) end
        end
        local works = rawget(RL, "Stats") and RL.Stats().works - s0 or -1
        LOG(string.format("TEST perf %s %s %s: on/off frame rate %.3f (median of %d rounds; worst %.3f), frame %.2f -> %.2f ms (medians), longest frame with the keys down %.1f ms, %d labels, %d workings-out",
            name, zoom, what, median(ratios), Rounds, ratios[1], median(offMs), median(onMs), downMax, labels, works))
        statsLine(RL, name .. ' ' .. zoom .. ' ' .. what)
        LOG(string.format("TEST perf %s %s %s: the keys' first half second's longest frame %.1f ms (median of the rounds; %.1f the most), the labels' own showing %.2f ms (median); off, the longest frame %.1f ms (median of the rounds)",
            name, zoom, what, median(downs), downs[table.getn(downs)], median(shows), median(offMaxes)))
    end
    local function scene(name, at, zooms)
        for _, z in zooms do
            GetCamera('WorldCamera'):SnapTo(at, { 0, z[2], 0 }, z[1])
            WaitSeconds(1.0)
            rounds(name, z[3], 'still')
            pan = { at, z[2], z[1], moho64ui_WallSeconds() }
            WaitSeconds(0.3)
            rounds(name, z[3], 'moving')
            pan = nil
            WaitSeconds(0.3)
        end
    end

    -- 1. the map's trees as the game starts (its tree groups whole), then every tree group broken into its single trees
    scene('mapstart', home, { { 55, 1.0, 'close' }, { 180, 1.2, 'middle' }, { 600, 1.5, 'far' } })
    SimCallback({ Func = 'TestBreakTrees', Args = { x0 = 0, z0 = 0, x1 = size[1], z1 = size[2] } })
    WaitSeconds(15)
    LOG("TEST note: " .. RL.Count() .. " props told after the tree groups broke")
    check("the trees broke into many props", RL.Count() > 5000, true)
    scene('trees', home, { { 55, 1.0, 'close' }, { 180, 1.2, 'middle' }, { 600, 1.5, 'far' } })

    -- 2. a battlefield: 600 enemy tanks' wrecks near the commander
    local bx, bz = home[1] + 20, home[3] - 60
    local before = RL.Count()
    SimCallback({ Func = 'TestWreckField', Args = { army = 2, bp = 'uel0201', x = bx, z = bz, rows = 20, cols = 30, step = 3 } })
    WaitSeconds(8)
    local n, mass = RL.MassNear(bx + 45, bz + 30, 70)
    LOG(string.format("TEST note: %d props told (%d more), %d within 70 of the field's middle with %.0f mass", RL.Count(), RL.Count() - before, n, mass))
    check("the battlefield's wrecks are told of", RL.Count() - before >= 500, true)
    scene('wrecks', { bx + 45, home[2], bz + 30 }, { { 55, 1.0, 'close' }, { 180, 1.2, 'middle' }, { 600, 1.5, 'far' } })
    done()
end)
