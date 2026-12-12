-- TEST ONLY (builder engine, 2026-12-12): work/engine/tools/eng_tests.ps1 copies this into the scratch fixes' rules
-- folder as 99-enginetest.lua (Reforged games only). It does what bal's rename will: every prop blueprint carrying the
-- balance's REFORGEDBLOCKSBUILD gets OBSTRUCTSBUILDING too, so the engine's placement test has props to refuse.
rawget(_G, 'ReforgedBlueprintStep')('engine test obstructs', function(bps)
    local n = 0
    for id, bp in (bps and bps.Prop) or {} do
        local has, add = false, false
        for _, c in (type(bp) == 'table' and bp.Categories) or {} do
            if c == 'OBSTRUCTSBUILDING' then has = true end
            if c == 'REFORGEDBLOCKSBUILD' then add = true end
        end
        if add and not has then
            table.insert(bp.Categories, 'OBSTRUCTSBUILDING')
            n = n + 1
        end
    end
    return n
end)
