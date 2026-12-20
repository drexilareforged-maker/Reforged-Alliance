-- Survival test, the interface's side: sends TestSurvival (survival_test_sim.lua, the mode from the game option SurvivalTest), then
-- waits for the mode's end (Sync.ReforgedSurvival 'end') or `limit` game seconds, logging what the interface showed
-- (reforged/survival.lua State), then "TEST done" with the checks: the interface got the status, and (when SurvivalExpect is
-- 'win' or 'lose') the end was that.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(3)
    local opts = SessionGetScenarioInfo().Options
    local limit = tonumber(opts.SurvivalLimit) or 6000
    local S = import('/moho64ui/reforged/survival.lua')
    if opts.SurvivalLang then S.Config.language = opts.SurvivalLang end
    if opts.SurvivalTest and string.find(opts.SurvivalTest, 'photos', 1, true) then
        -- the sim asks for pictures (Sync.TestPhoto): the camera goes there and the console's photo command is called
        local heard = {}
        AddConsoleOutputReciever(function(text) table.insert(heard, text) end)
        local OnSyncBeforePhotos = OnSync
        function OnSync()
            OnSyncBeforePhotos()
            local p = Sync.TestPhoto
            if p then
                ForkThread(function()
                    for i = 1, 30 do
                        local ok, err = pcall(function()
                            GetCamera('WorldCamera'):SnapTo({ p.x, p.y, p.z }, { p.h, p.p, 0 }, p.zoom)
                        end)
                        if not ok then LOG("TEST note: photo " .. p.name .. ": the camera: " .. tostring(err)) return end
                        WaitFrames(2)
                    end
                    heard = {}
                    ConExecute("remaster_photo")
                    for i = 1, 200 do
                        if heard[1] then break end
                        WaitFrames(1)
                    end
                    LOG("TEST note: photo " .. p.name .. ": " .. tostring(heard[1]))
                end)
            end
        end
    end
    SimCallback({ Func = 'TestSurvival', Args = {} }, true)
    local waited = 0
    local endEvent = nil
    while waited < limit do
        WaitSeconds(1)
        waited = waited + 1
        local t = S.State.last
        if math.mod(waited, 60) == 0 and t then
            LOG(string.format("SURV t=%d state=%s wave=%s/%s next=%s in %ss alive=%s nests=%s/%s", waited, tostring(t.s), tostring(t.w), tostring(t.n),
                tostring(t.next), tostring(t.t), tostring(t.alive), tostring(t.nests), tostring(t.nestsTotal)))
        end
        if S.State.ended then break end
    end
    for i, line in S.State.lines do LOG("SURV notice " .. i .. ": " .. line) end
    LOG("SURV panel: " .. tostring(S.State.panel[1]) .. " | " .. tostring(S.State.panel[2]) .. " | " .. tostring(S.State.panel[3]))
    check("the interface got the mode's status", S.State.last ~= nil, true)
    if not opts.SurvivalOpen then check("the mode ended", S.State.ended, true) end
    local want = opts.SurvivalExpect
    if want then
        local lines = S.State.endLines or {}
        local first = lines[1] or ''
        local got = string.find(first, 'Victory', 1, true) and 'win' or (string.find(first, 'Defeat', 1, true) and 'lose' or first)
        check("the end was " .. want, got, want)
    end
    LOG("TEST done: " .. failed .. " failed")
end)
