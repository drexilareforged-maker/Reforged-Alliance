-- [reforged-weapons] (2026-12-12, builder tgt, eighth shift) The balance table's last rows for the UEF engineering
-- drones and the Cybran commander (F-bal-011, F-bal-013), Reforged games only; the facts are clarifications.md R-q5 Q27.
--   * "build reach of a drone" 8 on UEA0001 and UEA0003: the field the table carries is Economy.BuildRadius = 8. It is
--     set as data only: no script reads it, and our engine reads Economy.MaxBuildDistance (the drones keep the engine's
--     5, as in the original) and does not read BuildRadius: whether the engine honours it is the engine's (class (d)).
--   * "fires only when submerged" on URL0001's Torpedo: the weapon flag BelowWaterFireOnly = true, which no script
--     reads and whose test is the engine's. Nothing of ours is needed for the behaviour: the original's torpedo weapon
--     has a target-layer row for the Seabed layer alone and a commander standing on the shore does not fire it (the
--     "cmdrows" test part, both modes); a depth test beyond the layer, if the engine has one, is the engine's.
--   * Not here: URL0001's "sonar on" row switches nothing by itself (the sonar is off from the start in 3841 and in the
--     original, on with the torpedo upgrade): proved by the "cmdrows" test part.
ReforgedBlueprintStep('drone build radius, commander torpedo', function(bps)
    for _, id in { 'uea0001', 'uea0003' } do
        local bp = bps.Unit and bps.Unit[id]
        if bp then
            bp.Economy = bp.Economy or {}
            bp.Economy.BuildRadius = 8
        end
    end
    local cdr = bps.Unit and bps.Unit['url0001']
    for _, w in ipairs((cdr and cdr.Weapon) or {}) do
        if w.Label == 'Torpedo' then w.BelowWaterFireOnly = true end
    end
end)
