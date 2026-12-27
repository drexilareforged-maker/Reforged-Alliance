-- (ours, 2026-12-27; TODO 160) that blast over time, from the usual height: the place it struck is the middle of each picture
ForkThread(function()
    WaitSeconds(3)
    ConExecute("SallyShears")
    local hit, before = nil, _G.OnSync
    _G.OnSync = function() if Sync.Nuke160Hit then hit = Sync.Nuke160Hit end return before() end
    SimCallback({ Func = 'Nuke160', Args = { a = GetFocusArmy() } }, false)
    ConExecute("wld_GameSpeed 10")
    while not hit do WaitSeconds(0.05) end
    ConExecute("wld_GameSpeed 0")
    local t0 = GetGameTimeSeconds()
    local off = SessionGetScenarioInfo().Options.Nuke160Off and { 12, 5 } or { 0, 0 }  -- (as in the picture of the post: the place right of and below the middle)
    for _, s in off[1] > 0 and { 8, 10, 12, 14 } or { 5, 12, 20, 28, 36, 45 } do
        while GetGameTimeSeconds() - t0 < s do WaitSeconds(0.05) end
        GetCamera("WorldCamera"):SnapTo({ hit.x - off[1], hit.y, hit.z - off[2] }, { 3.1415927, 1.25, 0 }, 75) WaitSeconds(0.3)
        moho64ui_CaptureForTests("D:/sc64-build/round100/out/nuke160/" .. hit.name .. (off[1] > 0 and "o" or "") .. "-" .. s .. ".png")
    end
    WaitSeconds(0.3)
    LOG("TEST done: 0 failed") ExitApplication()
end)
