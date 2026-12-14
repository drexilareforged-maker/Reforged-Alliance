-- Every unit wreck blocks building (builder wreckrule, 2026-12-12; clean-room R-q3 Q13; rules/67-wreck-blocks.lua with
-- the engine's placement test, E12). TEST ONLY, appended after ui/tests/reforged_q3_kit_sim.lua, with NO test rules:
-- the category comes from the game's own rules step. A structure's wreck and a mobile unit's wreck carry
-- OBSTRUCTSBUILDING; a different structure cannot be placed on either; the same structure rebuilds on its own wreck;
-- Vanilla: no category, nothing refused.
do
    local function HasCat(p, name)
        for _, c in p:GetBlueprint().Categories or {} do
            if c == name then return true end
        end
        return false
    end
    local function FindWreck(at, id)
        for _, e in GetReclaimablesInRect(at[1] - 2, at[3] - 2, at[1] + 2, at[3] + 2) or {} do
            if IsProp(e) and not e:BeenDestroyed() and type(e.AssociatedBP) == 'string' and string.lower(e.AssociatedBP) == id then
                return e
            end
        end
    end

    Q3Tests['wreckrule 1 structure wreck'] = function(T)
        local brain = ArmyBrains[T.army]
        local site = nil
        for _, d in { { 24, -24 }, { -24, -24 }, { 24, 24 }, { 0, -30 }, { 30, 0 }, { -30, 0 } } do
            if brain:CanBuildStructureAt('ueb0101', T.pos(d[1], d[2])) then site = d break end
        end
        T.check('a free site for a land factory', site ~= nil, true)
        if not site then return end
        local fp = __blueprints['ueb0101'].Footprint or {}
        local sx, sz = fp.SizeX or 1, fp.SizeZ or 1
        local cx = math.floor(T.origin[1] + site[1] - sx / 2 + 0.5) + sx / 2
        local cz = math.floor(T.origin[3] + site[2] - sz / 2 + 0.5) + sz / 2
        local g = CreateUnitHPR('ueb0101', T.army, cx, GetTerrainHeight(cx, cz), cz, 0, 0, 0)
        WaitTicks(2)
        local at = g:GetPosition()
        at = { at[1], at[2], at[3] }
        g:Kill(nil, 'Normal', 0)
        T.waitFor(function() return g:BeenDestroyed() end, 10)
        WaitTicks(2)
        local w = FindWreck(at, 'ueb0101')
        T.check('the factory left a wreck', w ~= nil, true)
        if not w then return end
        T.note(string.format('wreck %s, OBSTRUCTSBUILDING %s', tostring(w:GetBlueprint().BlueprintId), tostring(HasCat(w, 'OBSTRUCTSBUILDING'))))
        local off = { at[1] + 1, at[2], at[3] }
        local same = brain:CanBuildStructureAt('ueb0101', at)
        local aside = brain:CanBuildStructureAt('ueb0101', off)
        local other = brain:CanBuildStructureAt('ueb1101', at)
        T.note('on its own wreck ' .. tostring(same) .. ', one aside ' .. tostring(aside) .. ', another structure ' .. tostring(other))
        if T.reforged then
            T.check('Reforged: the wreck has OBSTRUCTSBUILDING', HasCat(w, 'OBSTRUCTSBUILDING'), true)
            T.check('Reforged: the factory may be rebuilt on its own wreck', same, true)
            -- [wreck2] (PR-42) a site where only a wreck is in the way is taken: the build reclaims the wreck first
            T.check('Reforged: one cell aside (the wreck under the footprint) is taken (reclaimed by the build first)', aside, true)
            T.check('Reforged: another structure on the wreck is taken (reclaimed by the build first)', other, true)
        else
            T.check('Vanilla: the wreck has no OBSTRUCTSBUILDING', HasCat(w, 'OBSTRUCTSBUILDING'), false)
            T.check('Vanilla: the wreck refuses nothing (as before)', same and aside and other, true)
        end
        WaitSeconds(1)
        local e = T.spawn('uel0105', site[1] + 9, site[2])
        local reclaimed = false
        local was = w.OnReclaimed
        w.OnReclaimed = function(self, by)
            reclaimed = true
            if was then return was(self, by) end
        end
        IssueBuildMobile({ e }, at, 'ueb0101', {})
        local started = nil
        T.waitFor(function()
            local f = not T.gone(e) and e:GetFocusUnit()
            if f and f:GetUnitId() == 'ueb0101' then started = f end
            return started ~= nil
        end, 20)
        T.note('rebuild: started ' .. tostring(started ~= nil) .. ', wreck reclaimed ' .. tostring(reclaimed))
        if T.reforged then
            T.check('Reforged: the rebuild starts on the wreck without reclaiming it', started ~= nil and not reclaimed, true)
        end
        WaitTicks(3)
        T.clear({ e, started })
        if not w:BeenDestroyed() then w:Destroy() end
    end

    Q3Tests['wreckrule 2 unit wreck'] = function(T)
        local brain = ArmyBrains[T.army]
        local p = T.pos(-30, 20)
        local u = CreateUnitHPR('uel0106', T.army, p[1], GetTerrainHeight(p[1], p[3]), p[3], 0, 0, 0)
        WaitTicks(2)
        local at = u:GetPosition()
        at = { at[1], at[2], at[3] }
        u:Kill(nil, 'Normal', 0)
        T.waitFor(function() return u:BeenDestroyed() end, 10)
        WaitTicks(2)
        local w = FindWreck(at, 'uel0106')
        T.check('the light assault bot left a wreck', w ~= nil, true)
        if not w then return end
        local wp = w:GetPosition()
        local on = { wp[1], wp[2], wp[3] }
        local refused = not brain:CanBuildStructureAt('ueb1101', on)
        T.note(string.format('wreck %s, OBSTRUCTSBUILDING %s, power generator refused on it %s', tostring(w:GetBlueprint().BlueprintId),
            tostring(HasCat(w, 'OBSTRUCTSBUILDING')), tostring(refused)))
        if T.reforged then
            T.check('Reforged: a unit wreck has OBSTRUCTSBUILDING', HasCat(w, 'OBSTRUCTSBUILDING'), true)
            -- [wreck2] (PR-42) taken: the build reclaims the wreck first (wreck2_pr42_sim.lua checks the order)
            T.check('Reforged: a power generator on a unit wreck is taken (the build reclaims the wreck first)', refused, false)
        else
            T.check('Vanilla: a unit wreck has no OBSTRUCTSBUILDING', HasCat(w, 'OBSTRUCTSBUILDING'), false)
            T.check('Vanilla: a power generator on a unit wreck is not refused', refused, false)
        end
        w:Destroy()
    end
end
