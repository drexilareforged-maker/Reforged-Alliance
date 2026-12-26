-- (ours, 2026-12-26; TODO 111) ordinary gentle beaches after the water fix: pictures from low and from the game's height
ForkThread(function()
    WaitSeconds(4)
    local van = moho64ui_CaptureForTests and SessionGetScenarioInfo().Options.ReforgedMode == 'vanilla'
    local cam = GetCamera("WorldCamera")
    local n = 0
    for _, p in { {630,17.5,230}, {530,17.5,460}, {510,17.5,540}, {200,17.5,740} } do
        for _, v in { { 0.5, 30 }, { 1.2, 90 } } do
            n = n + 1
            cam:SnapTo(p, { 0.7, v[1], 0 }, v[2]) WaitSeconds(0.8)
            moho64ui_CaptureForTests("D:/sc64-build/round96/pics/beach/new-" .. (van and "v" or "r") .. n .. ".png") WaitSeconds(0.3)
        end
    end
    LOG("TEST done") ExitApplication()
end)
