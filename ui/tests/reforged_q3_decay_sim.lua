-- Unfinished light defences decay quickly (builder fact, 2026-12-11; clean-room F-sim-308). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua. A point defence left at about 2 % goes far sooner than a power generator left at
-- 2 %; the health the decay took comes back when the build goes on; one left above the threshold keeps its health.
do
    local function Alive(u) return u and not u:BeenDestroyed() and not u.Dead end

    local rich = 0
    local function Rich(T, on)
        rich = rich + 1
        if not on then return end
        local mine = rich
        local brain = ArmyBrains[T.army]
        brain:GiveStorage('ENERGY', 20000)
        brain:GiveStorage('MASS', 5000)
        ForkThread(function()
            while rich == mine do
                brain:GiveResource('ENERGY', 20000)
                brain:GiveResource('MASS', 5000)
                WaitTicks(1)
            end
        end)
    end

    -- engineer e starts `id` at place p and stops at `frac` or more; the unfinished unit
    local function StartTo(T, e, p, id, frac)
        IssueBuildMobile({ e }, p, id, {})
        local u = nil
        T.waitFor(function()
            local f = Alive(e) and e:GetFocusUnit()
            if f and f:GetUnitId() == id and f:GetFractionComplete() >= frac then u = f end
            return u ~= nil
        end, 30)
        IssueClearCommands({ e })
        WaitTicks(2)
        return u
    end

    Q3Tests['decay 1 light defences'] = function(T)
        Rich(T, true)
        local e1 = T.spawn('uel0105', 50, 10)
        local e2 = T.spawn('uel0105', 50, -10)
        local pd = StartTo(T, e1, T.pos(56, 14), 'ueb2101', 0.02)
        local pg = StartTo(T, e2, T.pos(56, -14), 'ueb1101', 0.02)
        T.check('a point defence and a power generator left unfinished', pd ~= nil and pg ~= nil, true)
        if not (pd and pg) then
            T.clear({ e1, e2, pd, pg })
            Rich(T, false)
            return
        end
        T.note(string.format('left at: point defence %.3f (health %.1f), generator %.3f (health %.1f)', pd:GetFractionComplete(),
            pd:GetHealth(), pg:GetFractionComplete(), pg:GetHealth()))
        local tp, tg = nil, nil
        for t = 1, 900 do
            WaitTicks(1)
            if not tp and not Alive(pd) then tp = t end
            if not tg and not Alive(pg) then tg = t end
            if tp and tg then break end
        end
        T.note(string.format('gone after: the point defence %s ticks, the generator %s ticks', tostring(tp), tostring(tg)))
        if T.reforged then
            T.check('the point defence left at 2 % goes, within 10 s', tp ~= nil and tp <= 100, true)
            T.check('the point defence goes far sooner than the generator (under half its time)', tp ~= nil and (tg == nil or tp * 2 < tg), true)
        else
            T.check('Vanilla: the point defence left at 2 % does not go sooner than the generator (the original)',
                tp == nil or (tg ~= nil and tp >= tg), true)
        end
        T.clear({ pd, pg })
        -- the health taken comes back when the build goes on
        local pd2 = StartTo(T, e1, T.pos(60, 30), 'ueb2101', 0.02)
        if pd2 then
            local before = pd2:GetHealth()
            local f0 = pd2:GetFractionComplete()
            WaitSeconds(2)
            local low = pd2:GetHealth()
            IssueRepair({ e1 }, pd2)
            local grew = T.waitFor(function() return not Alive(pd2) or pd2:GetFractionComplete() > f0 + 0.001 end, 10)
            WaitTicks(2)
            local after = Alive(pd2) and pd2:GetHealth() or 0
            T.note(string.format('resumed: health %.1f at the stop, %.1f after 2 s, %.1f once the build goes on (fraction %.3f)', before,
                low, after, Alive(pd2) and pd2:GetFractionComplete() or -1))
            if T.reforged then
                T.check('2 s left alone: it lost health', low < before - 0.5, true)
            end
            T.check('once the build goes on its health is at least what it had at the stop', grew and after >= before - 0.01, true)
            IssueClearCommands({ e1 })
            T.clear({ pd2 })
        end
        -- left above the threshold (15 / 250 = 6 %): left to the engine
        local pd3 = StartTo(T, e1, T.pos(60, -30), 'ueb2101', 0.1)
        if pd3 then
            local b3 = pd3:GetHealth()
            WaitSeconds(5)
            local a3 = Alive(pd3) and pd3:GetHealth() or 0
            T.note(string.format('left at %.3f: health %.1f, after 5 s %.1f', pd3:GetFractionComplete(), b3, a3))
            T.check('left above the threshold it keeps its health for 5 s', a3 >= b3 - 0.01, true)
            T.clear({ pd3 })
        end
        T.clear({ e1, e2 })
        Rich(T, false)
    end
end
