-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-522) Reforged games only (a Reforged hook, package
-- "fixes"). The Ythotha's death thread deals its own area damage (DamageArea, the blueprint's death weapon values)
-- whatever its state, so one killed while it was still being built set off the full blast in the base or factory that
-- built it. Here the blast is dealt only by a Ythotha at least 50 % built. The death thread
-- looks DamageArea up in this script's own module, so the module gets its own DamageArea, which holds back the dying
-- unit's blast below that share and passes everything else to the engine's.
do
    local DamageAreaOfGame = DamageArea
    local built = 0.5
    DamageArea = function(instigator, position, radius, damage, kind, friendly)
        if type(instigator) == 'table' and instigator.GetFractionComplete and instigator.BeenDestroyed
            and not instigator:BeenDestroyed() and instigator:GetFractionComplete() < built then
            return
        end
        return DamageAreaOfGame(instigator, position, radius, damage, kind, friendly)
    end
end

-- F-sim-523: the energy being (xsl0402) came only from the death thread, whatever the Ythotha's state: an unfinished
-- Ythotha killed left one, and a finished one reclaimed left none. Here the death thread of a Ythotha that is not
-- finished makes none (this module's own CreateUnitHPR hands the thread a stand-in for it, which this module's own
-- CreateAttachedEmitter passes over), and a finished Ythotha that is reclaimed leaves one where it stood, of its army.
-- One removed by a script (destroyed without dying) still leaves none, as in the original.
do
    local CreateUnitOfGame = CreateUnitHPR
    local EmitterOfGame = CreateAttachedEmitter
    local NoBeing = {}
    local dying = {}

    CreateUnitHPR = function(bp, army, x, y, z, pitch, yaw, roll)
        if type(bp) == 'string' and string.lower(bp) == 'xsl0402' then
            for u in dying do
                if u:BeenDestroyed() then
                    dying[u] = nil
                else
                    local p = u:GetPosition()
                    if math.abs(p[1] - x) < 0.01 and math.abs(p[3] - z) < 0.01 then
                        dying[u] = nil
                        return NoBeing
                    end
                end
            end
        end
        return CreateUnitOfGame(bp, army, x, y, z, pitch, yaw, roll)
    end

    CreateAttachedEmitter = function(entity, bone, army, fx)
        if entity == NoBeing then return nil end
        return EmitterOfGame(entity, bone, army, fx)
    end

    local Before = TypeClass
    TypeClass = Class(Before) {
        DeathThread = function(self, overkillRatio, instigator)
            if self:GetFractionComplete() < 1 then dying[self] = true end
            return Before.DeathThread(self, overkillRatio, instigator)
        end,

        OnReclaimed = function(self, entity)
            if self:GetFractionComplete() >= 1 and not self.ReforgedBeingLeft then
                self.ReforgedBeingLeft = true
                local p = self:GetPosition()
                local being = CreateUnitOfGame('XSL0402', self:GetArmy(), p[1], p[2], p[3], 0, 0, 0)
                if being then
                    for _, fx in self.SpawnEffects or {} do EmitterOfGame(being, -1, self:GetArmy(), fx) end
                end
            end
            return Before.OnReclaimed(self, entity)
        end,
    }
end
