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
--
-- F-sim-600: each weapon of a unit that changed hands is off for one full reload (1 / its rate of fire, from the
-- moment of the transfer), then on again, so a unit cannot be handed back and forth to fire before its reload is over.
-- Left as they are: weapons with no rate of fire (dummies), weapons an enhancement the unit lacks would enable, and
-- weapons fired only at death. (Seventh shift, F-sim-738: when the "weapons-cycle" package is in, its own pause of
-- one reload (Weapon.ReforgedHandoverPause, the same rule) does this and keeps a weapon the unit's scripts switched off
-- switched off, such as the Megalith's hack-peg launcher; here such weapons were switched on again after the reload.
-- So this part now leaves every weapon that has that pause to it.)
do
    local TransferBeforeFixes = TransferUnitsOwnership

    local function Rearm(unit, w, wait)
        WaitSeconds(wait)
        if unit:BeenDestroyed() or unit.Dead then return end
        w:SetWeaponEnabled(true)
    end

    local function WaitOneReload(unit)
        for i = 1, unit:GetWeaponCount() do
            local w = unit:GetWeapon(i)
            local bp = w and w:GetBlueprint() or {}
            local rof = bp.RateOfFire or 0
            local enh = bp.EnabledByEnhancement
            local lacking = enh and not (unit.HasEnhancement and unit:HasEnhancement(enh))
            if w and not w.ReforgedHandoverPause and rof > 0 and not lacking and not bp.FireOnDeath
                and bp.Label ~= 'DeathWeapon' then
                w:SetWeaponEnabled(false)
                unit:ForkThread(Rearm, w, 1 / rof)
            end
        end
    end

    -- (F-sim-623) a missile under way: its beats done and kind, read before the transfer
    local function SiloWorkOf(u)
        local w = u.ReforgedSiloWork
        if w and w.beats and u:IsUnitState('SiloBuildingAmmo') then
            local done = math.floor((u:GetWorkProgress() or 0) * w.beats + 0.5)
            if done > 0 then return { beats = done, nuke = w.nuke } end
        end
    end

    -- the new unit builds the same kind of missile from those beats on (the engine keeps beats set before a build
    -- begins, as the silo package's restart does)
    local function ContinueSilo(n, w)
        if not n.GiveNukeSiloAmmo then return end
        n:GiveNukeSiloAmmo(w.beats, true)
        if w.nuke then
            IssueSiloBuildNuke({ n })
        else
            IssueSiloBuildTactical({ n })
        end
    end

    function TransferUnitsOwnership(units, ToArmyIndex)
        local kept = {}
        for _, u in units or {} do
            if type(u) == 'table' and u.GetStat and not u:BeenDestroyed() and not u.Dead then
                local kills = u:GetStat('KILLS', 0).Value or 0
                table.insert(kept, { unit = u, id = u:GetUnitId(), kills = kills, level = u.VeteranLevel or 0,
                                     mass = u.ReforgedVetMass, health = u:GetHealth(), silo = SiloWorkOf(u) })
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
                        if k.silo then ContinueSilo(n, k.silo) end
                    end
                end
            end
        end
        for _, n in new or {} do
            if type(n) == 'table' and n.GetWeaponCount and not n:BeenDestroyed() and not n.Dead then
                WaitOneReload(n)
            end
        end
        return new
    end
end
