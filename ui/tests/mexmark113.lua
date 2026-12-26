-- (ours, 2026-12-26; TODO 113) pictures over a finished extractor from many heights: no mark of a free mass point on it at any
-- of them, and the free points keep theirs
ForkThread(function()
    WaitSeconds(4)
    local got, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.Mex113 then got = Sync.Mex113 end return before() end
    SimCallback({ Func = 'Mex113', Args = { a = GetFocusArmy() } }, false)
    while not got do WaitSeconds(0.1) end
    WaitSeconds(1)
    local dir = rawget(_G, "MEX113_DIR") or "D:/sc64-build/f94/pics/mex113/"
    for _, z in { 60, 100, 140, 180, 220, 260, 300, 340, 400 } do
        GetCamera("WorldCamera"):SnapTo({ got[1][1], got[1][2], got[1][3] }, { 3.1415927, 1.5, 0 }, z) WaitSeconds(0.5)
        moho64ui_CaptureForTests(dir .. string.format("%03d", z) .. ".png") WaitSeconds(0.2)
    end
    LOG("TEST done") ExitApplication()
end)
