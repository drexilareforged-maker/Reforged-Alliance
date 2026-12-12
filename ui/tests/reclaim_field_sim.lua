

-- (TEST ONLY: work/ui3/checks/run_test_ui3.ps1 -SimTest reclaim_field_sim.lua joins this to a scratch copy of the
-- fixes' SimCallbacks.lua; no build has it.) [ui3] 2026-12-11, Q3-ui3: a field of wrecks for the reclaim label tests,
-- on dry ground clear of props (work/reclaim/test_callbacks.lua's TestWreckField takes the place it is given, which on
-- this map may be water, where no wreck stays). UI3WreckField { id, army, bp, x, z, rows, cols, step, away } looks for
-- the first place, in rings of 15 around x, z, where the field's whole rectangle (and 6 beyond) is dry, inside the map,
-- holds no prop and lies at least 60 from each of `away`'s points { x, z }; makes rows x cols units of `bp` for army
-- `army` there, `step` apart, killed after a moment (their wrecks); and tells the interface in Sync.UI3Field[id]:
-- { x, z (the field's middle), made (units made), rings (how far out it looked) }, or { none = true }.
do
    local DoCallbackBeforeField = DoCallback
    function DoCallback(name, data, units)
        if name == 'UI3WreckField' and CheatsEnabled() then
            local step = data.step or 2
            local w, d = (data.cols - 1) * step, (data.rows - 1) * step
            local size = ScenarioInfo.size or { 1024, 1024 }
            local function Fits(cx, cz)
                local x0, z0 = cx - w / 2, cz - d / 2
                if x0 < 12 or z0 < 12 or x0 + w > size[1] - 12 or z0 + d > size[2] - 12 then return false end
                for _, p in data.away or {} do
                    local dx, dz = cx - p[1], cz - p[2]
                    if dx * dx + dz * dz < 60 * 60 then return false end
                end
                for x = x0 - 6, x0 + w + 6, 3 do
                    for z = z0 - 6, z0 + d + 6, 3 do
                        if GetSurfaceHeight(x, z) > GetTerrainHeight(x, z) + 0.01 then return false end
                    end
                end
                local there = GetReclaimablesInRect(Rect(x0 - 6, z0 - 6, x0 + w + 6, z0 + d + 6))
                return not (there and table.getn(there) > 0)
            end
            local cx, cz, rings
            for ring = 0, 30 do
                local n = ring == 0 and 1 or ring * 6
                for k = 0, n - 1 do
                    local a = k * 2 * math.pi / n
                    local x, z = data.x + math.cos(a) * ring * 15, data.z + math.sin(a) * ring * 15
                    if Fits(x, z) then cx, cz, rings = x, z, ring break end
                end
                if cx then break end
            end
            Sync.UI3Field = Sync.UI3Field or {}
            if not cx then
                Sync.UI3Field[data.id] = { none = true }
                return
            end
            local made = 0
            for r = 0, data.rows - 1 do
                for c = 0, data.cols - 1 do
                    local x, z = cx - w / 2 + c * step, cz - d / 2 + r * step
                    local u = CreateUnitHPR(data.bp, data.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                    if u then
                        made = made + 1
                        ForkThread(function()
                            WaitTicks(5 + math.mod(r * 7 + c, 20))
                            if not u:BeenDestroyed() and not u.Dead then u:Kill(u, 'Normal', 0) end
                        end)
                    end
                end
            end
            Sync.UI3Field[data.id] = { x = cx, z = cz, made = made, rings = rings }
            return
        end
        return DoCallbackBeforeField(name, data, units)
    end
end
