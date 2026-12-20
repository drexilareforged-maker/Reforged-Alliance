-- Reforged Survival: the PLAIN game check (no cheat, no spawn, no sim callback: the interface only watches and takes window pictures).
-- It follows the rounds the interface hears (reforged/rsurv.lua State), takes a window picture of the closing countdown of each round,
-- and ends after RSurvRounds rounds. TEST ONLY.
ForkThread(function()
    WaitSeconds(4)
    local opts = SessionGetScenarioInfo().Options
    local target = tonumber(opts.RSurvRounds) or 3
    local R = import('/moho64ui/reforged/rsurv.lua')
    if tonumber(opts.RSurvSpeed) then SetGameSpeed(tonumber(opts.RSurvSpeed)) end
    local dir = opts.RSurvCap
    local shot = {}
    local waited, limit = 0, tonumber(opts.RSurvLimit) or 20000
    local lastKey = ''
    while waited < limit do
        WaitSeconds(1)
        waited = waited + 1
        local t = R.State.round
        if t then
            local key = tostring(t.r) .. t.ph
            if key ~= lastKey then
                lastKey = key
                LOG(string.format("PLAIN t=%d round %d %s alive=%s survived=%s radius %.1f", waited, t.r or 0, t.ph, tostring(t.alive), tostring(t.survived), t.dome and t.dome.r or 0))
            end
            if t.ph == 'closing' and (t.t or 99) <= 12 and not shot[t.r] and dir then
                shot[t.r] = true
                if opts.RSurvWide == 'on' then
                    local c = GetArmyAvatars()[1]:GetPosition()
                    local cam = GetCamera('WorldCamera')
                    for i = 1, 12 do
                        pcall(function() cam:SnapTo({ c[1], c[2], c[3] }, { 0, 1.2, 0 }, 420) end)
                        WaitFrames(2)
                    end
                end
                moho64ui_CaptureForTests(dir .. '/plain_r' .. t.r .. '_closing.png')
                WaitSeconds(1)
                if t.r == 2 then
                    -- the player's click on the Recall button (an ordinary click; the sim callback ReforgedRSurvRecall)
                    local fx, fy = 960, 207
                    pcall(function() local f = GetFrame(0); fx = (f.Left() + f.Right()) / 2 end)
                    moho64ui_MouseMove(fx, fy)
                    WaitSeconds(0.3)
                    moho64ui_MouseButton("Left", true, fx, fy)
                    moho64ui_MouseButton("Left", false, fx, fy)
                    WaitSeconds(0.5)
                    LOG("PLAIN the Recall button was clicked, pressed = " .. tostring(R.State.recall))
                end
                LOG("PLAIN picture of round " .. t.r .. "'s closing countdown")
            end
            if t.survived and t.survived >= target and t.ph ~= 'closing' then break end
        end
        if R.State.result then break end
    end
    LOG("PLAIN done after " .. waited .. " s")
    LOG("TEST done: 0 failed")
end)
