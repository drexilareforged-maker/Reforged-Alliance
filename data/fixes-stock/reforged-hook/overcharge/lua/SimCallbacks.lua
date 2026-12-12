-- [reforged-rules] (2026-12-11, builder bal) Automatic overcharge's switch (clean-room F-sim-214), a Reforged hook
-- (package "overcharge": joined to the end of /lua/SimCallbacks.lua only in a Reforged game). The interface sends
-- SimCallback({ Func = 'ReforgedAutoOvercharge', Args = { On = true or false } }, true) with the selection. Each unit
-- in the list is checked on its own: only a living unit (not dead, not destroyed) of an army the sender may command
-- (OkayToMessWithArmy on that unit's own army) turns its automatic overcharge on or off; every other unit in the list,
-- and anything that is not a unit with the weapon, is ignored. The state goes to the interface as
-- Sync.ReforgedAutoOC[entity id] (lua/sim/Unit.lua of this package; to its owner and allies only while the game goes
-- on). The check runs here, in the callback itself, while the sender's orders are the ones being carried out.
do
    local DoCallbackBeforeAutoOC = DoCallback

    function DoCallback(name, data, units)
        if name ~= 'ReforgedAutoOvercharge' then
            return DoCallbackBeforeAutoOC(name, data, units)
        end
        local on = type(data) == 'table' and data.On and true or false
        if type(units) ~= 'table' then return end
        for _, u in ipairs(units) do
            if type(u) == 'table' and u.ReforgedSetAutoOvercharge and not u.Dead and not u:BeenDestroyed()
                and OkayToMessWithArmy(u:GetArmy()) then
                u:ReforgedSetAutoOvercharge(on)
            end
        end
    end
end
