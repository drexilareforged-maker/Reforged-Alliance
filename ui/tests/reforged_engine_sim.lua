-- The sim's checks of the engine batch (builder engine, 2026-12-12; archive/faf-parity/engine-batch.md). TEST ONLY:
-- work/engine/tools/eng_tests.ps1 appends ui/tests/reforged_q3_kit_sim.lua and this file to a scratch copy of
-- data/fixes-stock/hook/lua/SimCallbacks.lua, and (Reforged) ui/tests/reforged_engine_rules.lua to its rules folder
-- (the props of the balance's REFORGEDBLOCKSBUILD get OBSTRUCTSBUILDING, as bal's rename will). The interface's side,
-- ui/tests/reforged_engine.lua, starts them and asks the cursor's placement test where Sync.EngineTest says.
do
    local function Heading(u)
        local q = u:GetOrientation()
        -- (x, y, z, w): the heading the engine's motion takes from it (sim/entities.cpp SetOrientation)
        return math.atan2(2 * (q[4] * q[2] + q[1] * q[3]), 1 - 2 * (q[2] * q[2] + q[1] * q[1]))
    end
    local function IsFn(f) return type(f) == 'function' or type(f) == 'cfunction' end
    local function HasCat(p, name)
        for _, c in p:GetBlueprint().Categories or {} do
            if c == name then return true end
        end
        return false
    end
    local function Caps0(p)
        local fp = p:GetBlueprint().Footprint
        return not (fp and fp.OccupancyCaps and fp.OccupancyCaps > 0)
    end

    -- E1: the placement test refuses a site with an OBSTRUCTSBUILDING prop on the footprint (Reforged)
    Q3Tests['engine 1 placement'] = function(T)
        local brain = ArmyBrains[T.army]
        local o = T.origin
        -- (for the interface's moho64ui_TerrainHeightAt: the sim's heights at a few places)
        local hs = {}
        for _, d in { { 0, 0 }, { 37.3, -21.7 }, { -55.5, 40.25 } } do
            local x, z = o[1] + d[1], o[3] + d[2]
            table.insert(hs, { x, z, GetTerrainHeight(x, z), GetSurfaceHeight(x, z) })
        end
        Sync.EngineHeights = hs
        local rock = nil
        for _, p in GetReclaimablesInRect(o[1] - 90, o[3] - 90, o[1] + 90, o[3] + 90) or {} do
            if IsProp(p) and not p:BeenDestroyed() and HasCat(p, 'OBSTRUCTSBUILDING') and Caps0(p) then
                local at = p:GetPosition()
                -- (a place clear of the commander and the test's other units)
                if math.abs(at[1] - o[1]) > 12 or math.abs(at[3] - o[3]) > 12 then rock = p break end
            end
        end
        if not rock then
            T.note('no prop with OBSTRUCTSBUILDING near the start' .. (T.reforged and '' or ' (Vanilla: the test rules are not loaded)'))
            if T.reforged then T.check('a prop with OBSTRUCTSBUILDING near the start', false, true) end
            return
        end
        local at = rock:GetPosition()
        local id = rock:GetBlueprint().BlueprintId
        local ok = brain:CanBuildStructureAt('ueb1101', { at[1], at[2], at[3] })
        T.note('prop ' .. tostring(id) .. ' at ' .. string.format('%.1f, %.1f', at[1], at[3]) .. ': a power generator may stand on it: ' .. tostring(ok))
        T.check('a power generator on a prop with OBSTRUCTSBUILDING is refused', ok, false)
        -- a step aside, off the prop's shape, the same test passes where the ground allows it
        local free = nil
        for _, d in { { 14, 0 }, { -14, 0 }, { 0, 14 }, { 0, -14 } } do
            local p = { at[1] + d[1], GetTerrainHeight(at[1] + d[1], at[3] + d[2]), at[3] + d[2] }
            if brain:CanBuildStructureAt('ueb1101', p) then free = p break end
        end
        T.note('a free spot 14 away: ' .. tostring(free ~= nil))
        Sync.EngineTest = { rock = { at[1], at[2], at[3] }, free = free }
        -- an engineer ordered onto it all the same (a script's order: the cursor would refuse it) clears the site by
        -- reclaim first, as the engine always did, then builds
        local e = T.spawn('uel0105', at[1] - o[1] + 6, at[3] - o[3])
        local reclaimed = false
        local was = rock.OnReclaimed
        rock.OnReclaimed = function(self, by)
            reclaimed = true
            if was then return was(self, by) end
        end
        IssueBuildMobile({ e }, { at[1], at[2], at[3] }, 'ueb1101', {})
        local started = nil
        T.waitFor(function()
            local f = not T.gone(e) and e:GetFocusUnit()
            if f and f:GetUnitId() == 'ueb1101' then started = f end
            return started ~= nil
        end, 40)
        T.note('an engineer ordered onto it: the prop ' .. (reclaimed and 'reclaimed' or (rock:BeenDestroyed() and 'gone' or 'still there'))
            .. ', construction started ' .. tostring(started ~= nil))
        T.check('an engineer ordered onto it reclaims the prop and builds', reclaimed and started ~= nil, true)
        WaitTicks(5)
        T.clear({ e, started })
    end

    -- E2: the army's build restrictions read from a script; a refused restricted build clears the builder's queues
    Q3Tests['engine 2 restrict'] = function(T)
        local brain = ArmyBrains[T.army]
        T.check('IsBuildRestricted exists', IsFn(rawget(_G, 'IsBuildRestricted')), true)
        if not IsFn(rawget(_G, 'IsBuildRestricted')) then return end
        T.check('nothing restricted at first', IsBuildRestricted(T.army, 'uel0201'), false)
        AddBuildRestriction(T.army, categories.uel0201 + categories.ueb2101)
        T.check('a restricted unit reads as restricted', IsBuildRestricted(T.army, 'uel0201'), true)
        T.check('any case of the id', IsBuildRestricted(T.army, 'UEL0201'), true)
        T.check('another unit reads as free', IsBuildRestricted(T.army, 'uel0105'), false)
        T.check('another army reads as free', IsBuildRestricted(T.enemy, 'uel0201'), false)
        T.check('an unknown id reads as free', IsBuildRestricted(T.army, 'nosuchunit'), false)
        brain:GiveResource('Mass', 2000)
        brain:GiveResource('Energy', 20000)
        -- a factory: a restricted tank first, then an engineer; a rally order in its second queue
        local f = T.spawn('ueb0101', -30, 40)
        WaitTicks(3)
        local p = f:GetPosition()
        IssueFactoryRallyPoint({ f }, { p[1] + 10, p[2], p[3] + 10 })
        IssueBuildFactory({ f }, 'uel0201', 1)
        IssueBuildFactory({ f }, 'uel0105', 1)
        local before = table.getn(f:GetCommandQueue() or {})
        local building = nil
        T.waitFor(function() building = f:GetFocusUnit() return building ~= nil end, 3)
        local after = table.getn(f:GetCommandQueue() or {})
        T.note('factory queue: ' .. before .. ' orders before, ' .. after .. ' after; building ' .. tostring(building and building:GetUnitId()))
        if T.reforged then
            T.check('Reforged: the factory queue is cleared when the restricted build is refused', after, 0)
            T.check('Reforged: nothing is built', building == nil, true)
        else
            T.check('Vanilla: the queue goes on past the refused build (the engineer)', after >= 1 and building ~= nil and building:GetUnitId() == 'uel0105', true)
        end
        -- an engineer: a script's IssueBuildMobile of a restricted structure makes no order at all (the engine's own
        -- test at the issue, both modes), so only the move behind it is queued and stays
        local e = T.spawn('uel0105', -20, 30)
        WaitTicks(2)
        local q = e:GetPosition()
        IssueBuildMobile({ e }, { q[1] + 6, q[2], q[3] }, 'ueb2101', {})
        IssueMove({ e }, { q[1] - 8, q[2], q[3] })
        WaitTicks(4)
        local left = table.getn(e:GetCommandQueue() or {})
        T.note('engineer queue after a script build of a restricted structure and a move: ' .. left)
        T.check('a script build order of a restricted structure is not queued; the move stays', left, 1)
        RemoveBuildRestriction(T.army, categories.uel0201 + categories.ueb2101)
        T.check('lifted again', IsBuildRestricted(T.army, 'uel0201'), false)
        WaitTicks(2)
        T.clear({ f, e, f:GetFocusUnit() })
    end

    -- E3: Unit:SetRotation(degrees): the heading, 0 facing +z (a roll-off spin as the factory scripts give it)
    Q3Tests['engine 3 rotation'] = function(T)
        local u = T.spawn('uel0105', -10, 20)
        WaitTicks(1)
        T.check('Unit:SetRotation exists', IsFn(u.SetRotation), true)
        if not IsFn(u.SetRotation) then T.clear({ u }) return end
        u:SetRotation(180)
        T.near('SetRotation(180): heading pi', math.abs(Heading(u)), math.pi, 0.001)
        u:SetRotation(90)
        T.near('SetRotation(90): heading pi/2 (facing +x)', Heading(u), math.pi / 2, 0.001)
        u:SetRotation(0)
        T.near('SetRotation(0): heading 0', Heading(u), 0, 0.001)
        WaitTicks(3)
        T.near('a standing unit keeps it', Heading(u), 0, 0.01)
        T.clear({ u })
    end

    -- (no engine change) a factory guarding a factory: the script's IssueGuard drops an immobile factory as the
    -- original does; the player's order (the command stream) sets the guarded unit. Noted only.
    Q3Tests['engine 4 guard note'] = function(T)
        local a = T.spawn('ueb0101', 30, 40)
        local b = T.spawn('ueb0101', 45, 40)
        WaitTicks(2)
        IssueGuard({ b }, a)
        WaitTicks(5)
        T.note('script IssueGuard, factory on factory: queue ' .. table.getn(b:GetCommandQueue() or {}) .. ', guarded ' .. tostring(b:GetGuardedUnit() == a))
        T.clear({ a, b })
    end

    -- (for the interface's GetIdleFactories(true)) an idle Fatboy and an idle land factory of the player's
    Q3Tests['engine 5 idle'] = function(T)
        local fb = T.spawn('uel0401', -40, -40)
        local f = T.spawn('ueb0101', -60, -20)
        WaitTicks(5)
        Sync.EngineIdle = true
        WaitSeconds(4)
        T.check('the Fatboy and the factory still stand', not T.gone(fb) and not T.gone(f), true)
        T.clear({ fb, f })
    end
end
