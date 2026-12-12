-- [reforged-rules] (2026-12-11, builder fact) The carriers' auto-deploy (clean-room sim.md group D: F-sim-377), package
-- "mobile-factories": joined to the end of /lua/SimCallbacks.lua in a Reforged game only (it sees that file's local
-- Callbacks). The interface's right click on the deploy button (/moho64ui/reforged/mobilefactories.lua) sends
-- ReforgedAutoDeploy { ids = { <entity id>, ... }, on = true | false }. Only live units of the sender's own army (or
-- an army it may command: OkayToMessWithArmy, per unit) that are mobile factories with the CARRIER category change;
-- anything else in the list is left as it is.
Callbacks.ReforgedAutoDeploy = function(data, units)
    if type(data) ~= 'table' or type(data.ids) ~= 'table' then return end
    if not categories.EXTERNALFACTORY or not categories.CARRIER then return end
    local on = data.on == true
    local du = import('/lua/defaultunits.lua')
    local n = 0
    for _, id in data.ids do
        n = n + 1
        if n > 1000 then break end
        local u = (type(id) == 'string' or type(id) == 'number') and GetUnitById(tostring(id)) or nil
        if u and IsUnit(u) and not u.Dead and not u:BeenDestroyed() and OkayToMessWithArmy(u:GetArmy())
            and EntityCategoryContains(categories.EXTERNALFACTORY * categories.CARRIER, u) then
            du.ReforgedExFacSetAutoDeploy(u, on)
        end
    end
end
