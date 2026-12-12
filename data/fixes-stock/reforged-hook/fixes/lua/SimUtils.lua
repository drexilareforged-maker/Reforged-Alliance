-- [fixes] (2026-12-11, builder bugs2; clean-room sim.md F-sim-521) Reforged games only (a Reforged hook, package
-- "fixes": joined to the end of /lua/SimUtils.lua after the packages before it in name order). Gifts, captures and
-- shares all go through TransferUnitsOwnership.
--
-- F-sim-521: the game's transfer gave the new unit its veterancy back by adding the old unit's kill count
-- (AddKills), which in a Reforged game (veterancy by the mass of what a unit helped to kill, the balance package)
-- lost the unit's veterancy mass and level, and with them the level's extra health. Here the old unit's kill count is
-- kept from that step; afterwards the new unit gets the old one's veterancy mass and level (the level's buffs, without
-- its heal) and its kill count, and its health is the old unit's, at most its new maximum. The new units come back in
-- the order of the old ones (those the transfer passed over are still there), so each is matched in that order.
do
    local TransferBeforeFixes = TransferUnitsOwnership

    function TransferUnitsOwnership(units, ToArmyIndex)
        local kept = {}
        for _, u in units or {} do
            if type(u) == 'table' and u.GetStat and not u:BeenDestroyed() and not u.Dead then
                local kills = u:GetStat('KILLS', 0).Value or 0
                table.insert(kept, { unit = u, id = u:GetUnitId(), kills = kills, level = u.VeteranLevel or 0,
                                     mass = u.ReforgedVetMass, health = u:GetHealth() })
                if kills > 0 then u:SetStat('KILLS', 0) end
            end
        end
        local new = TransferBeforeFixes(units, ToArmyIndex)
        local j = 1
        for _, k in ipairs(kept) do
            if not k.unit:BeenDestroyed() then
                -- left where it was: its kill count back
                if k.kills > 0 then k.unit:SetStat('KILLS', k.kills) end
            else
                local n = new and new[j]
                if n and n:GetUnitId() == k.id then
                    j = j + 1
                    if not n:BeenDestroyed() and not n.Dead then
                        if k.kills > 0 then n:SetStat('KILLS', k.kills) end
                        n.ReforgedVetMass = k.mass
                        if k.level > 0 and (n.VeteranLevel or 0) ~= k.level then
                            n:SetVeteranLevel(k.level)
                        end
                        n:SetHealth(n, math.min(k.health, n:GetMaxHealth()))
                    end
                end
            end
        end
        return new
    end
end
