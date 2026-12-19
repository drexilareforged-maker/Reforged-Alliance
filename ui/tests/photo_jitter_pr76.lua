-- [leftover test only] PR-76: while the game is paused (the photo mode pauses it, or the pause itself) the picture
-- stands still. The game's camera tracks a walking commander (its focus is the unit's place as the frame shows it,
-- FollowedPlace); its focus is sampled every frame while the game runs, then in the photo mode, then in a plain pause.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function walkTo(unit, place)
    local at = import("/lua/ui/game/worldview.lua").viewLeft:Project(place)
    SelectUnits({unit})
    moho64ui_MouseMove(at.x, at.y)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Right", true, at.x, at.y)
    moho64ui_MouseButton("Right", false, at.x, at.y)
    WaitSeconds(0.4)
end
-- the focus sampled every frame for `seconds`: the path's length, the largest distance from the first, the reversals
WALKER = 0
MOMENTS = {}
local function sample(cam, seconds, what)
    local pts = {}
    MOMENTS = { lo = 1e9, hi = -1e9 }
    local t0 = CurrentTime()
    while CurrentTime() - t0 < seconds do
        local d = moho64ui_DrawnUnit(tostring(WALKER))
        if d then
            table.insert(pts, { d.x, d.z })
            MOMENTS.lo = math.min(MOMENTS.lo, d.moment) MOMENTS.hi = math.max(MOMENTS.hi, d.moment)
        end
        WaitSeconds(0.001)
    end
    local path, far, back = 0, 0, 0
    local lastDir = nil
    for i = 2, table.getn(pts) do
        local dx, dz = pts[i][1] - pts[i - 1][1], pts[i][2] - pts[i - 1][2]
        local d = math.sqrt(dx * dx + dz * dz)
        path = path + d
        local fx, fz = pts[i][1] - pts[1][1], pts[i][2] - pts[1][2]
        far = math.max(far, math.sqrt(fx * fx + fz * fz))
        if d > 1e-4 then
            if lastDir and (dx * lastDir[1] + dz * lastDir[2]) < 0 then back = back + 1 end
            lastDir = { dx, dz }
        end
    end
    LOG(string.format("TEST note: %s: %d frames, path %.3f, farthest %.3f, reversals %d, moments %.3f..%.3f", what, table.getn(pts), path, far, back, MOMENTS.lo, MOMENTS.hi))
    return path, far, back, table.getn(pts)
end
ForkThread(function()
    WaitSeconds(12)
    local acu = GetArmyAvatars()[1]
    local p = acu:GetPosition()
    local cam = GetCamera("WorldCamera")
    cam:SnapTo(p, nil, 60)
    SimCallback({ Func = "LO_Walker", Args = { x = p[1] + 8, z = p[3] + 8 } }, false)
    WaitSeconds(2)
    UISelectionByCategory("LAND MOBILE TECH1 DIRECTFIRE", false, false, false, false)
    local walker = (GetSelectedUnits() or {})[1]
    SelectUnits(nil)
    check("the walker is there", walker ~= nil, true)
    if not walker then LOG("TEST done: " .. failed .. " failed") ExitApplication() return end
    local a = walker:GetPosition()
    WaitSeconds(1)
    local b = walker:GetPosition()
    LOG(string.format("TEST note: walker moved %.2f in 1 s", math.sqrt((a[1] - b[1]) * (a[1] - b[1]) + (a[3] - b[3]) * (a[3] - b[3]))))
    WALKER = walker:GetEntityId()
    cam:TrackEntities({ walker:GetEntityId() }, 60, 0)
    WaitSeconds(1)
    local path, far, back = sample(cam, 1.5, "running")
    check("running: the tracked commander moves", path > 1, true)
    ConExecute("remaster_photo_mode")
    WaitSeconds(0.25)
    check("the photo mode is open and paused the game", tostring(moho64ui_PhotoMode().open) .. " " .. tostring(SessionIsPaused()), "true true")
    path, far, back = sample(cam, 3, "photo mode")
    check("photo mode: the picture stands still (path of the unit's drawn place, x1000)", math.floor(path * 1000), 0)
    check("photo mode: no back and forth", back, 0)
    ConExecute("remaster_photo_mode")
    WaitSeconds(1.5)
    check("the photo mode closed, the game goes on", tostring(moho64ui_PhotoMode().open) .. " " .. tostring(SessionIsPaused()), "false false")
    path = sample(cam, 1, "running again")
    check("running again: it moves", path > 0.5, true)
    SessionRequestPause()
    WaitSeconds(0.25)
    path, far, back = sample(cam, 3, "paused")
    check("paused: the picture stands still (x1000)", math.floor(path * 1000), 0)
    check("paused: no back and forth", back, 0)
    SessionResume()
    WaitSeconds(1)
    path = sample(cam, 1, "resumed")
    check("resumed: it moves", path > 0.5, true)
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(1)
    ExitApplication()
end)
