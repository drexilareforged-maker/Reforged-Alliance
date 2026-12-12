-- [reforged-weapons] (2026-12-11, builder tgt) No reload skipped by a change of hands (clean-room sim.md F-sim-341),
-- a Reforged hook (package "weapons-cycle": joined to the end of /lua/SimUtils.lua after the packages before it in
-- name order; only in a Reforged game). Gifts, captures and shares all go through TransferUnitsOwnership, and the
-- engine gives each unit handed over new weapons, ready to fire: giving a unit to an ally and back skipped its reload.
-- Now every weapon of each unit handed over (after the transfer's own steps, its enhancements back among them) with a
-- rate of fire above 0 is switched off for one reload, 1 / RateOfFire seconds, and on again (Weapon.
-- ReforgedHandoverPause of this package's lua/sim/weapon.lua; a weapon an enhancement enables only with that
-- enhancement, death weapons never).
do
    local TransferBeforeCycle = TransferUnitsOwnership

    function TransferUnitsOwnership(units, ToArmyIndex)
        local new = TransferBeforeCycle(units, ToArmyIndex)
        for _, u in new or {} do
            if type(u) == 'table' and u.GetWeaponCount and not u:BeenDestroyed() and not u.Dead then
                for i = 1, u:GetWeaponCount() do
                    local w = u:GetWeapon(i)
                    if w and w.ReforgedHandoverPause then w:ReforgedHandoverPause() end
                end
            end
        end
        return new
    end
end
