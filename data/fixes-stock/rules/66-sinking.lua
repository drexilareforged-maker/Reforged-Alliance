-- [reforged-rules] (2026-12-12, builder fact) Two of the balance table's 'rule' rows (rows 4625, 4626, 4630, 4631 and
-- 5784): the Loyalist's four charge fields and the HARMS's sinking numbers (clean-room sim.md F-sim-385, F-sim-393;
-- clarifications.md section 6). Run by the Reforged blueprint layer in a Reforged game only.
--   * Loyalist (url0303): the four charge fields are put in its blueprint as the table has them
--     (Physics.ChargeSpeedMult 1.75, Physics.ChargeAccMult 2, SecondsBeforeChargeKicksIn 3,
--     SecondsBeforeExplosionWhenCharging 6). The reference reads none of them: no charge starts, nothing happens at 3 s
--     or 6 s, no explosion. So no script reads them here either (the test checks that nothing happens).
--   * HARMS (xrb2308): the numbers of the sinking (the package "sinking", reforged-hook/sinking): acceleration 0.5 (the
--     table's row), at most 3.4 s or until the bottom; the vision flash for enemies that had seen it: radius 4, 0.3 s.
ReforgedBlueprintStep('loyalist charge fields and HARMS sinking', function(bps)
    local n = 0
    local l = bps.Unit and bps.Unit.url0303
    if l then
        l.Physics = l.Physics or {}
        l.Physics.ChargeSpeedMult = 1.75
        l.Physics.ChargeAccMult = 2
        l.SecondsBeforeChargeKicksIn = 3
        l.SecondsBeforeExplosionWhenCharging = 6
        n = n + 1
    end
    local h = bps.Unit and bps.Unit.xrb2308
    if h then
        h.Reforged = h.Reforged or {}
        h.Reforged.SinkAcceleration = 0.5
        h.Reforged.SinkSeconds = 3.4
        h.Reforged.SinkFlashRadius = 4
        h.Reforged.SinkFlashSeconds = 0.3
        -- (TODO 214) the layer Sub, as in the original: the balance rows put it on Water, where the engine lets every
        -- gun take it (FireTargetLayerCapsTable 'Land|Water|Seabed'; AboveWaterTargetsOnly is asked for the seabed
        -- only), and the shells burst on the water above it. No script can change a structure's layer once it stands,
        -- so it is Sub from the start. It still stands at the water's surface and sinks from there.
        local caps = h.Physics and h.Physics.BuildOnLayerCaps
        if caps then caps.LAYER_Sub = true caps.LAYER_Water = false end
        for _, w in ipairs(h.Weapon or {}) do
            local t = w.FireTargetLayerCapsTable
            if t and t.Water and not t.Sub then t.Sub = t.Water end   -- (its torpedoes fire from Sub too)
        end
        n = n + 1
    end
    return n
end)
