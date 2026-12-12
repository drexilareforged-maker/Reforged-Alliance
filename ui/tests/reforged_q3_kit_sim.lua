-- The sim's test kit for the Reforged engineering checks (builder fact, 2026-12-11; clean-room sim.md group D). TEST
-- ONLY: work/fact/tools/fact_tests.ps1 -SimTest reforged_q3_kit_sim.lua,<area files> appends it, then the areas'
-- files, to a scratch copy of data/fixes-stock/hook/lua/SimCallbacks.lua (no build has it). The interface's
-- ui/tests/reforged_q3.lua sends the callback TestQ3 (cheats only); every area file added registers its checks in
-- Q3Tests[<name>] as function(T) ... end, and they run one after another in name order, in one thread. Sync.TestQ3
-- names the phase reached; 'done' at the end. T holds the helpers below.
Q3Tests = {}
do
    local DoCallbackBeforeQ3 = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestQ3' or not CheatsEnabled() then
            return DoCallbackBeforeQ3(name, data, units)
        end
        ForkThread(function()
            local T = { failed = 0, army = 1, enemy = 3, ally = 2 }
            T.reforged = rawget(_G, '__reforged_rules') == true
            function T.check(what, got, want)
                if got == want then
                    LOG('TEST ok   ' .. what)
                else
                    T.failed = T.failed + 1
                    LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want))
                end
            end
            function T.near(what, got, want, tol)
                if type(got) == 'number' and math.abs(got - want) <= tol then
                    LOG(string.format('TEST ok   %s: %.3f (want %.3f)', what, got, want))
                else
                    T.failed = T.failed + 1
                    LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want) .. ' +- ' .. tostring(tol))
                end
            end
            function T.note(text) LOG('TEST note ' .. text) end
            function T.phase(p)
                Sync.TestQ3 = p
                LOG('TEST phase ' .. p)
            end
            local cdr = ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]
            T.origin = cdr:GetPosition()
            -- a unit made at (dx, dz) from the player's commander, for `who` (default the player)
            function T.spawn(bp, dx, dz, who, yaw)
                local x, z = T.origin[1] + dx, T.origin[3] + dz
                return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, yaw or 0, 0)
            end
            function T.pos(dx, dz)
                local x, z = T.origin[1] + dx, T.origin[3] + dz
                return { x, GetTerrainHeight(x, z), z }
            end
            function T.gone(u) return not u or u.Dead or u:BeenDestroyed() end
            -- waits up to `seconds` for f() to hold; true when it did
            function T.waitFor(f, seconds)
                for i = 1, seconds * 10 do
                    if f() then return true end
                    WaitTicks(1)
                end
                return f() and true or false
            end
            -- removes what a check made, so the next check starts clean
            function T.clear(list)
                for _, u in list or {} do
                    if u and not T.gone(u) then u:Destroy() end
                end
            end
            local names = {}
            for n in Q3Tests do table.insert(names, n) end
            table.sort(names)
            -- (no pcall: the checks wait, and a wait cannot yield through it; a check that stops with an error leaves
            -- no 'done' phase and no "TEST sim done" line, which the runner reports)
            for _, n in names do
                T.phase(n)
                Q3Tests[n](T)
            end
            T.phase('done')
            LOG('TEST sim done: ' .. T.failed .. ' failed')
        end)
    end
end
