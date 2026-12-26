-- (ours, 2026-12-26; TODO 72, wanted by a player and the owner) The lobby's settings for what a map holds, for every map;
-- Reforged games only, and nothing changes while they stand on "as the map has it". This file: what reclaiming gives.
--   ReforgedMapReclaim  '0' .. '300' (per cent; '100' = the map as it is): rocks, trees and all other props that are no wrecks.
--   ReforgedMapWrecks   '0' .. '200': the wrecks that lie on the map from the start ('0' = none). A wreck a map's file holds as
--                       a prop is here, one made from a unit in the map's list is in /lua/sim/Unit.lua beside this file.
-- The time a reclaim takes goes with the value (the rate stays the same). A tree group or a rock that breaks up: the trees
-- share out the group's value (the package "trees"), pieces of rock are props of their own and scaled as they are made.
do
    local shares = {}
    -- the share of a setting, 1 when it is not set or the game is an operation
    function ReforgedMapShare(key)
        local s = shares[key]
        if not s then
            local info = rawget(_G, 'ScenarioInfo')
            if not info or not info.Options then return 1 end
            s = 1
            if not info.campaignInfo and info.type ~= 'campaign' and info.type ~= 'campaign_coop' then
                local n = tonumber(info.Options[key])
                if n and n >= 0 and n <= 1000 then s = n / 100 end
            end
            shares[key] = s
        end
        return s
    end

    -- a prop's reclaim value times `share`, both what it holds and the most it held
    function ReforgedScaleReclaim(prop, share)
        local tm, te = prop.ReclaimTimeMassMult or 1, prop.ReclaimTimeEnergyMult or 1
        local mass, energy = prop.MassReclaim or 0, prop.EnergyReclaim or 0
        prop:SetMaxReclaimValues(tm, te, (prop.MaxMassReclaim or 0) * share, (prop.MaxEnergyReclaim or 0) * share)
        prop:SetReclaimValues(tm, te, mass * share, energy * share)
    end

    -- the map file's own wrecks to take away (the engine still works on a prop while it makes it: they go as the session
    -- begins, /lua/simInit.lua beside this file)
    ReforgedMapWrecksToGo = {}

    local PropBeforeMapSettings = Prop
    Prop = Class(PropBeforeMapSettings) {
        OnCreate = function(self)
            PropBeforeMapSettings.OnCreate(self)
            local rocks, wrecks = ReforgedMapShare('ReforgedMapReclaim'), ReforgedMapShare('ReforgedMapWrecks')
            if rocks == 1 and wrecks == 1 then return end
            if self:BeenDestroyed() then return end
            local id = string.lower(self:GetBlueprint().BlueprintId or '')
            local share = rocks
            if string.find(id, 'wreck', 1, true) then
                if string.sub(id, 1, 5) ~= '/env/' then return end  -- (a unit's wreck gets its value from the unit)
                share = wrecks
                if share == 0 then table.insert(ReforgedMapWrecksToGo, self) return end
            end
            if share ~= 1 and ((self.MaxMassReclaim or 0) > 0 or (self.MaxEnergyReclaim or 0) > 0) then
                ReforgedScaleReclaim(self, share)
            end
        end,
    }
end
