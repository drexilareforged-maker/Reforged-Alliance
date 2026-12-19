-- [leftover2 test only] PR-76 in a replay: a replay of pr76's game, paused and resumed; the walker's drawn place is sampled
local function arg(name) local a = GetCommandLineArg(name, 1) return a and a[1] end
if not rawget(_G, "SessionIsActive") or not SessionIsActive() then
    ForkThread(function()
        WaitSeconds(1)
        local ok = LaunchReplaySession(arg("/replay"))
        LOG("TEST note: LaunchReplaySession " .. tostring(ok))
    end)
    return
end
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function sample(id, seconds, what)
    local pts, lo, hi = {}, 1e9, -1e9
    local t0 = CurrentTime()
    while CurrentTime() - t0 < seconds do
        local d = moho64ui_DrawnUnit(tostring(id))
        if d then table.insert(pts, { d.x, d.z }) lo = math.min(lo, d.moment) hi = math.max(hi, d.moment) end
        WaitSeconds(0.001)
    end
    local path, back, lastDir = 0, 0, nil
    for i = 2, table.getn(pts) do
        local dx, dz = pts[i][1] - pts[i - 1][1], pts[i][2] - pts[i - 1][2]
        path = path + math.sqrt(dx * dx + dz * dz)
        if math.abs(dx) + math.abs(dz) > 1e-4 then
            if lastDir and (dx * lastDir[1] + dz * lastDir[2]) < 0 then back = back + 1 end
            lastDir = { dx, dz }
        end
    end
    LOG(string.format("TEST note: %s: %d frames, path %.3f, reversals %d, moments %.3f..%.3f, paused %s", what, table.getn(pts), path, back, lo, hi, tostring(SessionIsPaused() and true or false)))
    return path, back
end
ForkThread(function()
    local id = 1
    local waited = 0
    while not moho64ui_DrawnUnit(tostring(id)) and waited < 60 do WaitSeconds(0.5) waited = waited + 0.5 end
    check("replay: the walker is drawn", moho64ui_DrawnUnit(tostring(id)) ~= nil, true)
    WaitSeconds(2)
    local path = sample(id, 1.5, "replay running")
    check("replay running: it moves", path > 1, true)
    SessionRequestPause()
    WaitSeconds(0.4)
    local p2, b2 = sample(id, 3, "replay paused")
    check("replay paused: the picture stands still (x1000)", math.floor(p2 * 1000), 0)
    check("replay paused: no back and forth", b2, 0)
    SessionResume()
    WaitSeconds(1)
    local p3, b3 = sample(id, 1.5, "replay resumed")
    check("replay resumed: it moves, no back and forth", p3 > 1 and b3 == 0, true)
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(1)
    ExitApplication()
end)
