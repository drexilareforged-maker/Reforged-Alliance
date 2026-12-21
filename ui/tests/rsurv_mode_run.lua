-- Reforged Survival, stage 2 (the mode), the interface's side: sends TestRSurvMode steps (rsurv_mode_sim.lua), follows the rounds in what the
-- interface heard (reforged/rsurv.lua State), takes window pictures (the wave card, the arrows, the closing countdown with the Recall button,
-- the end), clicks the Recall button with the mouse, and ends after RSurvRounds rounds cleared (default 20) or RSurvLimit game seconds. TEST ONLY.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function Sim(step, extra)
    local args = { Step = step }
    if extra then for k, v in extra do args[k] = v end end
    SimCallback({ Func = 'TestRSurvMode', Args = args }, true)
end
local function Window(name)
    local dir = SessionGetScenarioInfo().Options.RSurvCap
    if dir then
        local ok = moho64ui_CaptureForTests(dir .. '/' .. name .. '.png')
        WaitSeconds(1)
        LOG("TEST note: window picture " .. name .. ": " .. tostring(ok))
    end
end
local function Look(cx, cy, cz, zoom, heading, pitch)
    local cam = GetCamera('WorldCamera')
    for i = 1, 12 do
        pcall(function() cam:SnapTo({ cx, cy, cz }, { heading, pitch, 0 }, zoom) end)
        WaitFrames(2)
    end
