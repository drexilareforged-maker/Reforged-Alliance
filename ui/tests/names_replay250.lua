-- (ours, 2026-12-29; TODO 250) A replay played to 180 s for its fingerprints (run.ps1 -Replay <file> -Fp), and the commanders' names in it.
if not rawget(_G, 'SessionIsActive') or not SessionIsActive() then
    local file = (GetCommandLineArg('/replay', 1) or {})[1]
    LOG("TEST note: the replay starts: " .. tostring(file and LaunchReplaySession(file)))
    return
end
ForkThread(function()
    WaitSeconds(5)
    ConExecute("WLD_GameSpeed 5")
    while GetGameTimeSeconds() < 180 do WaitSeconds(0.1) end
    for a = 1, 3 do
        local u = GetUnitById((a - 1) * 1048576)
        LOG("TEST note: army " .. a .. "'s first unit is called " .. tostring(u and u:GetCustomName()))
    end
    LOG("TEST done: 0 failed") WaitSeconds(1) ExitApplication()
end)
