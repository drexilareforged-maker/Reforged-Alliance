-- [camp] (2026-12-12, builder camp; players' report PR-02) A Reforged hook (package "campaign": joined to the end of
-- /lua/ai/opai/basemanagerplatoonthreads.lua only in a Reforged game). In a Reforged game a wreck blocks building on
-- its spot (rules/67-wreck-blocks.lua with the engine's placement test), except the same structure rebuilt on its own
-- wreck. The operations' base managers rebuild their bases at fixed sites and skip a site the placement test refuses,
-- so a site with another unit's wreck on it (a neighbour's, a tank's, the wreck of an operation's "wrecked base"
-- whose footprint meets the next one) was never rebuilt, and the bases of the campaign stopped rebuilding (in X1CA_002
-- 66 of the Loyalists' 158 wrecks blocked their own site). Here, when the game's pass finds nothing to build, the
-- engineer reclaims the wrecks on a site of the base that has no structure standing and is refused only for them
-- (the wreck must be reclaimed first); the next pass builds there. A site is tried twice at most per engineer
-- platoon, so a wreck that cannot be reached is not tried for ever. Vanilla is untouched (no wreck blocks there).
do
    local BuildBaseManagerStructureOfGame = BuildBaseManagerStructure

    local function HasCategory(bp, name)
        for _, c in (bp and bp.Categories) or {} do
            if c == name then return true end
        end
        return false
    end

    -- the props of OBSTRUCTSBUILDING on the footprint of structure `id` at (x, z) (one cell of slack for the
    -- wreck's own size), less the structure's own wreck on the site's centre (the rebuild the placement test allows)
    function ReforgedSiteWrecks(id, x, z)
        local bp = __blueprints[id]
        local fp = (bp and bp.Footprint) or {}
        local hx, hz = (fp.SizeX or 1) / 2 + 1, (fp.SizeZ or 1) / 2 + 1
        local list = {}
        for _, e in GetReclaimablesInRect(x - hx, z - hz, x + hx, z + hz) or {} do
            if IsProp(e) and not e:BeenDestroyed() and HasCategory(e:GetBlueprint(), 'OBSTRUCTSBUILDING') then
                local p = e:GetPosition()
                if math.abs(p[1] - x) <= hx and math.abs(p[3] - z) <= hz then
                    local own = type(e.AssociatedBP) == 'string' and string.lower(e.AssociatedBP) == id
                        and math.abs(p[1] - x) < 0.5 and math.abs(p[3] - z) < 0.5
                    if not own then table.insert(list, e) end
                end
            end
        end
        return list
    end

    -- a structure standing on the site: its centre on the site's (a neighbour's edge in the rect is not)
    local function StructureStands(x, z)
        for _, u in GetUnitsInRect(x - 1, z - 1, x + 1, z + 1) or {} do
            if not u:IsDead() and EntityCategoryContains(categories.STRUCTURE, u) then
                local p = u:GetPosition()
                if math.abs(p[1] - x) < 0.5 and math.abs(p[3] - z) < 0.5 then return true end
            end
        end
        return false
    end

    function BuildBaseManagerStructure(aiBrain, eng, baseManager, levelName, buildingType, platoon)
        local built, unitName = BuildBaseManagerStructureOfGame(aiBrain, eng, baseManager, levelName, buildingType, platoon)
        if built or not eng or eng:IsDead() or not platoon then return built, unitName end
        local base = aiBrain.BaseTemplates[baseManager.BaseName .. levelName]
        if not (base and base.Template and base.List and base.BuildCounter) then return built, unitName end
        platoon.ReforgedWreckTries = platoon.ReforgedWreckTries or {}
        local tries = platoon.ReforgedWreckTries
        for _, sites in base.Template do
            local kind = sites[1][1]
            if (not buildingType or buildingType == 'ALLUNITS' or buildingType == kind) and baseManager:CheckStructureBuildable(kind) then
                local id = nil
                for _, entry in base.List do
                    if entry.StructureType == kind then
                        id = entry.StructureCategory
                        break
                    end
                end
                if id and eng:CanBuild(id) then
                    for num, site in sites do
                        local key = num > 1 and (site[1] .. ',' .. site[2])
                        if key and (tries[key] or 0) < 2 and baseManager:CheckUnitBuildCounter(site, base.BuildCounter)
                                and not StructureStands(site[1], site[2]) then
                            local wrecks = ReforgedSiteWrecks(id, site[1], site[2])
                            if wrecks[1] then
                                tries[key] = (tries[key] or 0) + 1
                                IssueClearCommands({eng})
                                for _, w in wrecks do IssueReclaim({eng}, w) end
                                -- (true: the game's loop waits for the engineer, then asks again; no unit name, so
                                -- no build counter is spent on the reclaim)
                                return true, false
                            end
                        end
                    end
                end
            end
        end
        return built, unitName
    end
end
