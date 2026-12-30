-- (ours, 2026-12-29; TODO 278) test callback Take278: an engineer of army 1 takes units of army 2 that stand, circle, or walk away.
-- Judged: once begun, the target loses health in EVERY beat, moving or not, until it is gone or out of reach. The engineer never follows.
-- It begins when the build arm is ready: a Seraphim T1 engineer's opens for 1.7 s (no AnimationBuildRate in its blueprint; the UEF one has 5),
-- so it takes next to nothing from a unit that walks off. The original's own data, the same in both modes.
local failed = 0
local function Check(ok, text) if not ok then failed = failed + 1 end LOG((ok and 'TEST ok   ' or 'TEST FAIL ') .. text) end
local function Make(bp, army, x, z) return CreateUnitHPR(bp, army, x, GetSurfaceHeight(x, z), z, 0, 0, 0) end
Callbacks.Take278 = function()
    ForkThread(function()
        local x, z = GetArmyBrain(1):GetArmyStartPos()
        local mx, mz = GetMapSize()
        local dx, dz = x < mx / 2 and 1 or -1, z < mz / 2 and 1 or -1
        local b2 = GetArmyBrain(2)
        ForkThread(function() while true do for a = 1, 2 do GetArmyBrain(a):GiveResource('MASS', 5000) GetArmyBrain(a):GiveResource('ENERGY', 100000) end WaitTicks(1) end end)
        local left = 0
        -- way: 'stand', 'circle' (radius r about the engineer), 'away' (straight on from r at speed s)
        -- want: 'taken' (to the end), 'some' (begun, then out of reach), 'none' (out of reach when the engineer arrives), 'begun' (not done in 300 beats)
        -- early, late: the beats in which the first health may go
        local function Case(want, early, late, name, i, bp, way, r, s, capture, who, click)
            left = left + 1
            local cx, cz = x + dx * (30 + 30 * math.mod(i, 6)), z + dz * (20 + 30 * math.floor(i / 6))
            local e, t = Make(who or 'uel0105', 1, cx, cz), Make(bp, 2, cx + dx * r, cz)
            t:SetFireState(1) b2:AssignUnitsToPlatoon(b2:MakePlatoon('', ''), { t }, 'Support', 'none')
            t:SetSpeedMult(s)
            if way == 'circle' then
                for lap = 1, 12 do for k = 1, 8 do local a = k * 0.785 IssueMove({ t }, { cx + dx * r * math.cos(a), 0, cz + r * math.sin(a) }) end end
            elseif way == 'away' then IssueMove({ t }, { cx + dx * 120, 0, cz }) end
            WaitTicks(5)
            local t0, h0, p0 = GetGameTick(), t:GetHealth(), t:GetPosition()
            p0 = { p0[1], p0[2], p0[3] }
            if click then Sync.Take278 = { e = e:GetEntityId(), t = t:GetEntityId() } elseif capture then IssueCapture({ e }, t) else IssueReclaim({ e }, t) end
            ForkThread(function()
                local given, first, moved, hits, ended, last, far, lastp, work = false, nil, 0, 0, nil, h0, 0, p0, 0
                for n = 1, 300 do
                    WaitTicks(1)
                    if t:BeenDestroyed() or t:IsDead() or t:GetArmy() ~= 2 then ended = 'TAKEN' break end
                    local p, q, h = t:GetPosition(), e:GetPosition(), t:GetHealth()
                    local go = VDist2(p[1], p[3], lastp[1], lastp[3]) > 0.003
                    lastp = { p[1], p[2], p[3] }
                    local w = capture and e:GetWorkProgress() or 0
                    if h < last or w > work then hits = hits + 1 first = first or GetGameTick() - t0 if go then moved = moved + 1 end end
                    last = h work = w
                    far = VDist2(p[1], p[3], q[1], q[3])
                    if table.getn(e:GetCommandQueue()) > 0 then given = true elseif given or n > 100 then ended = 'order over' break end
                end
                LOG('TEST note: ' .. name .. ': ' .. tostring(ended or 'still at it') .. ' after ' .. GetGameTick() - t0 .. ' beats, first taken in beat ' .. tostring(first) .. ', taken in ' .. hits .. ' beats, ' .. moved .. ' of them with the target moving; health ' .. last .. ' of ' .. h0 .. ', distance at the end ' .. string.format('%.1f', far))
                local beats = GetGameTick() - t0
                if want == 'none' then Check(ended == 'order over' and hits == 0, name .. ': nothing taken, the order ends')
                else
                    Check(ended == ({ taken = 'TAKEN', some = 'order over' })[want], name .. ': ends as expected (' .. want .. ')')
                    Check(first and first >= early and first <= late, name .. ': begins in beat ' .. early .. ' to ' .. late)
                    Check(first and hits >= beats - first - 1, name .. ': then taken in every beat')
                    if way ~= 'stand' and s >= 0.6 then Check(hits > 0 and moved >= hits * 0.8, name .. ': the target was moving meanwhile') end
                end
                if not e:BeenDestroyed() then e:Destroy() end if not t:BeenDestroyed() then t:Destroy() end
                left = left - 1
            end)
        end
        LOG('TEST note: an engineer reaches 5 + 1 + 1 cells')
        Case('taken', 5, 12, 'reclaim, engineer stands', 0, 'uel0105', 'stand', 4, 1)
        Case('taken', 5, 12, 'reclaim, engineer circles in reach', 1, 'uel0105', 'circle', 4, 1)
        Case('taken', 5, 12, 'reclaim, tank circles in reach', 2, 'uel0201', 'circle', 4, 0.6)
        Case('taken', 5, 12, 'reclaim, engineer walks away slowly', 3, 'uel0105', 'away', 3, 0.3)
        Case('some', 5, 12, 'reclaim, engineer walks away', 4, 'uel0105', 'away', 3, 1)
        Case('taken', 40, 120, 'reclaim, engineer walks away from out of reach, slowly', 5, 'uel0105', 'away', 15, 0.4)
        Case('none', 0, 0, 'reclaim, engineer walks away from out of reach', 6, 'uel0105', 'away', 15, 1)
        Case('taken', 1, 4, 'capture, engineer circles in reach', 7, 'uel0105', 'circle', 4, 1, true)
        Case('taken', 1, 4, 'capture, engineer walks away slowly', 8, 'uel0105', 'away', 3, 0.3, true)
        Case('begun', 40, 120, 'capture, engineer walks away from out of reach, slowly', 9, 'uel0105', 'away', 15, 0.4, true)
        Case('taken', 1, 4, 'reclaim by an Aeon engineer, engineer circles in reach', 10, 'uel0105', 'circle', 4, 1, false, 'ual0105')
        Case('taken', 1, 4, 'reclaim by a Cybran engineer, engineer circles in reach', 11, 'uel0105', 'circle', 4, 1, false, 'url0105')
        Case('taken', 17, 25, 'reclaim by a Seraphim engineer, engineer circles in reach', 12, 'uel0105', 'circle', 4, 1, false, 'xsl0105')
        Case('taken', 1, 8, 'reclaim by a commander, engineer circles in reach', 13, 'uel0105', 'circle', 6, 1, false, 'uel0001')
        Case('taken', 1, 60, 'reclaim ordered with the mouse, engineer circles in reach', 14, 'uel0105', 'circle', 4, 1, false, 'ual0105', true)
        Case('some', 17, 25, 'reclaim by a Seraphim engineer, engineer walks away', 15, 'uel0105', 'away', 3, 1, false, 'xsl0105')
        Case('some', 1, 4, 'reclaim by an Aeon engineer, engineer walks away', 16, 'uel0105', 'away', 3, 1, false, 'ual0105')
        while left > 0 do WaitTicks(5) end
        -- a building under construction, its builder still at it, then alone
        local cx, cz = x + dx * 60, z + dz * 40
        local b, e = Make('uel0105', 2, cx, cz), Make('uel0105', 1, cx + dx * 6, cz)
        b2:AssignUnitsToPlatoon(b2:MakePlatoon('', ''), { b }, 'Support', 'none')
        IssueBuildMobile({ b }, { cx + dx * 3, GetSurfaceHeight(cx + dx * 3, cz), cz }, 'ueb0101', {})
        local s for n = 1, 100 do WaitTicks(1) s = b:GetUnitBeingBuilt() or b.UnitBeingBuilt if s and s:GetFractionComplete() > 0.1 then break end end
        if s then
            local f = s:GetFractionComplete() IssueReclaim({ e }, s) WaitTicks(40)
            local g = s:BeenDestroyed() and 0 or s:GetFractionComplete()
            IssueClearCommands({ b }) WaitTicks(60)
            LOG('TEST note: reclaim of a building under construction: ' .. f .. ' at the order, 4 s later ' .. g .. ' with its builder at work, 6 s after the builder left ' .. (s:BeenDestroyed() and 'gone' or s:GetFractionComplete()))
            -- Vanilla: the original's NoReclaim mark keeps a site safe while its builder works
            if ScenarioInfo.Options.ReforgedMode == 'vanilla' then Check(g > f, 'a site whose builder works goes on being built (Vanilla)')
            else Check(g < f, 'a site is taken down though its builder works (Reforged)') end
        else Check(false, 'a building was begun') end
        LOG('TEST done: ' .. failed .. ' failed') Sync.Take278Done = true
    end)
end
