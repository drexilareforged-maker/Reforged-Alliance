-- (TODO 228) Survival's squads are sent off facing the way they go. Eight gunships and eight ships in turn are given to the squads'
-- own code (survival_squads.lua: Step -> GiveOrders -> Formed) with a target south, east, west, north and north-east of them; when
-- they have come to rest, none may be turned away from the way it came (over 60 degrees). With a fixed heading 0 most of them are,
-- on every way but south. (Open water: nothing there bends the way or stops a unit.)
Callbacks.SurvivalHeading = function(data)
    local fails = 0
    local function Check(name, ok, got) if not ok then fails = fails + 1 end LOG("TEST " .. (ok and "ok  " or "FAIL") .. " " .. name .. ": " .. tostring(got)) end
    local Squads = import('/moho64ui/reforged/survival_squads.lua')
    local FIELD, HALF = 150, 55
    -- the middle of the deepest open water, FIELD wide
    local function Water()
        local r = ScenarioInfo.MapData.PlayableRect or { 0, 0, ScenarioInfo.size[1], ScenarioInfo.size[2] }
        local depth, wx, wz = 0, nil, nil
        for x = r[1] + 5, r[3] - FIELD - 5, 16 do for z = r[2] + 5, r[4] - FIELD - 5, 16 do
            local least = 1e9
            for i = 0, FIELD, 10 do for k = 0, FIELD, 10 do
                least = math.min(least, GetSurfaceHeight(x + i, z + k) - GetTerrainHeight(x + i, z + k))
            end end
            if least > depth then depth, wx, wz = least, x + FIELD / 2, z + FIELD / 2 end
        end end
        return wx, wz
    end
    local function Run(name, class, ids, gap, wx, wz, way)
        local dx, dz = way[2], way[3]
        local units = {}
        for i, id in ids do
            local x = wx - dx * HALF + (math.mod(i - 1, 4) - 1.5) * gap
            local z = wz - dz * HALF + (math.floor((i - 1) / 4) - 0.5) * gap
            local u = CreateUnitHPR(id, 1, x, GetSurfaceHeight(x, z), z, 0, math.atan2(dx, dz), 0)
            u.SvRole = 'core'
            table.insert(units, u)
        end
        WaitTicks(5)
        local x, z = wx + dx * HALF, wz + dz * HALF
        local target = { pos = { x, GetSurfaceHeight(x, z), z }, layer = 'Water', key = 'test', point = true }
        local S = { squads = {}, targets = {}, bays = {}, bad = {}, armies = { ArmyBrains[1] }, players = {}, playerCentre = { x, z },
            rect = { 0, 0, ScenarioInfo.size[1], ScenarioInfo.size[2] }, kites = 0, fallbacks = 0, focus = 0, refund = 0, recycled = 0,
            gaveUp = 0, note = function(s) LOG("TEST note: " .. s) end }
        S.squads[1] = { id = 1, class = class, units = units, left = 0, seen = {}, canHit = {}, fixed = target }
        Squads.Step(S)
        local function Middle()
            local mx, mz = 0, 0
            for _, u in units do local p = u:GetPosition() mx = mx + p[1] mz = mz + p[3] end
            return mx / table.getn(units), mz / table.getn(units)
        end
        local sx, sz = Middle()
        local t, idle = 0, false
        while t < 1200 and not idle do
            WaitTicks(20) t = t + 20
            idle = true
            for _, u in units do if not u:IsIdleState() then idle = false break end end
        end
        local mx, mz = Middle()
        local went = (mx - sx) * dx + (mz - sz) * dz
        local turned = 0
        for _, u in units do
            local h = u:GetHeading()
            if math.sin(h) * dx + math.cos(h) * dz < 0.5 then turned = turned + 1 end
        end
        Check(name .. ' ' .. way[1], idle and went > HALF and turned == 0,
            string.format("%d of %d turned away, %d of %d units gone, %s after %d s", turned, table.getn(units), went, HALF * 2, idle and "at rest" or "NOT at rest", t / 10))
        for _, u in units do u:Destroy() end
        WaitTicks(5)
    end
    ForkThread(function()
        local wx, wz = Water()
        Check('a field of open water', wx ~= nil, tostring(wx) .. ", " .. tostring(wz))
        for _, way in wx and { { 'south', 0, 1 }, { 'east', 1, 0 }, { 'west', -1, 0 }, { 'north', 0, -1 }, { 'north-east', 0.7071, -0.7071 } } or {} do
            Run('gunships', 'air', { 'uea0203', 'uea0203', 'uea0203', 'uea0203', 'uea0203', 'uea0203', 'uea0203', 'uea0203' }, 5, wx, wz, way)
            Run('ships', 'navy', { 'ues0201', 'ues0201', 'ues0202', 'ues0202', 'ues0103', 'ues0103', 'ues0103', 'ues0103' }, 10, wx, wz, way)
        end
        LOG("TEST done: " .. fails .. " failed")
    end)
end
