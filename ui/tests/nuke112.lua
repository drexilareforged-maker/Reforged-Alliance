-- (ours, 2026-12-26; TODO 112) pictures of each faction's nuclear cloud, straight down and from the side, with the place it struck in the middle
ForkThread(function()
    WaitSeconds(4)
    ConExecute("wld_GameSpeed 4") ConExecute("SallyShears")
    local hit, done, before = nil, nil, _G.OnSync
    _G.OnSync = function() if Sync.Nuke112 then hit = Sync.Nuke112 end if Sync.Nuke112Done then done = true end return before() end
    SimCallback({ Func = 'Nuke112', Args = { a = GetFocusArmy() } }, false)
    local shot = 0
    while not done do
        WaitSeconds(0.1)
        if hit then
            local h = hit hit = nil
            for _, s in { 4, 8, 12, 18, 24 } do
                while GetGameTimeSeconds() < 0 do WaitSeconds(0.1) end
                local t0 = h.t0 or GetGameTimeSeconds() h.t0 = t0
                while GetGameTimeSeconds() - t0 < s and not hit do WaitSeconds(0.05) end
                GetCamera("WorldCamera"):SnapTo({ h.x, h.y, h.z }, { 3.1415927, 0.6, 0 }, 200) WaitSeconds(0.25)
                moho64ui_CaptureForTests("D:/sc64-build/f94/pics/nuke112/" .. h.name .. "-" .. s .. ".png")
                WaitSeconds(0.1)
            end
        end
    end
    LOG("TEST done") ExitApplication()
end)
