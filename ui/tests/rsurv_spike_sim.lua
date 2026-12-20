-- Reforged Survival, stage 1 (the spike), the sim's side. TEST ONLY: appended to the scratch copy of data/fixes-stock/hook/lua/SimCallbacks.lua
-- by the runner (-SimTest). The interface's side (rsurv_spike_run.lua) sends TestRSurv with a step; the game option ReforgedRSurvival is 'on'.
-- Steps: start (the dome comes up round the player's start), down, scouts (player scouts lit outside, enemy tanks in sight), move (the scouts
-- walk on), strays (units put outside by force are set back), closing (the countdown ring), close (units outside are destroyed), up (grown).
do
    local T = {}  -- (what the steps made)
    local DoCallbackBeforeRSurv = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestRSurv' or not CheatsEnabled() then
            return DoCallbackBeforeRSurv(name, data, units)
        end
        local Rs = import('/moho64ui/reforged/rsurv_sim.lua')
        local step = data and data.Step
        local brain = ArmyBrains[1]
        local sx, sz = Rs.Dome.x, Rs.Dome.z
        local function Make(id, army, x, z)
            local u = CreateUnitHPR(id, army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            return u
        end
        if step == 'start' then
            local x, z = brain:GetArmyStartPos()
            local R = data.R or 60
            Rs.Create(x, z, R, { 1 }, data.F or 1)
            Rs.Up()
            ForkThread(function()
                while not IsGameOver() do
                    WaitTicks(1)
                    if not T.frozen then Rs.Tick() end
                end
            end)
            local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
            LOG(string.format("RSURV start: dome at (%.1f, %.1f) radius %.1f; commander %s at (%.1f, %.1f); radar on commander %s omni %s", x, z, R, cdr and cdr:GetUnitId() or '?', cdr and cdr:GetPosition()[1] or 0, cdr and cdr:GetPosition()[3] or 0, tostring(cdr and cdr:IsIntelEnabled('Radar')), tostring(cdr and cdr:IsIntelEnabled('Omni'))))
            -- a radar built inside: it must have no radar
            local radar = Make('ueb3101', 1, x + 12, z + 12)
            T.radar = radar
            ForkThread(function()
                WaitSeconds(2)
                LOG("RSURV radar tower: radar on " .. tostring(radar:IsIntelEnabled('Radar')) .. " (must be false), vision radius " .. tostring(radar:GetIntelRadius('Vision')))
            end)
        elseif step == 'control' then
            -- no dome at all (the control game: the mode off, or the game without the option): a radar tower and the commander's own radar and omni
            local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
            local x, z = brain:GetArmyStartPos()
            local radar = Make('ueb3101', 1, x + 12, z + 12)
            ForkThread(function()
                WaitSeconds(2)
                LOG(string.format("RSURV control: option ReforgedRSurvival = %s; commander radar %s omni %s; radar tower radar %s (the tower's radar must be ON here), vision %s", tostring(ScenarioInfo.Options.ReforgedRSurvival), tostring(cdr:IsIntelEnabled('Radar')), tostring(cdr:IsIntelEnabled('Omni')), tostring(radar:IsIntelEnabled('Radar')), tostring(radar:GetIntelRadius('Vision'))))
            end)
        elseif step == 'freeze' then
            T.frozen = true   -- (the dome's republishing stops: the pictures of the look checks keep the console's state they were given)
        elseif step == 'up' then
            Rs.Up()
        elseif step == 'down' then
            Rs.Down()
            Rs.SetNext(Rs.Dome.radius * 1.5)
            LOG("RSURV down: dome up " .. tostring(Rs.Dome.up) .. ", next outline " .. Rs.Dome.nextRadius)
        elseif step == 'scouts' then
            T.scouts = {}
            T.enemies = {}
            T.tanks = {}
            T.fat = Make('uel0401', 1, sx + Rs.Dome.radius + 30, sz)
            table.insert(T.tanks, T.fat)
            for i = 0, 5 do
                local a = i * 1.0472 + 0.5
                local d = Rs.Dome.radius + 22
                local t = Make('uel0201', 1, sx + math.cos(a) * d, sz + math.sin(a) * d)
                table.insert(T.tanks, t)
            end
            local R = Rs.Dome.radius
            for i = 0, 2 do
                local a = i * 2.0944 + 0.5
                local d = R + 45 + i * 10
                local sxx, szz = sx + math.cos(a) * d, sz + math.sin(a) * d
                local s = Make('uea0101', 1, sxx, szz)
                table.insert(T.scouts, s)
                local e1 = Make('uel0201', 2, sxx + 14, szz + 6)
                local e2 = Make('uel0201', 2, sxx + 9, szz - 12)
                table.insert(T.enemies, e1)
                table.insert(T.enemies, e2)
                LOG(string.format("RSURV scout %d at (%.1f, %.1f) dist %.1f", i + 1, sxx, szz, d))
            end
        elseif step == 'move' then
            -- each scout flies 150 units on along a line tangent to the dome: its old place must go black again
            for i, s in T.scouts do
                if not s:BeenDestroyed() then
                    local p = s:GetPosition()
                    local dx, dz = p[1] - sx, p[3] - sz
                    local len = math.sqrt(dx * dx + dz * dz)
                    local tx, tz = -dz / len, dx / len
                    IssueMove({ s }, Vector(p[1] + tx * 150, p[2], p[3] + tz * 150))
                end
            end
        elseif step == 'strays' then
            -- the dome is up: an engineer put outside by force is set back inside; an order outside is refused (script) or cut (the player's)
            local e = Make('uel0105', 1, sx + 10, sz + 10)
            T.engineer = e
            Warp(e, Vector(sx + Rs.Dome.radius + 20, GetTerrainHeight(sx + Rs.Dome.radius + 20, sz), sz))
            ForkThread(function()
                WaitSeconds(2)
                local p = e:GetPosition()
                local d = math.sqrt((p[1] - sx) * (p[1] - sx) + (p[3] - sz) * (p[3] - sz))
                LOG(string.format("RSURV stray engineer after 2 s: %.1f from the centre (radius %.1f): %s", d, Rs.Dome.radius, d <= Rs.Dome.radius and "set back inside" or "STILL OUTSIDE"))
            end)
            -- a script's move to a place outside: refused by the engine
            local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
            local before = table.getn(cdr:GetCommandQueue())
            IssueMove({ cdr }, Vector(sx + Rs.Dome.radius + 40, GetTerrainHeight(sx + Rs.Dome.radius + 40, sz), sz))
            LOG(string.format("RSURV script move outside the dome: commander queue %d -> %d (refused when equal)", before, table.getn(cdr:GetCommandQueue())))
        elseif step == 'queue' then
            -- the player's click: where does the commander's queue point
            local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
            local q = cdr:GetCommandQueue()
            local first = q[1]
            if first then
                local keys = {}
                for k, v in first do table.insert(keys, tostring(k) .. '=' .. tostring(v)) end
                local pos = first.position
                if pos then
                    local d = math.sqrt((pos[1] - sx) * (pos[1] - sx) + (pos[3] - sz) * (pos[3] - sz))
                    LOG(string.format("RSURV commander's order (%s): to (%.1f, %.1f), %.1f from the centre (radius %.1f)", data.Label or '', pos[1], pos[3], d, Rs.Dome.radius))
                else
                    LOG("RSURV commander's order (" .. (data.Label or '') .. "): " .. table.concat(keys, ' '))
                end
            else
                LOG("RSURV commander's order (" .. (data.Label or '') .. "): the queue is empty")
            end
        elseif step == 'stop' then
            local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
            IssueClearCommands({ cdr })
        elseif step == 'closing' then
            Rs.SetClosing(true)
            LOG("RSURV closing: ring red")
        elseif step == 'close' then
            Rs.SetClosing(false)
            local before = {}
            for i, s in T.scouts do
                if not s:BeenDestroyed() then
                    local p = s:GetPosition()
                    LOG(string.format("RSURV scout %d now at (%.1f, %.1f), %.1f from the centre", i, p[1], p[3], math.sqrt((p[1] - sx) * (p[1] - sx) + (p[3] - sz) * (p[3] - sz))))
                end
            end
            local killed, kept = Rs.Close()
            LOG(string.format("RSURV close: %d destroyed, %d kept inside", killed, kept))
            Rs.SetRadius(Rs.Dome.radius * 1.5)
            Rs.Up()
            ForkThread(function()
                WaitSeconds(3)
                local alive = 0
                for _, s in T.scouts do if not s:BeenDestroyed() and not s.Dead then alive = alive + 1 end end
                for _, s in T.tanks do if not s:BeenDestroyed() and not s.Dead then alive = alive + 1 end end
                local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
                LOG(string.format("RSURV after close: scouts alive %d (must be 0), commander alive %s, dome radius now %.1f up %s", alive, tostring(cdr ~= nil and not cdr.Dead), Rs.Dome.radius, tostring(Rs.Dome.up)))
            end)
        elseif step == 'killenemies' then
            for _, e in T.enemies or {} do if not e:BeenDestroyed() then e:Destroy() end end
        end
    end
end
