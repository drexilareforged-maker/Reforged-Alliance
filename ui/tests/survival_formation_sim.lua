-- (TODO 228) Survival's squads on the march: the formation faces the way they go, so the tanks walk in front and the artillery behind.
-- Per squad and 3 s: the way = from the squad's middle to its target; `lead` = how far the front line's middle is ahead of the
-- artillery's along it (negative: the artillery walks in front). Only on the march (over 60 from the target and from any player unit).
-- (A coarse look at a real game: its limit also passed with the old fixed heading. survival_heading.lua is the test that guards the fix.)
Callbacks.SurvivalFormation = function(data)
    local fails = 0
    local function Check(name, ok, got) if not ok then fails = fails + 1 end LOG("TEST " .. (ok and "ok  " or "FAIL") .. " " .. name .. ": " .. tostring(got)) end
    local Sv = import('/moho64ui/reforged/survival_sim.lua')
    local o = ScenarioInfo.Options
    ArmyBrains[1]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
    Sv.Tuning.StartWave = tonumber(o.SurvivalStart) or 12
    local Front = { core = true, heavy = true, raider = true }
    local by = {}   -- per way (N, E, S, W): n, sum of lead, times the artillery led
    local function Middle(list)
        local x, z, n = 0, 0, 0
        for _, u in list do local p = u:GetPosition() x = x + p[1] z = z + p[3] n = n + 1 end
        return x / n, z / n
    end
    ForkThread(function()
        local stop = GetGameTick() + (tonumber(o.SurvivalTicks) or 6000)
        while GetGameTick() < stop do
            WaitTicks(30)
            local S = Sv.State
            for _, sq in S and S.squads or {} do
                if sq.class == 'land' and sq.target and sq.lastOrder and GetGameTick() - sq.lastOrder > 150 then
                    local front, arty = {}, {}
                    for _, u in sq.units do
                        if not u.Dead and not u:BeenDestroyed() and not u.SvKite and not u.SvFall and not u.SvFocus then
                            if u.SvRole == 'arty' or u.SvRole == 'lrarty' then table.insert(arty, u) elseif Front[u.SvRole] then table.insert(front, u) end
                        end
                    end
                    if front[2] and arty[2] then
                        local fx, fz = Middle(front) local ax, az = Middle(arty)
                        local dx, dz = sq.target.pos[1] - (fx + ax) / 2, sq.target.pos[3] - (fz + az) / 2
                        local d = math.sqrt(dx * dx + dz * dz)
                        if d > 60 then
                            local lead = ((fx - ax) * dx + (fz - az) * dz) / d
                            local way = math.abs(dx) > math.abs(dz) and (dx > 0 and 'east (+x)' or 'west (-x)') or (dz > 0 and 'south (+z)' or 'north (-z)')
                            local b = by[way] or { n = 0, sum = 0, bad = 0 } by[way] = b
                            b.n = b.n + 1 b.sum = b.sum + lead if lead < 0 then b.bad = b.bad + 1 end
                        end
                    end
                end
            end
        end
        for _, way in { 'south (+z)', 'east (+x)', 'west (-x)', 'north (-z)' } do
            local b = by[way]
            if b and b.n >= 10 then
                Check('marching ' .. way .. ', the front line leads', b.bad < b.n * 0.25, string.format("%d looks, front ahead by %.1f on average, artillery in front in %d", b.n, b.sum / b.n, b.bad))
            else LOG("TEST note: marching " .. way .. ": " .. (b and b.n or 0) .. " looks only") end
        end
        LOG("TEST done: " .. fails .. " failed")
    end)
end
