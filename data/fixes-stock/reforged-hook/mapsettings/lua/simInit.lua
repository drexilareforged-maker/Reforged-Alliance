-- (ours, 2026-12-26; TODO 72) The lobby's ReforgedEmptyStarts = 'none': the mass points and hydrocarbons of a start nobody plays
-- are not there. They are taken out of the map's markers as the session begins, before the map's scripts place anything, so
-- the AIs, the score and the interface see a map without them. A point belongs to its nearest start when it lies near enough:
-- mass within 30 (51 of the original's 54 skirmish maps then give every start the same number), a hydrocarbon within 60.
-- Also the map file's own wrecks when the lobby wants none (/lua/sim/Prop.lua beside this file). Not in operations.
do
    local Near = { Mass = 30, Hydrocarbon = 60 }

    local function Starts(markers)
        local starts = {}
        local conf = ScenarioInfo.Configurations and ScenarioInfo.Configurations.standard
        for _, team in conf and conf.teams or {} do
            for _, name in team.armies or {} do
                local m = markers[name]
                if m and m.position then
                    local setup = (ScenarioInfo.ArmySetup or {})[name]
                    table.insert(starts, { x = m.position[1], z = m.position[3], played = setup ~= nil and not setup.Civilian })
                end
            end
        end
        return starts
    end

    local function TakeEmptyStarts()
        local markers = import('/lua/sim/ScenarioUtilities.lua').GetMarkers()
        if not markers then return end
        local starts = Starts(markers)
        local out = {}
        for name, m in pairs(markers) do
            local near = type(m) == 'table' and m.position and Near[m.type]
            if near then
                local best, played
                for _, s in ipairs(starts) do
                    local dx, dz = m.position[1] - s.x, m.position[3] - s.z
                    local d = dx * dx + dz * dz
                    if not best or d < best or (d == best and s.played) then best, played = d, s.played end
                end
                if best and best <= near * near and not played then table.insert(out, name) end
            end
        end
        for _, name in ipairs(out) do markers[name] = nil end
        LOG('SupCom 64: ' .. table.getn(out) .. ' mass points and hydrocarbons of starts nobody plays are left out')
    end

    local BeginSessionBeforeMapSettings = BeginSession
    function BeginSession()
        local options = ScenarioInfo.Options or {}
        if not ScenarioInfo.campaignInfo and ScenarioInfo.type ~= 'campaign' and ScenarioInfo.type ~= 'campaign_coop' then
            if options.ReforgedEmptyStarts == 'none' then
                local ok, why = pcall(TakeEmptyStarts)
                if not ok then WARN('SupCom 64: the empty starts: ' .. tostring(why)) end
            end
            local go = import('/lua/sim/Prop.lua').ReforgedMapWrecksToGo
            for _, prop in ipairs(go) do if not prop:BeenDestroyed() then prop:Destroy() end end
        end
        return BeginSessionBeforeMapSettings()
    end
end
