-- TEST ONLY (builder ui8sacu, J12): test callbacks for ui/tests/ui8sacu_group_upgrade.lua and ui8sacu_cap_prompt.lua.
-- SacuCheck { army, expect = { { bp, enhancing = bool, orders = n }, ... } }: for each kind the player's unit of that blueprint
-- (the first) must be in the 'Enhancing' state or not and hold `queue` orders; logs "TEST ok sim ..." / "TEST FAIL sim ...".
-- SacuFitted { army, bp }: logs which enhancements the unit of that blueprint has fitted ("TEST note sim fitted bp: a,b").
-- Cheats only.
do
    local DoCallbackBeforeSacu = DoCallback
    local function First(army, bp)
        for _, u in ArmyBrains[army]:GetListOfUnits(categories.ALLUNITS, false) or {} do
            if not u.Dead and not u:BeenDestroyed() and u:GetUnitId() == bp then return u end
        end
        return nil
    end
    function DoCallback(name, data, units)
        if not CheatsEnabled() then return DoCallbackBeforeSacu(name, data, units) end
        if name == 'SacuCheck' then
            for _, e in data.expect or {} do
                local u = First(data.army, e.bp)
                if not u then
                    LOG("TEST FAIL sim " .. e.bp .. ": no such unit")
                else
                    local enhancing = u:IsUnitState('Enhancing') and true or false
                    local n = table.getn(u:GetCommandQueue() or {})
                    if enhancing == e.enhancing and (e.queue == nil or n == e.queue) then
                        LOG("TEST ok   sim " .. e.bp .. ": enhancing " .. tostring(enhancing) .. ", queue " .. n)
                    else
                        LOG("TEST FAIL sim " .. e.bp .. ": enhancing " .. tostring(enhancing) .. " queue " .. n .. ", want enhancing " .. tostring(e.enhancing) .. " queue " .. tostring(e.queue))
                    end
                end
            end
            return
        elseif name == 'SacuFitted' then
            local u = First(data.army, data.bp)
            local list = {}
            if u then
                local E = import('/lua/enhancementcommon.lua')
                for slot, id in E.GetEnhancements(u:GetEntityId()) or {} do table.insert(list, slot .. '=' .. id) end
                table.sort(list)
            end
            LOG("TEST note sim fitted " .. tostring(data.bp) .. ": " .. table.concat(list, ','))
            return
        end
        return DoCallbackBeforeSacu(name, data, units)
    end
end
