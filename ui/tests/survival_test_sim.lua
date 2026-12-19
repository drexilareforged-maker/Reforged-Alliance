-- Survival tests, the sim's side. TEST ONLY: appended to the scratch copy of data/fixes-stock/hook/lua/SimCallbacks.lua
-- by the runner (-SimTest). The interface's side (survival_run.lua) sends TestSurvival (cheats only); the mode comes from the
-- test-only game option SurvivalTest (comma list): reap = every wave unit made is killed 3 seconds later (the defenders),
-- immortal = the first army's commander takes no damage, perf = immortal and the budget times SurvivalMul (default 40),
-- nestkill = the nests' cores are killed 15 seconds in, defend = army 1 gets a ring of heavy point defenses and 12 tech 3 tanks round its commander.
do
    local DoCallbackBeforeSurvivalTest = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestSurvival' or not CheatsEnabled() then
            return DoCallbackBeforeSurvivalTest(name, data, units)
        end
        local opts = ScenarioInfo.Options or {}
        local mode = ',' .. tostring(opts.SurvivalTest or '') .. ','
        local function Has(m) return string.find(mode, ',' .. m .. ',', 1, true) ~= nil end
        local Sv = import('/moho64ui/reforged/survival_sim.lua')
        local cdr = ArmyBrains[1]:GetListOfUnits(categories.COMMAND, false)[1]
        if Has('immortal') or Has('perf') then cdr:SetCanTakeDamage(false) end
        if Has('perf') then
            Sv.Tuning.BudgetMul = tonumber(opts.SurvivalMul) or 40
        end
        if Has('defend') then
            local p = cdr:GetPosition()
            for i = 0, 9 do
                local a = i * 0.6283
                local x, z = p[1] + 14 * math.cos(a), p[3] + 14 * math.sin(a)
                CreateUnitHPR('ueb2301', 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            end
            for i = 1, 12 do
                local x, z = p[1] - 10 + i * 2, p[3] + 6
                CreateUnitHPR('uel0303', 1, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            end
        end
        if Has('reap') then
            ForkThread(function()
                local seen = {}
                while not IsGameOver() do
                    WaitTicks(10)
                    local S = Sv.State
                    if S then
                        for _, u in S.units do
                            if not u.Dead and not u:BeenDestroyed() then
                                local id = u:GetEntityId()
                                if not seen[id] then seen[id] = GetGameTick() end
                                if GetGameTick() - seen[id] >= 30 then u:Kill() end
                            end
                        end
                    end
                end
            end)
        end
        ForkThread(function()
            local last, lastWall = GetGameTick(), GetSystemTimeSecondsOnlyForProfileUse()
            while not IsGameOver() do
                WaitTicks(100)
                local S = Sv.State
                local now = GetSystemTimeSecondsOnlyForProfileUse()
                local ticks = GetGameTick() - last
                if S and Has('perf') then
                    LOG(string.format("SURVPERF tick %d wave %d alive %d pending %d: %.2f ms a tick over the last %d ticks",
                        GetGameTick(), S.wave, S.alive, table.getn(S.pending), (now - lastWall) * 1000 / ticks, ticks))
                end
                last, lastWall = GetGameTick(), now
            end
        end)
        if Has('nestkill') then
            ForkThread(function()
                WaitTicks(150)
                for _, n in Sv.State.nests do
                    if n.core and not n.core.Dead then n.core:Kill() end
                end
            end)
        end
        Sync.TestSurvival = 'started'
    end
end
