-- (ours, 2026-12-30) the replay named on the command line (/replay) watched to its end at full speed: its "Reforged Survival:" lines are compared with
-- the game's. TEST ONLY.
if not rawget(_G, "SessionIsActive") or not SessionIsActive() then
    local arg = GetCommandLineArg('/replay', 1)
    LOG('TEST note: ' .. tostring(arg and arg[1]) .. ' starts: ' .. tostring(LaunchReplaySession(arg and arg[1])))
else
    ForkThread(function()
        WaitSeconds(2)
        ConExecute('WLD_GameSpeed 10')
        local last, still = -1, 0
        while still < 15 do
            WaitSeconds(1)
            local t = GetGameTimeSeconds()
            if t == last then still = still + 1 else still = 0 end
            last = t
        end
        LOG('TEST the replay stood still at ' .. last)
        LOG('TEST done')
    end)
end
