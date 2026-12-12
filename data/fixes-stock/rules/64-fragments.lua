-- [reforged-weapons] (2026-12-12, builder tgt, eighth shift) The fragment rows of the balance table (balance.md
-- package 6, F-bal-049), Reforged games only. The behaviour is in the Reforged hook package "weapons-fragments"
-- (data/fixes-stock/reforged-hook/weapons-fragments/lua/sim/Projectile.lua), which reads two shell fields:
--   Physics.ReforgedFragments    the number of shells a shell splits into on impact (the straight one included)
--   Physics.ReforgedFragmentId   the shell blueprint of the fragments
-- Rows (the table's "number of fragments it splits into" and "projectile its fragments become"):
--   tiffragmentationsensorshell01 5 -> TIFFragmentationSensorShell02      (UEF Lobo, uel0103)
--   aiffragmentationsensorshell01 6 -> AIFFragmentationSensorShell02      (Aeon Quantic Cluster, xab2307)
--   aiffragmentationsensorshell02 6 -> AIFFragmentationSensorShell03
--   aifquanticcluster01 8 -> AIFQuanticCluster02;  aifquanticcluster02 3 -> AIFQuanticCluster03
--   sifthunthoartilleryshell01 5 -> SIFThunthoArtilleryShell02            (Seraphim Zthuee, xsl0103)
--   Physics.ReforgedFragmentRadius (the "spread radius of the fragments" rows; a ground distance, clarifications.md
--   R-q5 Q26): aiffragmentationsensorshell01 7, aiffragmentationsensorshell02 4.
ReforgedBlueprintStep('fragments: shell split counts and fragment shells', function(bps)
    local list = {
        { 'tiffragmentationsensorshell01', 5, 'TIFFragmentationSensorShell02' },
        { 'aiffragmentationsensorshell01', 6, 'AIFFragmentationSensorShell02' },
        { 'aiffragmentationsensorshell02', 6, 'AIFFragmentationSensorShell03' },
        { 'aifquanticcluster01', 8, 'AIFQuanticCluster02' },
        { 'aifquanticcluster02', 3, 'AIFQuanticCluster03' },
        { 'sifthunthoartilleryshell01', 5, 'SIFThunthoArtilleryShell02' },
    }
    local radius = { aiffragmentationsensorshell01 = 7, aiffragmentationsensorshell02 = 4 }
    for _, row in ipairs(list) do
        local bp = bps.Projectile and bps.Projectile['/projectiles/' .. row[1] .. '/' .. row[1] .. '_proj.bp']
        if bp then
            bp.Physics = bp.Physics or {}
            bp.Physics.ReforgedFragments = row[2]
            bp.Physics.ReforgedFragmentId = '/projectiles/' .. row[3] .. '/' .. row[3] .. '_proj.bp'
            bp.Physics.ReforgedFragmentRadius = radius[row[1]]
        end
    end
end)
