-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-522) Reforged games only (a Reforged hook, package
-- "fixes"). The Megalith's death thread deals its own area damage (DamageArea, the blueprint's death weapon values)
-- whatever its state, so one killed while it was still being built set off the full blast in the base or factory that
-- built it. Here the blast is dealt only by a Megalith at least 99 % built. The death thread
-- looks DamageArea up in this script's own module, so the module gets its own DamageArea, which holds back the dying
-- unit's blast below that share and passes everything else to the engine's.
do
    local DamageAreaOfGame = DamageArea
    local built = 0.99
    DamageArea = function(instigator, position, radius, damage, kind, friendly)
        if type(instigator) == 'table' and instigator.GetFractionComplete and instigator.BeenDestroyed
            and not instigator:BeenDestroyed() and instigator:GetFractionComplete() < built then
            return
        end
        return DamageAreaOfGame(instigator, position, radius, damage, kind, friendly)
    end
end
