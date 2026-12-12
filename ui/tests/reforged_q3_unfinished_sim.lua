-- A factory killed while building (builder fact, 2026-12-11; clean-room F-sim-315). TEST ONLY, appended after
-- ui/tests/reforged_q3_kit_sim.lua. A land factory killed by an enemy unit at 80 % and at 40 % of a tank, a naval
-- factory at 80 % of a frigate: the unit let go and killed (a wreck when more than half built, the frigate's on the sea
-- floor), and the killer credited the unit's mass x its health share as veterancy.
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

    local function Wrecks(p, r, id)
        local out = {}
        for _, e in GetReclaimablesInRect(p[1] - r, p[3] - r, p[1] + r, p[3] + r) or {} do
            if IsProp(e) and not e:BeenDestroyed() and e.AssociatedBP and string.lower(e.AssociatedBP) == id then
                table.insert(out, e)
            end
        end
        return out
    end

    -- a naval factory's place near the player's start (nil when none is found)
    local function Sea(T)
        local o = T.origin
        local brain = ArmyBrains[T.army]
        local w, h = GetMapSize()
        for r = 40, 400, 10 do
            for a = 0, 23 do
                local x, z = o[1] + r * math.cos(a * math.pi / 12), o[3] + r * math.sin(a * math.pi / 12)
                if x > 20 and z > 20 and x < w - 20 and z < h - 20 and GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) > 5
                    and brain:CanBuildStructureAt('ueb0103', { x, GetSurfaceHeight(x, z), z }) then
                    return { x, GetSurfaceHeight(x, z), z }
                end
            end
        end
        return nil
    end

    -- factory f builds `id` to at least `frac`, then is paused; the unit (nil when none in time)
    local function BuildTo(f, id, frac)
        f:SetBuildRate(100)
        IssueBuildFactory({ f }, id, 1)
        local u = nil
        for i = 1, 900 do
            local b = f.UnitBeingBuilt
            if Alive(b) and b:GetFractionComplete() >= frac then
                u = b
                break
            end
            WaitTicks(1)
        end
        if u then f:SetPaused(true) end
        WaitTicks(2)
        return u
    end

    -- kills factory f with a fresh enemy unit `killer` (made far off), returns the unit's position, its expected credit
    -- and the credit the killer got
    local function KillWith(T, f, u, killerId)
        local k = T.spawn(killerId, 70, -70, T.enemy)
        local max = u:GetMaxHealth()
        local worth = (u:GetBlueprint().Economy.BuildCostMass or 0) * u:GetHealth() / max
        local up = u:GetPosition()
        up = { up[1], up[2], up[3] }
        local before = k.ReforgedVetMass or 0
        f:Kill(k, 'Normal', 0)
        local got = (k.ReforgedVetMass or 0) - before
        local width = k.ReforgedVetLevels and k.ReforgedVetLevels[1]
        if width and worth > width then worth = width end
        k:Destroy()
        return up, worth, got
    end

    Q3Tests['unfinished 1 land factory killed'] = function(T)
        Rich(T, true)
        for _, c in { { frac = 0.8, dx = 40, wreck = true }, { frac = 0.4, dx = 60, wreck = false } } do
            local f = T.spawn('ueb0101', c.dx, 40)
            WaitTicks(5)
            local u = BuildTo(f, 'uel0201', c.frac)
            T.check(string.format('a tank started and held at %.0f %%', c.frac * 100), u ~= nil, true)
            if u then
                local frac, hp, max = u:GetFractionComplete(), u:GetHealth(), u:GetMaxHealth()
                local up, worth, got = KillWith(T, f, u, 'url0202')
                T.note(string.format('tank at %.3f built, health %.1f of %.1f; credit %.2f (want %.2f)', frac,
                    hp, max, got, worth))
                WaitTicks(2)
                if T.reforged then
                    T.check(string.format('%.0f %%: the tank is killed, not removed', c.frac * 100), u.Dead == true, true)
                    T.near(string.format('%.0f %%: the killer is credited mass x health share', c.frac * 100), got, worth, 0.05)
                else
                    T.check(string.format('Vanilla %.0f %%: the tank is removed with its factory (the original)', c.frac * 100),
                        u:BeenDestroyed(), true)
                end
                WaitSeconds(3)
                local w = Wrecks(up, 5, 'uel0201')
                if T.reforged then
                    T.check(string.format('%.0f %%: a wreck is left: %s', c.frac * 100, tostring(c.wreck)), w[1] ~= nil, c.wreck)
                else
                    T.check(string.format('Vanilla %.0f %%: no wreck (the original)', c.frac * 100), w[1] == nil, true)
                end
                for _, e in w do e:Destroy() end
            end
            T.clear({ f })
        end
        Rich(T, false)
    end

    Q3Tests['unfinished 2 naval factory killed'] = function(T)
        local sea = Sea(T)
        if not sea then
            T.note('no deep water a naval factory may stand on near the player; the naval case is not run')
            return
        end
        Rich(T, true)
        local f = CreateUnitHPR('ueb0103', T.army, sea[1], sea[2], sea[3], 0, 0, 0)
        WaitTicks(5)
        local u = BuildTo(f, 'ues0103', 0.8)
        T.check('a frigate started and held at 80 %', u ~= nil, true)
        if u then
            local frac = u:GetFractionComplete()
            local up, worth, got = KillWith(T, f, u, 'urs0202')
            T.note(string.format('frigate at %.3f built at (%.1f, %.2f, %.1f); credit %.2f (want %.2f)', frac,
                up[1], up[2], up[3], got, worth))
            if T.reforged then
                T.near('the killer is credited the frigate\'s mass x health share', got, worth, 0.05)
            end
            local w = nil
            T.waitFor(function()
                w = Wrecks(up, 20, 'ues0103')[1]
                return w ~= nil
            end, 30)
            if T.reforged then
                T.check('a frigate wreck is left', w ~= nil, true)
                if w then
                    local p = w:GetPosition()
                    T.note(string.format('its wreck at (%.1f, %.2f, %.1f); sea floor %.2f, surface %.2f', p[1], p[2], p[3],
                        GetTerrainHeight(p[1], p[3]), GetSurfaceHeight(p[1], p[3])))
                    T.check('the frigate wreck lies on the sea floor, not the surface',
                        p[2] < GetSurfaceHeight(p[1], p[3]) - 2 and math.abs(p[2] - GetTerrainHeight(p[1], p[3])) < 2, true)
                end
            else
                T.check('Vanilla: no frigate wreck (the original)', w == nil, true)
            end
            if w then w:Destroy() end
        end
        T.clear({ f })
        Rich(T, false)
    end
end