end
ForkThread(function()
    WaitSeconds(4)
    local opts = SessionGetScenarioInfo().Options
    local target = tonumber(opts.RSurvRounds) or 20
    local limit = tonumber(opts.RSurvLimit) or 20000
    local pics = opts.RSurvPics == 'on'
    local R = import('/moho64ui/reforged/rsurv.lua')
    if opts.RSurvLang then R.Config.language = opts.RSurvLang end
    local c = GetArmyAvatars()[1]:GetPosition()
    if tonumber(opts.RSurvSpeed) then SetGameSpeed(tonumber(opts.RSurvSpeed)) end
    local lose = opts.RSurvTest == 'lose'
    -- [surv-timer] RSurvHold 'a,b,c': in those rounds some armed enemy units are held where nobody goes (the exploit: the round can only end by
    -- the wave's timer); RSurvOutside 'a,b,c': in those rounds six tanks are sent beyond the new dome's edge at the closing step (default 2,3)
    local function ListOf(text, default)
        local set = {}
        for n in string.gfind(text or default or '', '%d+') do set[tonumber(n)] = true end
        return set
    end
    local holdRounds, outsideRounds = ListOf(opts.RSurvHold, ''), ListOf(opts.RSurvOutside, '2,3')
    local smiteRounds = ListOf(opts.RSurvSmite, '')   -- [surv-timer] RSurvSmite 'a,b': in those rounds the whole wave is killed 15 seconds in (the early end)
    if not lose then Sim('autoplay') end
    if opts.RSurvTest == 'control' then Sim('control') end
    -- [surv-timer] RSurvPauseTest 'on': the pause and the speed in this run (Ranked: refused with a note; Practice: the game's own), by the global
    -- call, the Pause key, the pause button with the mouse, the console, and the speed keys' commands
    if opts.RSurvPauseTest == 'on' then
        ForkThread(function()
            local ranked = not (opts.ReforgedRSurvivalMode == 'easy' or opts.ReforgedRSurvivalMode == 'hard')
            local tag = ranked and 'Ranked' or 'Practice'
            local n = 0
            while not (R.State.round and R.State.round.ph == 'build') and n < 90 do WaitSeconds(1); n = n + 1 end
            WaitSeconds(2)
            SetGameSpeed(0)
            WaitSeconds(1)
            local function denied() return R.State.pauseDenied or 0 end
            local function lastLine() return R.State.lines[table.getn(R.State.lines)] or '' end
            local function Try(label, act)
                local d0 = denied()
                act()
                WaitSeconds(1.6)
                local paused = SessionIsPaused() and true or false
                if ranked then
                    check(tag .. ': ' .. label .. ' did not pause the game', paused, false)
                    check(tag .. ': ' .. label .. ' was counted as refused', denied() > d0, true)
                    check(tag .. ': ' .. label .. ' showed the note', lastLine(), R.Say('noPause'))
                else
                    check(tag .. ': ' .. label .. ' paused the game', paused, true)
                    check(tag .. ': ' .. label .. ' was not refused', denied(), d0)
                    SessionResume()
                    WaitSeconds(1.6)
                    check(tag .. ': resumed after ' .. label, SessionIsPaused() and true or false, false)
                end
                -- (the pause button is not left down)
                local ok, down = pcall(function()
                    local tabs = import('/lua/ui/game/tabs.lua')
                    for _, tab in tabs.controls.tabs do
                        if tab.Data and tab.Data.pause then return tab:IsChecked() end
                    end
                end)
                if ok then check(tag .. ': the pause button is up after ' .. label, down and true or false, false) end
                WaitSeconds(3.2)   -- (the note's own quiet time)
            end
            Try('the call SessionRequestPause()', function() SessionRequestPause() end)
            Try('the Pause key', function() moho64ui_Key(310, '') end)
            Try('the pause button clicked', function()
                local tabs = import('/lua/ui/game/tabs.lua')
                local btn
                for _, tab in tabs.controls.tabs do if tab.Data and tab.Data.pause then btn = tab end end
                local x, y = (btn.Left() + btn.Right()) / 2, (btn.Top() + btn.Bottom()) / 2
                moho64ui_MouseMove(x, y)
                WaitSeconds(0.3)
                moho64ui_MouseButton("Left", true, x, y)
                moho64ui_MouseButton("Left", false, x, y)
            end)
            Try('the console', function() ConExecute('UI_Lua SessionRequestPause()') end)
            -- the speed: down is refused in Ranked (put back to 0), allowed in Practice; up is allowed in both
            ConExecute('WLD_DecreaseSimRate'); ConExecute('WLD_DecreaseSimRate'); ConExecute('WLD_DecreaseSimRate')
            local lowest = 0
            for i = 1, 16 do
                WaitSeconds(0.05)
                if GetGameSpeed() < lowest then lowest = GetGameSpeed() end
            end
            check(tag .. ': the speed keys moved the speed down (the game is adjustable)', lowest < 0 or (R.State.slowSeen or 0) < 0, true)
            WaitSeconds(1.2)
            check(tag .. ': after a moment the speed is ' .. (ranked and 'back at normal' or 'still slowed'), GetGameSpeed() == 0, ranked)
            if ranked then check(tag .. ': the slowing was counted and noted', (R.State.slowDenied or 0) > 0 and lastLine() == R.Say('noSlow'), true) end
            SetGameSpeed(0)
            WaitSeconds(0.5)
            ConExecute('WLD_IncreaseSimRate'); ConExecute('WLD_IncreaseSimRate')
            WaitSeconds(1.2)
            check(tag .. ': speeding up is allowed', GetGameSpeed(), 2)
            if tonumber(opts.RSurvSpeed) then SetGameSpeed(tonumber(opts.RSurvSpeed)) else SetGameSpeed(0) end
            LOG("TEST note: pause test " .. tag .. " done")
        end)
    end
    local ids = { 'ueb3101', 'ueb3104', 'ueb3201', 'ueb1104', 'ueb1303', 'uab1104', 'xab1401', 'ueb2401', 'urb2302', 'xab2307', 'xsb2401', 'uab3104', 'xab3301', 'xeb2402', 'ueb2305', 'ues0103', 'ueb0103', 'ueb1103', 'ueb1101', 'ueb4201' }
    local lastPhase, lastRound, phaseAt = '', 0, 0
    local did = {}
    local recallTest = false
    local waited = 0
    local gotRound = false
    while waited < limit do
        WaitSeconds(1)
        waited = waited + 1
        local t = R.State.round
        if t then
            gotRound = true
            local key = tostring(t.r) .. t.ph
            if key ~= lastRound then
                lastRound = key
                phaseAt = waited
                local lines = R.PanelText(t)
                LOG(string.format("RSURVUI t=%d round %d %s t=%s alive=%s survived=%s radius %.1f next %.1f points %s/%s mod '%s' boss %s | %s", waited, t.r or 0, t.ph, tostring(t.t), tostring(t.alive), tostring(t.survived), t.rad or 0, t.nxt or 0,
                    tostring(t.mx), tostring(t.mt), tostring(t.mod), tostring(t.boss), table.concat(lines, ' | ')))
                if t.ph == 'build' and t.card then
                    LOG(string.format("RSURVUI card round %d: %d units (land %d, air %d, navy %d) tier %d, boss %d, +%d mass points, grow %s", t.r, t.card.units or 0, t.card.land or 0, t.card.air or 0, t.card.navy or 0, t.card.tier or 0, t.card.boss or 0, t.card.add or 0, tostring(t.card.grow)))
                end
                -- [surv-timer] (no enemy of the last wave is left when a build phase begins)
                if t.ph == 'build' and (t.r or 1) >= 2 then Sim('enemies', { Label = 'round ' .. t.r .. ', build phase begins' }) end
                if t.r == 1 and t.ph == 'build' then Sim('build', { Ids = ids }) end
                if t.r == 1 and t.ph == 'build' then Sim('probe') end
            end
            -- pictures
            if pics then
                if t.r == 1 and t.ph == 'build' and waited - phaseAt >= 3 and not did.card then
                    did.card = true
                    Look(c[1], c[2], c[3], 300, 0, 1.0)
                    Window('r1_build_card')
                end
                if t.r == 1 and t.ph == 'wave' and waited - phaseAt >= 2 and not did.arrows then
                    did.arrows = true
                    Look(c[1], c[2], c[3], 520, 0, 1.0)
                    Window('r1_wave_arrows')
                end
            end
            -- [surv-timer] pictures: the timer on the panel, its last 30 seconds under the panel, the closing step after a timer's end, the build
            -- phase after the purge (round 2 is a held round in a pictures run: RSurvHold=2)
            if pics and t.r == 2 then
                if t.ph == 'wave' and waited - phaseAt >= 2 and not did.tpic1 then
                    did.tpic1 = true
                    Look(c[1], c[2], c[3], 420, 0, 1.0)
                    Window('t1_wave_timer_panel')
                elseif t.ph == 'wave' and (t.t or 99) <= 25 and not did.tpic2 then
                    did.tpic2 = true
                    Look(c[1], c[2], c[3], 420, 0, 1.0)
                    Window('t2_wave_last_30_seconds')
                elseif t.ph == 'closing' and (t.t or 99) <= 12 and not did.tpic3 then
                    did.tpic3 = true
                    Look(c[1], c[2], c[3], 420, 0, 1.2)
                    Window('t3_timer_out_closing_step')
                end
            end
            if pics and t.r == 3 and t.ph == 'build' and waited - phaseAt >= 1 and not did.tpic4 then
                did.tpic4 = true
                Look(c[1], c[2], c[3], 300, 0, 1.0)
                Window('t4_build_after_purge')
            end
            if lose and t.r == 1 and t.ph == 'wave' and waited - phaseAt >= 12 and not did.kill then
                did.kill = true
                Look(c[1], c[2], c[3], 300, 0, 1.0)
                Sim('killacu')
            end
            -- the frame time with the dome on and off (RSurvPerf=on): the same late game, the same view; frames of the window's world drawing
            if opts.RSurvPerf == 'on' and t.ph == 'wave' and waited - phaseAt >= (tonumber(opts.RSurvPerfAt) or 100) and not did.perf then
                did.perf = true
                Look(c[1], c[2], c[3], 300, 0, 1.0)
                local W = moho64ui_WallSeconds
                local function Frames(n) WaitFrames(20); local t0 = W(); WaitFrames(n); return (W() - t0) * 1000 / n end
                local R2 = R.State.sent
                local on, off = {}, {}
                for i = 1, 6 do
                    ConExecute("remaster_dome " .. tostring(R.State.sent))
                    table.insert(on, Frames(500))
                    ConExecute("remaster_dome")
                    table.insert(off, Frames(500))
                end
                ConExecute("remaster_dome " .. tostring(R.State.sent))
                local function S(v) local a = 0 for _, x in v do a = a + x end return a / table.getn(v) end
                LOG(string.format("RSURVPERF round %d alive %s: frame ms with the dome %.2f %.2f %.2f %.2f %.2f %.2f (mean %.2f); without %.2f %.2f %.2f %.2f %.2f %.2f (mean %.2f)",
                    t.r or 0, tostring(t.alive), on[1], on[2], on[3], on[4], on[5], on[6], S(on), off[1], off[2], off[3], off[4], off[5], off[6], S(off)))
            end
            if t.ph == 'wave' and smiteRounds[t.r] and waited - phaseAt >= 2 and not did['smite' .. t.r] then
                did['smite' .. t.r] = true
                Sim('smite')
            end
            if t.ph == 'wave' and holdRounds[t.r] and waited - phaseAt >= 1 and not did['hold' .. t.r] then
                did['hold' .. t.r] = true
                Sim('hold', { Count = tonumber(opts.RSurvHoldCount) or 3, Corner = true })
            end
            -- the wave's enemies: are they seen inside the dome
            if t.ph == 'wave' and t.r == 1 and math.mod(waited - phaseAt, 20) == 0 and waited - phaseAt > 0 and waited - phaseAt <= 120 then Sim('enemies', { Label = 'round 1, ' .. (waited - phaseAt) .. ' s into the wave' }) end
            -- Recall: round 2 (tanks outside, the button clicked), round 3 (tanks outside, no click: they are destroyed)
            if t.ph == 'closing' and outsideRounds[t.r] and not did['out' .. t.r] then
                did['out' .. t.r] = true
                Sim('outside')
                WaitSeconds(1)
                Sim('count', { Label = 'round ' .. t.r .. ', closing, before' })
                if t.r == 2 then
                    if pics then
                        Look(c[1], c[2], c[3], 420, 0, 1.2)
                        Window('r2_closing_recall')
                    end
                    -- the mouse on the button (the middle of the screen, 168 + 17 down)
                    local fx, fy = 960, 207
                    local f = GetFrame(0)
                    pcall(function() fx = (f.Left() + f.Right()) / 2 end)
                    moho64ui_MouseMove(fx, fy)
                    WaitSeconds(0.3)
                    moho64ui_MouseButton("Left", true, fx, fy)
                    moho64ui_MouseButton("Left", false, fx, fy)
                    WaitSeconds(0.5)
                    check("the Recall button was pressed", R.State.recall, true)
                    WaitSeconds(6)
                    Sim('count', { Label = 'round 2, closing, 7 s after the click' })
                end
            end
            if t.ph == 'closing' and t.r == 2 and did.out2 and not did.afterClose2 and (t.t or 99) <= 2 then
                did.afterClose2 = true
            end
            if t.survived and t.survived >= target then break end
        end
        if R.State.result then break end
    end
    check("the interface heard the rounds", gotRound, true)
    local t = R.State.round
    LOG(string.format("RSURVUI end: round %s survived %s, game time %d, result %s", tostring(t and t.r), tostring(t and t.survived), GetGameTimeSeconds(), R.State.result and 'yes' or 'none'))
    if pics then
        Look(c[1], c[2], c[3], 300, 0, 1.0)
        WaitSeconds(2)
        Window('end')
    end
    check("the target of rounds was reached or the game ended", (t and t.survived or 0) >= target or R.State.result ~= nil, true)
    LOG("TEST done: " .. failed .. " failed")
end)
