-- The sim's side of the restart check (builder bugs2, 2026-12-11; clean-room sim.md group F, F-sim-637). TEST ONLY:
-- work/bugs2/run_test.ps1 -SimTest fixes_restart_sim.lua appends it to a scratch copy of the fixes' SimCallbacks.lua.
-- The callback TestSalem (cheats only) puts Cybran destroyers (urs0201) in deep water near the player's commander and
-- sends each onto the nearest land on its way back toward the commander, so that it changes layer and transforms.
-- Shores are tried one after another, each from a different side, the gentlest first, until a destroyer reaches the
-- Land layer (up to 45 seconds a shore); every try is logged with the shore's slope. Sync.TestSalem is the layer of
-- the destroyer being tried, once a second ('Land' once one is ashore; 'none' when no shore worked).
do
    local DoCallbackBeforeSalem = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestSalem' or not CheatsEnabled() then
            return DoCallbackBeforeSalem(name, data, units)
        end
        ForkThread(function()
            local cdr = ArmyBrains[1]:GetListOfUnits(categories.COMMAND, false)[1]
            local o = cdr:GetPosition()
            local function depth(x, z) return GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) end
            -- the first deep water on each of 16 rays from the commander, and its shore toward the commander
            local shores = {}
            for k = 0, 15 do
                local a = k * math.pi / 8
                for r = 16, 400, 8 do
                    local x, z = o[1] + r * math.cos(a), o[3] + r * math.sin(a)
                    if depth(x, z) > 4 then
                        local dx, dz = -math.cos(a), -math.sin(a)
                        local lx, lz = x, z
                        for s = 1, r do
                            lx, lz = x + dx * s, z + dz * s
                            if depth(lx, lz) <= 0 then break end
                        end
                        -- the steepest rise per unit over the 20 past the waterline
                        local steep, h = 0, GetTerrainHeight(lx, lz)
                        for s = 1, 20 do
                            local h2 = GetTerrainHeight(lx + dx * s, lz + dz * s)
                            steep = math.max(steep, math.abs(h2 - h))
                            h = h2
                        end
                        table.insert(shores, { wx = x, wz = z, lx = lx + dx * 15, lz = lz + dz * 15, steep = steep,
                            r = r })
                        break
                    end
                end
            end
            table.sort(shores, function(p, q)
                if p.steep ~= q.steep then return p.steep < q.steep end
                return p.r < q.r
            end)
            if table.getn(shores) == 0 then
                LOG('TEST FAIL 637: deep water near the commander')
                Sync.TestSalem = 'none'
                return
            end
            for i, s in shores do
                if i > 4 then break end
                local salem = CreateUnitHPR('urs0201', 1, s.wx, GetSurfaceHeight(s.wx, s.wz), s.wz, 0, 0, 0)
                LOG(string.format('TEST note 637: try %d: a Salem made at (%.0f, %.0f), water %.1f deep; sent to (%.0f, ' ..
                    '%.0f), the shore rising at most %.2f a unit', i, s.wx, s.wz, depth(s.wx, s.wz), s.lx, s.lz, s.steep))
                WaitTicks(5)
                -- a Salem made on the water may start with its stay-in-water switch on (Reforged): off, so it walks
                if not salem.Dead and salem:GetScriptBit('RULEUTC_WeaponToggle') then
                    salem:SetScriptBit('RULEUTC_WeaponToggle', false)
                end
                IssueMove({ salem }, { s.lx, GetTerrainHeight(s.lx, s.lz), s.lz })
                local last
                for t = 1, 45 do
                    if salem.Dead then break end
                    local layer = salem:GetCurrentLayer()
                    if layer ~= last then
                        LOG('TEST note 637: try ' .. i .. ': the Salem is on the ' .. tostring(layer) .. ' layer at tick ' ..
                            GetGameTick())
                        last = layer
                    end
                    Sync.TestSalem = layer
                    if layer == 'Land' then break end
                    WaitSeconds(1)
                end
                if last == 'Land' then
                    while not salem.Dead do
                        Sync.TestSalem = salem:GetCurrentLayer()
                        WaitSeconds(1)
                    end
                    return
                end
                local p = salem:GetPosition()
                LOG(string.format('TEST note 637: try %d: still %s at (%.0f, %.0f) after 45 s', i, tostring(last), p[1],
                    p[3]))
                salem:Destroy()
            end
            Sync.TestSalem = 'none'
        end)
    end
end
