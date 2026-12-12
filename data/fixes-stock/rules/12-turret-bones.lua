-- [reforged-rules] (2026-12-11, builder bal) Turrets need bones. The clean-room balance table holds no bone fields, so a
-- row that makes a weapon turreted (Turreted = true) where the game's own weapon has no turret bones gives it nothing
-- to turn: the weapon's script then stops in its turret set-up when each such unit is made (an error in the log, the
-- rest of the weapon's set-up skipped). Run by the Reforged blueprint layer in a Reforged game only, after the
-- balance and the load-time rules: every unit weapon that is turreted and lacks its yaw, pitch or muzzle bone stays
-- unturreted, as the game's own is; the table's turret angles and speeds then have no turret to act on. Today: the
-- Atlantis's (ues0401) first three missile racks, which then fire as its fourth does.
ReforgedBlueprintStep('turrets need bones', function(bps)
    local ids = {}
    for id in pairs(bps.Unit) do table.insert(ids, id) end
    table.sort(ids)
    local n = 0
    for _, id in ipairs(ids) do
        for _, w in ipairs(bps.Unit[id].Weapon or {}) do
            if w.Turreted == true and not (w.TurretBoneYaw and w.TurretBonePitch and w.TurretBoneMuzzle) then
                w.Turreted = false
                n = n + 1
                LOG('Reforged turrets need bones: ', id, ' ', tostring(w.Label), ' has no turret bones, kept unturreted')
            end
        end
    end
    LOG('Reforged turrets need bones: ', n, ' weapon(s) kept unturreted')
end)
