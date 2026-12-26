-- (ours, 2026-12-26; TODO 128) an enemy experimental and an enemy light tank as never-seen radar marks, each pointed at with the mouse:
-- two pictures (the frames must be equal); then the player's own Cybran build drone at work (TODO 125: no bar at it): a third.
ForkThread(function()
    local failed = 0
    local function check(what, ok, got)
        if not ok then failed = failed + 1 end
        LOG("TEST " .. (ok and "ok   " or "FAIL ") .. what .. ": " .. tostring(got))
    end
    WaitSeconds(5)
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local home, army = GetArmyAvatars()[1]:GetPosition(), GetFocusArmy()
    local sx, sz = home[1] < 512 and 1 or -1, home[3] < 512 and 1 or -1
    local function spawn(who, bp, x, z) SimCallback({ Func = 'TestSpawn', Args = { army = who, bp = bp, x = x, z = z, count = 1 } }, false) end
    for i = 0, 3 do spawn(army, 'ueb1301', home[1] - sx * 20, home[3] + sz * 12 * i) end
    spawn(army, 'ueb3201', home[1] + sx * 6, home[3] + sz * 10)
    local big, small = { home[1] + sx * 75, home[2], home[3] + sz * 45 }, { home[1] + sx * 45, home[2], home[3] + sz * 75 }
    spawn(3, 'uel0401', big[1], big[3])
    spawn(3, 'uel0101', small[1], small[3])
    spawn(army, 'url0309', home[1] - sx * 8, home[3] - sz * 8)
    WaitSeconds(4)
    local unitview = import('/lua/ui/game/unitview.lua')
    local function shot(name, at)
        GetCamera('WorldCamera'):SnapTo(at, nil, 60)
        WaitSeconds(2)
        local p = view:Project(at)
        moho64ui_MouseMove(view.Left() + p.x - 30, view.Top() + p.y - 30)
        WaitSeconds(0.3)
        moho64ui_MouseMove(view.Left() + p.x, view.Top() + p.y)
        WaitSeconds(1.5)
        local info = unitview.GetRolloverInfo and unitview.GetRolloverInfo()
        check(name .. ": what is pointed at", (info and info.blueprintId) == 'unknown', info and info.blueprintId)
        moho64ui_CaptureForTests(name .. ".png")
        WaitSeconds(1)
    end
    shot("fog-big", big)
    shot("fog-small", small)
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(1)
    ExitApplication()
end)
