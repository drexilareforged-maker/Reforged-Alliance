-- [reforged-rules] (2026-12-12, builder wreckrule) Every unit wreck blocks building on its spot (clean-room
-- clarifications.md R-q3 Q13: the original's loader adds the category OBSTRUCTSBUILDING to the Wreckage class, so each
-- wreck a unit leaves carries it). Run by the Reforged blueprint layer in a Reforged game only (Vanilla keeps wrecks
-- that refuse nothing). The engine's placement test (engine batch 2, E12) reads the category: a wreck refuses a
-- structure, except the same structure rebuilt on its own wreck. Last rules file, so the wreck blueprints that earlier
-- steps name are all in: each prop blueprint a unit's Wreckage.Blueprint names, and any prop of the Wreckage script class.
ReforgedBlueprintStep('unit wrecks block building', function(bps)
    local wrecks = {}
    for _, ubp in (bps and bps.Unit) or {} do
        local w = type(ubp) == 'table' and type(ubp.Wreckage) == 'table' and ubp.Wreckage.Blueprint
        if type(w) == 'string' then wrecks[string.lower(w)] = true end
    end
    local n = 0
    for id, bp in (bps and bps.Prop) or {} do
        if type(bp) == 'table' then
            local has = false
            for _, c in bp.Categories or {} do
                if c == 'OBSTRUCTSBUILDING' then has = true end
            end
            if not has and (wrecks[string.lower(tostring(id))] or wrecks[string.lower(tostring(bp.BlueprintId or ''))]
                    or bp.ScriptClass == 'Wreckage') then
                bp.Categories = bp.Categories or {}
                table.insert(bp.Categories, 'OBSTRUCTSBUILDING')
                n = n + 1
            end
        end
    end
    return n
end)
