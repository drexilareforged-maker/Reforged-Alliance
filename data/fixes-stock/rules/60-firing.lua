-- [reforged-weapons] (2026-12-11, builder tgt) The fire-state toggle on the missile launchers, Reforged games only
-- (clean-room sim.md F-sim-337). A launcher holds its missile while it is on Hold Fire and fires the moment the fire
-- state changes (the firing package's ready state, data/fixes-stock/reforged-hook/firing), so several launchers can be
-- loosed on one tick. The original gives the launch structures no fire-state toggle (RULEUCC_RetaliateToggle =
-- false); here every unit with a launch-order missile weapon (CountedProjectile and ManualFire) gets it. Launchers
-- start on the normal fire state, so nothing changes until the player uses Hold Fire.
ReforgedBlueprintStep('firing: fire-state toggle on missile launchers', function(bps)
    for id, bp in pairs(bps.Unit or {}) do
        local launcher = false
        for _, w in ipairs(bp.Weapon or {}) do
            if w.CountedProjectile == true and w.ManualFire == true then launcher = true end
        end
        if launcher then
            bp.General = bp.General or {}
            bp.General.CommandCaps = bp.General.CommandCaps or {}
            bp.General.CommandCaps.RULEUCC_RetaliateToggle = true
        end
    end
end)
