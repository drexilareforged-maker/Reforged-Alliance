-- Check of F-sim-731 (builder bugs2, third shift, 2026-12-11; clean-room sim.md group F): a long move does not pull a
-- group into one file. TEST ONLY: appended after ui/tests/fixes_kit_sim.lua (run_test.ps1 -SimTest), on an open map
-- (-Map SCMP_007). 40 tanks in a block 8 wide are sent across the map, once with a plain Move and once with a formation
-- move; every second their spread across the line of travel is measured (its standard deviation, and the share of
-- tanks within 2 of the group's middle line). A column would bring the spread near 0 long before the goal.
FixTests['p2h_columns'] = function(T)
    local o = T.origin
    local sx, sz = ScenarioInfo.size[1], ScenarioInfo.size[2]
    local gx, gz = sx - o[1], sz - o[3]
    gx = math.max(30, math.min(sx - 30, gx))
    gz = math.max(30, math.min(sz - 30, gz))
    local dx, dz = gx - o[1], gz - o[3]
    local D = math.sqrt(dx * dx + dz * dz)
    local ux, uz = dx / D, dz / D       -- along the travel
    local px, pz = -uz, ux              -- across it
    local function block()
        local list = {}
        for i = 0, 7 do
            for j = 0, 4 do
                local a, b = (i - 3.5) * 3, 12 + j * 3
                local x, z = o[1] + px * a + ux * b, o[3] + pz * a + uz * b
                local t = CreateUnitHPR('uel0201', T.army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
                t:SetCanTakeDamage(false)
                table.insert(list, t)
            end
        end
        return list
    end
    local function measure(list)
        local ls, s, n = {}, 0, 0
        for _, t in list do
            if not T.gone(t) then
                local p = t:GetPosition()
                local rx, rz = p[1] - o[1], p[3] - o[3]
                table.insert(ls, rx * px + rz * pz)
                s = s + rx * ux + rz * uz
                n = n + 1
            end
        end
        if n == 0 then return 0, 0, 0 end
        local mean = 0
        for _, l in ls do mean = mean + l end
        mean = mean / n
        local var = 0
        for _, l in ls do var = var + (l - mean) * (l - mean) end
        table.sort(ls)
        local mid = ls[math.floor((n + 1) / 2)]
        local near = 0
        for _, l in ls do if math.abs(l - mid) <= 2 then near = near + 1 end end
        return s / n / D, math.sqrt(var / n), near / n
    end
    local function run(name, order)
        local list = block()
        WaitSeconds(1)
        local _, sd0 = measure(list)
        order(list)
        local marks, got, minsd = { 0.25, 0.5, 0.75 }, {}, 1e9
        for k = 1, 150 do
            WaitSeconds(1)
            local prog, sd, share = measure(list)
            if prog < 0.85 then minsd = math.min(minsd, sd) end
            for i, m in marks do
                if not got[i] and prog >= m then
                    got[i] = { prog = prog, sd = sd, share = share }
                    T.note(string.format('731: %s at %.0f %% of %.0f: spread across %.1f (start %.1f), %.0f %% of the tanks within 2 of the middle line',
                        name, 100 * prog, D, sd, sd0, 100 * share))
                end
            end
            if prog >= 0.95 then break end
        end
        T.clear(list)
        return sd0, got, minsd
    end
    local sd0, plain, minPlain = run('plain move', function(list) IssueMove(list, { gx, GetTerrainHeight(gx, gz), gz }) end)
    T.check('731: control: the plain move gets halfway', plain[2] ~= nil, true)
    -- (a plain Move sends every tank to the same goal, so the group narrows as a cone does: at a share p of the way a
    -- straight run to one point keeps (1 - p) of its width. Hidden shared waypoints would bring it to a file at once.)
    for i, m in plain do
        T.check(string.format('731: the plain move narrows no faster than a straight run to its goal (mark %d)', i),
            m.sd >= 0.7 * (1 - m.prog) * sd0, true)
    end
    local _, form, minForm = run('formation move', function(list)
        IssueFormMove(list, { gx, GetTerrainHeight(gx, gz), gz }, 'AttackFormation', 0)
    end)
    T.check('731: control: the formation move gets halfway', form[2] ~= nil, true)
    if form[2] then
        T.check('731: a long formation move keeps its width halfway', form[2].sd >= 0.5 * sd0, true)
        T.check('731: and is never squeezed into a column before the goal', minForm >= 0.3 * sd0, true)
    end
    T.note(string.format('731: the narrowest spread before 85 %% of the way: plain %.1f, formation %.1f (start %.1f)', minPlain, minForm, sd0))
end
