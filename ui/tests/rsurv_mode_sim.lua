-- Reforged Survival, stage 2 (the mode), the sim's side. TEST ONLY: appended to the scratch copy of data/fixes-stock/hook/lua/SimCallbacks.lua
-- by the runner (-SimTest). The interface's side (rsurv_mode_run.lua) sends TestRSurvMode with a step. The game option ReforgedRSurvival is 'on'.
-- Steps: autoplay (the player is made immortal and gets defenders each round: the run plays itself), outside (a few tanks are sent beyond
-- the dome's new edge: the Recall test), count (how many of the player's mobile units stand outside the dome), enemies (how many enemy units
-- stand where), probe (are the enemy units inside the dome seen by the player's army).
do
    local T = { made = 0 }
    local DoCallbackBeforeRSurvMode = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestRSurvMode' or not CheatsEnabled() then
            return DoCallbackBeforeRSurvMode(name, data, units)
        end
        local M = import('/moho64ui/reforged/rsurv_mode.lua')
        local Rs = import('/moho64ui/reforged/rsurv_sim.lua')
        local step = data and data.Step
        local brain = ArmyBrains[1]
        local function Make(id, x, z)
            return CreateUnitHPR(id, brain.Name, x, GetTerrainHeight(x, z), z, 0, 0, 0)
        end
        if step == 'autoplay' then
            ForkThread(function()
                WaitTicks(30)
                local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
                if cdr then cdr:SetCanTakeDamage(false) end
                local last = 0
                while not IsGameOver() do
                    WaitTicks(10)
                    local S = M.State
                    if S and S.rsRound and S.rsRound ~= last and S.phase == 'build' then
                        last = S.rsRound
                        local r = S.rsRound
                        local n = 4 + 2 * r
                        local x, z = Rs.Dome.x, Rs.Dome.z
                        local R = Rs.Dome.radius
                        local ring = math.max(8, math.min(R - 6, 24))
                        for i = 1, n do
                            local a = i * 6.2832 / n
                            local u = Make('uel0303', x + math.cos(a) * ring, z + math.sin(a) * ring)
                            T.made = T.made + 1
                        end
                        for i = 1, 2 + math.floor(r / 2) do
                            local a = i * 1.7
                            Make('uel0205', x + math.cos(a) * (ring - 4), z + math.sin(a) * (ring - 4))
                        end
                        LOG(string.format("RSURVTEST round %d: %d defenders made (radius %.1f)", r, n, R))
                    end
                    if cdr and not cdr.Dead then cdr:AdjustHealth(cdr, 100000) end
                end
            end)
            -- [surv-timer] RSurvHunt 'on': in a round that is not a held one (RSurvHold) the defenders hunt: every 5 seconds of a wave all the
            -- player's soldiers attack-move to the enemy unit nearest the dome's middle, so that the round can end early (like a player's would)
            if ScenarioInfo.Options.RSurvHunt == 'on' then
                local holdSet = {}
                for n in string.gfind(ScenarioInfo.Options.RSurvHold or '', '%d+') do holdSet[tonumber(n)] = true end
                ForkThread(function()
                    while not IsGameOver() do
                        WaitTicks(50)
                        local S = M.State
                        if S and S.phase == 'wave' and S.rsRound and not holdSet[S.rsRound] then
                            local best, bd
                            for _, e in ArmyBrains[2]:GetListOfUnits(categories.ALLUNITS, false) do
                                if not e.Dead then
                                    local p = e:GetPosition()
                                    local d = (p[1] - Rs.Dome.x) * (p[1] - Rs.Dome.x) + (p[3] - Rs.Dome.z) * (p[3] - Rs.Dome.z)
                                    if not bd or d < bd then best, bd = p, d end
                                end
                            end
                            if best then
                                local soldiers = {}
                                for _, u in brain:GetListOfUnits(categories.MOBILE - categories.COMMAND, false) do
                                    if not u.Dead and not u:IsUnitState('Attached') then table.insert(soldiers, u) end
                                end
                                if soldiers[1] then IssueAggressiveMove(soldiers, { best[1], best[2], best[3] }) end
                            end
                        end
                    end
                end)
            end
            ForkThread(function()
                local last, lastWall = GetGameTick(), GetSystemTimeSecondsOnlyForProfileUse()
                while not IsGameOver() do
                    WaitTicks(100)
                    local S = M.State
                    local now = GetSystemTimeSecondsOnlyForProfileUse()
                    local ticks = GetGameTick() - last
                    LOG(string.format("RSURVPERF tick %d round %s phase %s alive %d units %d: %.2f ms a tick over the last %d ticks",
                        GetGameTick(), tostring(S and S.rsRound), tostring(S and S.phase), (S and S.alive) or 0, table.getn(brain:GetListOfUnits(categories.ALLUNITS, false)), (now - lastWall) * 1000 / ticks, ticks))
                    last, lastWall = GetGameTick(), now
                end
            end)
        elseif step == 'killacu' then
            local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
            if cdr then cdr:SetCanTakeDamage(true); cdr:Kill() end
            LOG("RSURVTEST the commander was killed at tick " .. GetGameTick())
        elseif step == 'outside' then
            local x, z = Rs.Dome.x, Rs.Dome.z
            local R = Rs.Dome.radius
            T.outside = {}
            for i = 1, 6 do
                local a = i * 0.9
                local d = R + 30
                local u = Make('uel0201', x + math.cos(a) * d, z + math.sin(a) * d)
                table.insert(T.outside, u)
            end
            LOG(string.format("RSURVTEST outside: 6 tanks made beyond the dome (radius %.1f, phase %s)", R, tostring(M.State and M.State.phase)))
        elseif step == 'count' then
            local out, inn, sum = 0, 0, 0
            for _, u in brain:GetListOfUnits(categories.MOBILE - categories.COMMAND, false) do
                if not u.Dead then
                    local p = u:GetPosition()
                    local d = math.sqrt((p[1] - Rs.Dome.x) * (p[1] - Rs.Dome.x) + (p[3] - Rs.Dome.z) * (p[3] - Rs.Dome.z))
                    if d > Rs.Dome.radius then out = out + 1; sum = sum + d else inn = inn + 1 end
                end
            end
            LOG(string.format("RSURVTEST count (%s): %d mobile units outside the dome (radius %.1f, on average %.1f from the centre), %d inside; phase %s", tostring(data.Label), out, Rs.Dome.radius, out > 0 and sum / out or 0, inn, tostring(M.State and M.State.phase)))
        elseif step == 'enemies' then
            local S = M.State
            local n, seen, near = 0, 0, 0
            local ab = ArmyBrains[2]
            for _, u in ab:GetListOfUnits(categories.ALLUNITS, false) do
                if not u.Dead then
                    n = n + 1
                    local p = u:GetPosition()
                    local d = math.sqrt((p[1] - Rs.Dome.x) * (p[1] - Rs.Dome.x) + (p[3] - Rs.Dome.z) * (p[3] - Rs.Dome.z))
                    local blip = u:GetBlip(1)
                    local s = false
                    if blip then
                        local ok, r = pcall(function() return blip:IsSeenNow(1) end)
                        s = ok and r
                    end
                    if d <= Rs.Dome.radius then
                        near = near + 1
                        if s then seen = seen + 1 end
                    end
                end
            end
            LOG(string.format("RSURVTEST enemies (%s): %d alive, %d inside the dome, %d of those seen now by the player (phase %s)", tostring(data.Label), n, near, seen, tostring(S and S.phase)))
        elseif step == 'probe' then
            -- an enemy unit made inside the dome (at 20 and at the edge less 6): does the player's army see it
            local ab = ArmyBrains[2]
            local list = {}
            for _, d in { 20, Rs.Dome.radius - 6 } do
                local x, z = Rs.Dome.x + d, Rs.Dome.z + 5
                local e = CreateUnitHPR('uel0201', ab.Name, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                table.insert(list, { e = e, d = d })
            end
            ForkThread(function()
                WaitSeconds(2)
                for _, l in list do
                    local blip = l.e:GetBlip(1)
                    local ok, r = pcall(function() return blip and blip:IsSeenNow(1) end)
                    LOG(string.format("RSURVTEST probe: an enemy tank %.0f from the centre (radius %.1f): seen now by the player: %s", l.d, Rs.Dome.radius, tostring(ok and r)))
                    l.e:Destroy()
                end
            end)
        elseif step == 'hold' then
            -- [surv-timer] the player feedback's exploit: some armed enemy units are left alone where nobody goes (not killed, not walking), so
            -- that the round can only end by the wave's timer. data.Count of the farthest ones are held; the first is moved to the map's far
            -- corner ("anywhere": the purge at the dome's closing must reach it too).
            local ab = ArmyBrains[2]
            local list = {}
            for _, u in ab:GetListOfUnits(categories.ALLUNITS, false) do
                if not u.Dead then
                    local armed = false
                    local bp = u:GetBlueprint()
                    if bp and bp.Weapon then
                        for _, w in bp.Weapon do
                            if w.WeaponCategory ~= 'Death' and w.Label ~= 'DeathWeapon' then armed = true end
                        end
                    end
                    if armed then
                        local p = u:GetPosition()
                        table.insert(list, { u = u, d = math.sqrt((p[1] - Rs.Dome.x) * (p[1] - Rs.Dome.x) + (p[3] - Rs.Dome.z) * (p[3] - Rs.Dome.z)) })
                    end
                end
            end
            table.sort(list, function(a, b) return a.d > b.d end)
            local n = math.min(data.Count or 1, table.getn(list))
            local S = M.State
            for i = 1, n do
                local u = list[i].u
                pcall(function() IssueClearCommands({ u }) end)
                pcall(function() u:SetSpeedMult(0) end)
                if i == 1 and S and S.rect and data.Corner then
                    local x, z = S.rect[1] + 25, S.rect[2] + 25
                    pcall(function() Warp(u, Vector(x, GetTerrainHeight(x, z), z)) end)
                end
            end
            T.held = n
            LOG(string.format("RSURVTEST hold: %d armed enemy units held where they stand (farthest %.0f from the dome's centre, %d armed alive), round %s", n, n > 0 and list[1].d or 0, table.getn(list), tostring(S and S.rsRound)))
        elseif step == 'smite' then
            -- [surv-timer] a player who clears the wave: every enemy unit is killed (the round must then end at once, long before the timer)
            local n = 0
            for _, u in ArmyBrains[2]:GetListOfUnits(categories.ALLUNITS, false) do
                if not u.Dead then u:Kill(); n = n + 1 end
            end
            LOG(string.format("RSURVTEST smite: %d enemy units killed at tick %d (round %s)", n, GetGameTick(), tostring(M.State and M.State.rsRound)))
        elseif step == 'control' then
            local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
            local radar = Make('ueb3101', Rs.Dome.x + 12, Rs.Dome.z + 12)
            ForkThread(function()
                WaitSeconds(2)
                LOG(string.format("RSURVTEST control: commander radar %s omni %s, radar tower radar %s", tostring(cdr:IsIntelEnabled('Radar')), tostring(cdr:IsIntelEnabled('Omni')), tostring(radar:IsIntelEnabled('Radar'))))
            end)
        elseif step == 'build' then
            -- what the commander may build now (ids given)
            local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
            local out = {}
            for _, id in data.Ids or {} do
                local can = false
                pcall(function() can = cdr:CanBuild(id) end)
                table.insert(out, id .. '=' .. tostring(can))
            end
            LOG("RSURVTEST can build: " .. table.concat(out, ' '))
        end
    end
end
