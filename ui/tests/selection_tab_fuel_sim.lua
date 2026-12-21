-- (TEST ONLY, fix-ui) sim callback TestFuel: the selected units' fuel set to data.ratio (cheats only)
do
    local DoCallbackBeforeFuel = DoCallback
    function DoCallback(name, data, units)
        if name == 'TestFuel' and CheatsEnabled() then
            for _, u in units or {} do u:SetFuelRatio(data.ratio or 0.1) end
            return
        end
        return DoCallbackBeforeFuel(name, data, units)
    end
end
