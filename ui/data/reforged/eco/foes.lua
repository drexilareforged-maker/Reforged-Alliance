-- (round 52, r52Scout; off) How many of theirs that fight stand near a place. One or two land scouts alone count for nothing: of 144
-- extractor walks our engineers gave up in twelve games on small maps, 29 were given up for a single scout passing by.
function Near(st, pos, r)
    local n = st.brain:GetNumUnitsAroundPoint(st.cats.enemyFighting, pos, r, 'Enemy') or 0
    if n > 0 and n <= 2 and st.L.r52Scout then
        n = n - (st.brain:GetNumUnitsAroundPoint(st.cats.landScout, pos, r, 'Enemy') or 0)
    end
    return n
end
