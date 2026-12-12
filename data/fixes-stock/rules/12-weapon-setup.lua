-- [reforged-rules] (2026-12-12, builder units; PR-20 "the Scathis does not shoot") Weapons pass the game's own set-up
-- check. The game's projectile weapon refuses, when each unit is made, a weapon with both a rack recoil
-- (RackRecoilDistance not 0) and a delay between its muzzles' shells (MuzzleSalvoDelay not 0): its set-up stops with an
-- error in the log, the weapon never reaches its idle state and does not fire at what it sees (and its script's own
-- set-up after it is skipped too). The clean-room balance table holds no recoil fields, so its rows that give a weapon
-- a muzzle delay keep the game's own recoil. Run by the Reforged blueprint layer in a Reforged game only, after the
-- balance and the load-time rules: every unit weapon that has both loses its rack recoil (0; the recoil is a look
-- only: the barrel's slide back). Today: the Scathis (url0401, Gun01: 20 shells 0.25 s apart).
ReforgedBlueprintStep('weapons pass the set-up check', function(bps)
    local ids = {}
    for id in pairs(bps.Unit) do table.insert(ids, id) end
    table.sort(ids)
    local n = 0
    for _, id in ipairs(ids) do
        for _, w in ipairs(bps.Unit[id].Weapon or {}) do
            if (w.RackRecoilDistance or 0) ~= 0 and (w.MuzzleSalvoDelay or 0) ~= 0 then
                LOG('Reforged weapon set-up: ', id, ' ', tostring(w.Label), ' rack recoil ', w.RackRecoilDistance,
                    ' with a muzzle delay ', w.MuzzleSalvoDelay, ': recoil 0')
                w.RackRecoilDistance = 0
                n = n + 1
            end
        end
    end
    LOG('Reforged weapon set-up: ', n, ' weapon(s) without their rack recoil')
end)
