-- [supcom-fork] (2026-12-12, builder fact) Buff rules (the clean-room notes F-sim-334, the parts no other package has).
-- A Reforged hook (package "unitbuffs": joined to the end of /lua/sim/Buff.lua only in a Reforged game, after the
-- "fixes" package, whose max-health rules (F-sim-717) it wraps). The module's functions are wrapped in its own table.
--   * A unit of the category INSIGNIFICANTUNIT (where the game has it) is never buffed.
--   * Taking off a buff a unit does not have does nothing (the original stopped with a script error).
-- Already so without a change here: a max-health buff keeps the missing health, "do not fill" only cuts health above
-- the new maximum, and a replacing buff's cut waits until the new copy is on (the "fixes" package, F-sim-717); a unit
-- that changes hands gets its health back after its buffs (the game's own TransferUnitsOwnership); a weapon's damage
-- radius is a buff effect (DamageRadius) in the original. (The stun immunity flag, ImmuneToStun: this package's
-- /lua/sim/Unit.lua.)
do
    local module = getfenv(1)
    local apply, remove = 'Apply' .. 'Buff', 'Remove' .. 'Buff'
    local ApplyBefore, RemoveBefore = module[apply], module[remove]
    local Insignificant = categories.INSIGNIFICANTUNIT

    module[apply] = function(unit, buffName, instigator)
        if Insignificant and unit and EntityCategoryContains(Insignificant, unit) then return end
        return ApplyBefore(unit, buffName, instigator)
    end

    module[remove] = function(unit, buffName, removeAllCounts, instigator)
        local def = Buffs[buffName]
        local have = def and unit and unit.Buffs and unit.Buffs.BuffTable and unit.Buffs.BuffTable[def.BuffType]
        if not (have and have[buffName]) then return end
        return RemoveBefore(unit, buffName, removeAllCounts, instigator)
    end
end
