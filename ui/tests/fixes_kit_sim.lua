-- The sim's test kit for the fixes of the original game's bugs (builder bugs2, 2026-12-11; clean-room sim.md group F).
-- TEST ONLY: work/bugs2/run_test.ps1 -SimTest fixes_kit_sim.lua,<area files> appends it, then the areas' files, to a
-- scratch copy of data/fixes-stock/hook/lua/SimCallbacks.lua (no build has it). ui/tests/fixes_run.lua sends the
-- callback TestFixes (cheats only); every area file registers its checks in FixTests[<name>] as function(T) ... end,
-- run one after another in name order in one thread. Sync.TestFixes names the phase reached; 'done' at the end.
FixTests = {}
do
    local DoCallbackBeforeFixTests = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestFixes' or not CheatsEnabled() then
            return DoCallbackBeforeFixTests(name, data, units)
        end
        ForkThread(function()
            local T = { failed = 0, army = 1, enemy = 2 }
            T.reforged = rawget(_G, '__reforged_rules') == true
            function T.check(what, got, want)
                if got == want then
                    LOG('TEST ok   ' .. what)
                else
                    T.failed = T.failed + 1
                    LOG('TEST FAIL ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want))
                end
            end
            function T.note(text) LOG('TEST note ' .. text) end
            function T.phase(p)
                Sync.TestFixes = p
                LOG('TEST phase ' .. p)
            end
            local cdr = ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]
            T.origin = cdr:GetPosition()
            -- a unit made at (dx, dz) from the player's commander, for `who` (default the player)
            function T.spawn(bp, dx, dz, who)
                local x, z = T.origin[1] + dx, T.origin[3] + dz
                return CreateUnitHPR(bp, who or T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            end
            function T.gone(u) return not u or u.Dead or u:BeenDestroyed() end
            function T.waitFor(f, seconds)
                for i = 1, seconds * 10 do
                    if f() then return true end
                    WaitTicks(1)
                end
                return f() and true or false
            end
            -- deep water near the commander (more than `deep` below the surface), and the nearest land on the way
            -- back toward the commander: wx, wz, lx, lz (nil when there is none within 400)
            function T.water(deep)
                local o = T.origin
                local function depth(x, z) return GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) end
                for r = 16, 400, 8 do
                    for k = 0, 31 do
                        local a = k * math.pi / 16
                        local x, z = o[1] + r * math.cos(a), o[3] + r * math.sin(a)
                        if depth(x, z) > (deep or 4) then
                            local dx, dz = (o[1] - x) / r, (o[3] - z) / r
                            local lx, lz = x, z
                            for s = 1, r do
                                lx, lz = x + dx * s, z + dz * s
                                if depth(lx, lz) <= 0 then break end
                            end
                            return x, z, lx, lz
                        end
                    end
                end
            end
            -- a unit made at a world place, for `who` (default the player); on the water's surface when there is water
            function T.spawnAt(bp, x, z, who)
                return CreateUnitHPR(bp, who or T.army, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
            end
            function T.clear(list)
                for _, u in list or {} do
                    if u and not T.gone(u) then u:Destroy() end
                end
            end
            local names = {}
            for n in FixTests do table.insert(names, n) end
            table.sort(names)
            for _, n in names do
                T.phase(n)
                FixTests[n](T)
            end
            T.phase('done')
            LOG('TEST sim done: ' .. T.failed .. ' failed')
        end)
    end
end
