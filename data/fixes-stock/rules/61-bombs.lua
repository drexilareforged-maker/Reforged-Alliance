-- [reforged-weapons] (2026-12-11, builder tgt) Which weapons aim their bombs, Reforged games only (clean-room sim.md
-- F-sim-344, 345). The bombs package (data/fixes-stock/reforged-hook/bombs) reads two weapon fields:
--   Reforged.BombDrop = true    each bomb's fall is computed so that it lands on the target (F-sim-344). Given to the
--                               bomb weapons (NeedToComputeBombDrop) of the tech 1 bombers, the Janus, the Notha, the
--                               strategic bombers and the Ahwassa. A mod's weapon may set it itself; with it,
--                               Reforged.BombDropShort (0..1) makes the bomb fall short by that share of the distance
--                               (no unit of ours sets it).
--   Reforged.CarpetBomb = true  after a salvo's first bomb, the rest follow the line to the recorded target point
--                               (F-sim-345). Given to the UEF carpet bomb weapons: the UEF tech 1 bomber and the Janus.
ReforgedBlueprintStep('bombs: bomb drop aiming and carpet lines', function(bps)
    local AIMED = { dea0202 = true, uaa0103 = true, uaa0304 = true, uea0103 = true, uea0304 = true, ura0103 = true,
                    ura0304 = true, xsa0103 = true, xsa0202 = true, xsa0304 = true, xsa0402 = true }
    local CARPET = { uea0103 = true, dea0202 = true }
    for id, bp in pairs(bps.Unit or {}) do
        if AIMED[id] then
            for _, w in ipairs(bp.Weapon or {}) do
                if w.NeedToComputeBombDrop == true then
                    w.Reforged = w.Reforged or {}
                    w.Reforged.BombDrop = true
                    if CARPET[id] then w.Reforged.CarpetBomb = true end
                end
            end
        end
    end
end)
