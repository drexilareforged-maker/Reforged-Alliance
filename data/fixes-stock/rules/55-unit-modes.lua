-- [reforged-rules] (2026-12-11, builder fact) Two units' mode toggles (clean-room sim.md group D: F-sim-387, 388), the
-- blueprint half. Run by the Reforged blueprint layer in a Reforged game only. The behaviour is in the Reforged hook
-- package "unit-modes" (data/fixes-stock/reforged-hook/unit-modes: the two units' scripts).
--   * The Seraphim sniper bot (xsl0305) keeps both weapons in its blueprint: MainGun is the one that fires, SniperGun
--     holds the sniper mode's numbers. Reforged.SniperSpeedMult (the unit's own, 0.75 when unset): its speed for one
--     reload after each shot in sniper mode.
--   * The Salem (urs0201) gets the weapon toggle as its stay-in-water switch (its order button: the dive picture, the
--     help text 'reforged_stay_in_water' of our tooltips hook), and an alternate footprint of 2 x 8 (its own
--     footprint's size), which its AltMotionType (RULEUMT_Water) makes water only, with a minimum water depth of 1.5.
--     Its script forces that footprint while the switch is on. (The engine paths on the named footprints of
--     /lua/footprints.lua only: a 2 x 8 water footprint moves as the nearest one, Water4x4.)
ReforgedBlueprintStep('unit-modes', function(bps)
    local sniper = bps.Unit.xsl0305
    if sniper then
        sniper.Reforged = sniper.Reforged or {}
        if not sniper.Reforged.SniperSpeedMult then sniper.Reforged.SniperSpeedMult = 0.75 end
    end
    local salem = bps.Unit.urs0201
    if salem then
        salem.General = salem.General or {}
        salem.General.ToggleCaps = salem.General.ToggleCaps or {}
        salem.General.ToggleCaps.RULEUTC_WeaponToggle = true
        salem.General.OrderOverrides = salem.General.OrderOverrides or {}
        salem.General.OrderOverrides.RULEUTC_WeaponToggle = { bitmapId = 'dive', helpText = 'reforged_stay_in_water' }
        salem.AltFootprint = { SizeX = 2, SizeZ = 8 }
    end
end)
