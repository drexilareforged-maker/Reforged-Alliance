-- Reforged Survival balance measurements (rsbal1): the interface's side. Sends TestRSBal steps (rsbal_sim.lua), follows the rounds in what the
-- interface heard, ends after RSurvRounds rounds cleared (default 6) or RSurvLimit game seconds. Options: RSurvSpeed, RBalDef (defender scale). TEST ONLY.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function Sim(step, extra)
    local args = { Step = step }
    if extra then for k, v in extra do args[k] = v end end
    SimCallback({ Func = 'TestRSBal', Args = args }, true)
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
    local target = tonumber(opts.RSurvRounds) or 6
    local limit = tonumber(opts.RSurvLimit) or 20000
    local R = import('/moho64ui/reforged/rsurv.lua')
    local c = GetArmyAvatars()[1]:GetPosition()
    if tonumber(opts.RSurvSpeed) then SetGameSpeed(tonumber(opts.RSurvSpeed)) end
    if opts.RBalPlay == 'none' then LOG('RSBALUI the commander alone, mortal')
    elseif opts.RBalPlay == 'ref' then Sim('ref', { Def = tonumber(opts.RBalDef) or 1 }) else Sim('play', { Def = tonumber(opts.RBalDef) or 1 }) end
    Sim('measure')
    local lastKey = ''
    local waited, gotRound = 0, false
    local picRound = {}
    local pics = opts.RSurvPics == 'on'
    while waited < limit do
        WaitSeconds(1)
        waited = waited + 1
        local t = R.State.round
        if t then
            gotRound = true
            local key = tostring(t.r) .. t.ph
            if key ~= lastKey then
                lastKey = key
                LOG(string.format("RSBALUI t=%d round %d %s t=%s alive=%s survived=%s radius %.1f next %.1f spawned %s", waited, t.r or 0, t.ph, tostring(t.t), tostring(t.alive), tostring(t.survived), t.rad or 0, t.nxt or 0, tostring(t.spawned)))
                if t.ph == 'wave' then   -- (the count must be right from the first beat of the wave: never 0 while units were made)
                    check(string.format("round %d: the first sync of the wave counts its units (%s alive, %s made)", t.r or 0, tostring(t.alive), tostring(t.spawned)), (t.alive or 0) > 0 and (t.alive or 0) <= (t.spawned or 0), true)
                end
                if t.ph == 'build' and t.card then
                    LOG(string.format("RSBALUI card round %d: %d units (land %d, air %d, navy %d) tier %d, boss %d", t.r, t.card.units or 0, t.card.land or 0, t.card.air or 0, t.card.navy or 0, t.card.tier or 0, t.card.boss or 0))
                end
            end
            -- (pictures: the speed goes to 1 in the build phase before a picture round and the picture is taken 1 s after the wave comes)
            local want = false
            for r in string.gfind(opts.RSurvPicRounds or '', '%d+') do if tonumber(r) == t.r then want = true end end
            if pics and want and not picRound[t.r] then
                if t.ph == 'build' and tonumber(opts.RSurvSpeed) then SetGameSpeed(1) end
                if t.ph == 'wave' then
                    picRound[t.r] = true
                    WaitSeconds(1.5)
                    Look(c[1], c[2], c[3], 1100, 0, 1.5)
                    Window(string.format('spawn_round%02d_radius%03d', t.r, math.floor(t.rad or 0)))
                    Look(c[1], c[2], c[3], 420, 0, 1.5)
                    Window(string.format('spawn_round%02d_radius%03d_close', t.r, math.floor(t.rad or 0)))
                    if tonumber(opts.RSurvSpeed) then SetGameSpeed(tonumber(opts.RSurvSpeed)) end
                end
            end
            if t.survived and t.survived >= target then break end
        end
        if R.State.result then break end
    end
    check("the interface heard the rounds", gotRound, true)
    local t = R.State.round
    LOG(string.format("RSBALUI end: round %s survived %s, game time %d, result %s", tostring(t and t.r), tostring(t and t.survived), GetGameTimeSeconds(), R.State.result and 'yes' or 'none'))
    LOG("TEST done: " .. failed .. " failed")
end)
