-- TEST ONLY (builder engine, 2026-12-12): work/engine/tools/eng_tests.ps1 copies this into the scratch fixes' rules
-- folder as 99-enginetest.lua (Reforged games only). It does what bal's rename will: every prop blueprint carrying the
-- balance's REFORGEDBLOCKSBUILD gets OBSTRUCTSBUILDING too, so the engine's placement test has props to refuse.
-- (batch 2, E12) And what bal's wreck rows will: every wreck blueprint a unit names (Wreckage.Blueprint) gets
-- OBSTRUCTSBUILDING, so a wreck refuses a structure except the rebuild on it.
rawget(_G, 'ReforgedBlueprintStep')('engine test obstructs', function(bps)
    local wrecks = {}
    for _, ubp in (bps and bps.Unit) or {} do
        local w = type(ubp) == 'table' and type(ubp.Wreckage) == 'table' and ubp.Wreckage.Blueprint
        if type(w) == 'string' then wrecks[string.lower(w)] = true end
    end
    local n = 0
    for id, bp in (bps and bps.Prop) or {} do
        local has, add = false, false
        for _, c in (type(bp) == 'table' and bp.Categories) or {} do
            if c == 'OBSTRUCTSBUILDING' then has = true end
            if c == 'REFORGEDBLOCKSBUILD' then add = true end
        end
        if type(bp) == 'table' and (wrecks[string.lower(tostring(id))] or wrecks[string.lower(tostring(bp.BlueprintId or ''))]) then
            add = true
        end
        if add and not has then
            bp.Categories = bp.Categories or {}
            table.insert(bp.Categories, 'OBSTRUCTSBUILDING')
            n = n + 1
        end
    end
    return n
end)
