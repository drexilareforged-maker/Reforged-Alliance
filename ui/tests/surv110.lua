-- (ours, 2026-12-30) Reforged Survival's wave table 2, the interface's side: what the panel and the notices say in both languages, with pictures
-- (option S110Pics: a folder). The checks of the simulation: surv110_sim.lua. Options: ReforgedRSurvivalStartRound, S110Limit (game seconds). TEST ONLY.
ForkThread(function()
    WaitSeconds(3)
    local o = SessionGetScenarioInfo().Options
    local R = import('/moho64ui/reforged/rsurv.lua')
    SimCallback({ Func = 'TestSurv110', Args = {} }, true)
    SetGameSpeed(tonumber(o.RSurvSpeed) or 10)
    local limit, last, shots, said = tonumber(o.S110Limit) or 900, '', {}, 0
    local function Shot(name)
        if not o.S110Pics or shots[name] then return end
        shots[name] = true
        SetGameSpeed(0)
        WaitSeconds(1.2)
        LOG('TEST note: picture ' .. name .. ' ' .. tostring(moho64ui_CaptureForTests(o.S110Pics .. '/' .. name .. '.png')))
        WaitSeconds(1)
        SetGameSpeed(tonumber(o.RSurvSpeed) or 10)
    end
    local bad = 0
    while GetGameTimeSeconds() < limit and not R.State.result do
        WaitSeconds(0.3)
        local t = R.State.round
        if t then
            local lang = R.Config.language
            for _, l in { 'en', 'ru' } do
                R.Config.language = l
                local ok, lines = pcall(R.PanelText, t)
                local text = ok and table.concat(lines, ' | ') or 'ERROR ' .. tostring(lines)
                if not ok or table.getn(lines) > 8 or string.find(text, 'mod_') then bad = bad + 1; LOG('TEST note: a bad panel, ' .. (ok and table.getn(lines) or 0) .. ' lines: ' .. text) end
                local key = l .. t.r .. t.ph .. table.getn(t.st or {}) .. tostring((t.alive or 0) > 0)
                if not shots[key] then shots[key] = true; LOG('TEST panel ' .. l .. ': ' .. text .. ' || big: ' .. tostring((R.BigText(t)))) end
            end
            R.Config.language = lang
            while said < table.getn(R.State.lines) do said = said + 1; LOG('TEST said at ' .. math.floor(GetGameTimeSeconds()) .. ': ' .. R.State.lines[said]) end
            if t.ph == 'build' then Shot('build' .. t.r) elseif t.ph == 'closing' then Shot('closing' .. t.r) end
            if t.st and t.st[1] then Shot('site_' .. t.st[1].k) end
            if t.ph == 'wave' and (t.t or 99) < 14 and (t.alive or 0) > 0 then Shot('edge' .. t.r) end
        end
    end
    LOG('TEST ' .. (bad == 0 and 'ok   ' or 'FAIL ') .. 'every panel has its words and at most 8 lines')
    LOG('TEST the interface is through at ' .. GetGameTimeSeconds())
end)
