-- (ours, 2026-12-26; TODO 111) the sea seen from inside a shield's bubble, low over the water (Haven Reef, X1MP_004), without
-- the shields and with them: the bubble may tint what lies behind it and no more. Pictures to be looked at.
ForkThread(function()
    WaitSeconds(4)
    local to = "D:/sc64-build/round96/pics/s96-"
    local cam = GetCamera("WorldCamera")
    local views = { { {272, 17.5, 176}, 1.2, 24 }, { {272, 17.5, 176}, 2.6, 24 }, { {272, 17.5, 176}, -1.2, 24 }, { {272, 17.5, 176}, -2.4, 24 } }
    for pass = 1, 2 do
        for v, view in views do
            cam:SnapTo(view[1], { view[2], 0.12, 0 }, view[3])
            WaitSeconds(1)
            moho64ui_CaptureForTests(to .. pass .. v .. ".png")
            WaitSeconds(0.3)
        end
        if pass == 1 then
            SimCallback({ Func = 'Sea111', Args = { a = GetFocusArmy() } }, false)
            WaitSeconds(7)
        end
    end
    LOG("TEST done") ExitApplication()
end)
