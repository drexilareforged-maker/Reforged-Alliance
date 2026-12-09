-- [supcom-fork] Our layer on the original game's own scripts (SupCom 64 step 7, 2026-11-30). Joined to the end of
-- /lua/simInit.lua with the engine's script fixes.
--
-- Units that can't be built: the launcher's list (launcher/ui/data.js `restrictions`; requested: units that cannot be
-- built, chosen in the lobby as in the original game, a tier-one preset among them). The lobby hands the game the chosen names
-- in ScenarioInfo.Options.RestrictedCategories; the game's own BeginSession (above) knows only its own few names and
-- stops at any other. Here our names are taken out of the list before the game's BeginSession sees it, and applied
-- after it, each as the kinds of units written below. Names of the game's own that we don't have go on to the game.
--
-- The tier presets leave engineers, factories and economy buildings buildable (as FAF's presets of the same names
-- do), so that a game without tier 1, 2 or 3 can still be played: the game's own "No Tech 1" forbids the whole tier,
-- factories and engineers too.
do
    -- (made when the session begins, from the engine's categories; a category this game doesn't have is empty.
    -- Written with the categories' own +, - and *: the engine's ParseEntityCategory reads only names, a space between
    -- them for "and", a comma for "or".)
    local function MakePresets()
        local none = categories.ALLUNITS - categories.ALLUNITS
        local c = setmetatable({}, { __index = function(_, name) return categories[name] or none end })
        local engineers, factories = c.MOBILE * c.ENGINEER, c.STRUCTURE * c.FACTORY
        return {
            T1 = c.TECH1 - engineers - factories - c.ECONOMIC,
            T2 = c.TECH2 - engineers - factories - c.ECONOMIC,
            T3 = c.TECH3 - engineers - factories - c.ECONOMIC + c.SUBCOMMANDER,
            T4 = c.EXPERIMENTAL,
            NUKET3ML = c.STRUCTURE * c.NUKE * c.TECH3,
            NUKENAVAL = c.NAVAL * c.NUKE,
            NUKET4ML = c.STRUCTURE * c.NUKE * c.EXPERIMENTAL,
            NUKET3DEF = c.STRUCTURE * c.ANTIMISSILE * c.TECH3,
            TMLBASE = c.STRUCTURE * c.TACTICALMISSILEPLATFORM,
            TMLMOBILE = c.LAND * c.MOBILE * c.INDIRECTFIRE - c.ARTILLERY - c.EXPERIMENTAL,
            T3ARTY = c.STRUCTURE * c.ARTILLERY * c.TECH3,
            T4ARTY = c.ARTILLERY * c.EXPERIMENTAL,
            SATELLITE = c.SATELLITE + c.ORBITALSYSTEM,
            PARAGON = c.xab1401,
            AIR = c.AIR,
            NAVAL = c.NAVAL,
        }
    end
    -- the names we have (the same as MakePresets' keys)
    local Ours = { T1 = true, T2 = true, T3 = true, T4 = true, NUKET3ML = true, NUKENAVAL = true, NUKET4ML = true,
        NUKET3DEF = true, TMLBASE = true, TMLMOBILE = true, T3ARTY = true, T4ARTY = true, SATELLITE = true,
        PARAGON = true, AIR = true, NAVAL = true }

    local GameBeginSession = BeginSession
    function BeginSession()
        local options = ScenarioInfo.Options or {}
        local chosen, ours = options.RestrictedCategories, {}
        if type(chosen) == 'table' then
            local known = import('/lua/ui/lobby/restrictedUnitsData.lua').restrictedUnits
            local theirs = {}
            for _, name in chosen do
                if Ours[name] then
                    table.insert(ours, name)
                elseif known[name] then
                    table.insert(theirs, name)
                else
                    WARN("SupCom 64: the unit restriction " .. tostring(name) .. " is not one this game knows: left out")
                end
            end
            options.SC64Restricted = chosen
            options.RestrictedCategories = theirs
        end
        GameBeginSession()
        if ours[1] then
            local presets, all, kinds = MakePresets(), nil, 0
            for _, name in ours do
                local cat = presets[name]
                all = all and (all + cat) or cat
            end
            for index, _ in ListArmies() do
                AddBuildRestriction(index, all)
            end
            kinds = table.getn(EntityCategoryGetUnitList(all) or {})
            LOG("SupCom 64: units that can't be built in this game: " .. table.concat(ours, ", ") .. " (" .. kinds .. " kinds of units)")
        end
    end
end

-- [supcom-fork] The overflow switch (ours, 2026-12-01; the QoL list's "Overflow switch"). With the lobby option
-- ReforgedOverflow, the resources an army can't store go to its allies with room ('on': every army shares from the
-- start, as the game's Diplomacy panel shows it by default; a player can still switch theirs off there) or are lost
-- ('off': nobody shares, and neither the Diplomacy panel nor an AI can switch it on). A game without the option (a
-- replay of an older build, a campaign) is left as the game's own scripts make it. The engine shares an army's overflow
-- only while its brain's SetResourceSharing is on (sim/economy.cpp).
--
-- And the extractor counts of Reforged's economy panel (ours, the QoL list's "Economy panel"): every 2 seconds, each
-- army's mass extractors by tier and how many of them are upgrading, in Sync.ReforgedEconomy[army] = { t1, t2, t3,
-- up = n }. Only read from the simulation, never changed; the interface shows the focus army's (our hook of
-- /lua/UserSync.lua, /moho64ui/reforged/hud.lua).
do
    local function EconomyCounts()
        local extractors = categories.MASSEXTRACTION * categories.STRUCTURE
        local tiers = { categories.TECH1, categories.TECH2, categories.TECH3 }
        while true do
            WaitSeconds(2)
            local all = {}
            for _, brain in ArmyBrains do
                local index = brain:GetArmyIndex()
                if not brain:IsDefeated() and not ArmyIsCivilian(index) then
                    local c = { 0, 0, 0, up = 0 }
                    for _, u in brain:GetListOfUnits(extractors, false) or {} do
                        if not u.Dead and not u:IsBeingBuilt() then
                            for t = 1, 3 do
                                if EntityCategoryContains(tiers[t], u) then
                                    c[t] = c[t] + 1
                                    break
                                end
                            end
                            if u:IsUnitState('Upgrading') then c.up = c.up + 1 end
                        end
                    end
                    all[index] = c
                end
            end
            Sync.ReforgedEconomy = all
        end
    end

    local BeginSessionBeforeOverflow = BeginSession
    function BeginSession()
        BeginSessionBeforeOverflow()
        local options = ScenarioInfo.Options or {}
        local overflow = options.ReforgedOverflow
        if options.ReforgedMode == 'vanilla' then overflow = nil end  -- (a Vanilla game: the game's own sharing)
        if overflow == 'on' or overflow == 'off' then
            local on = overflow == 'on'
            if not on then
                local AIBrain = import('/lua/aibrain.lua').AIBrain
                local SetSharing = AIBrain.SetResourceSharing
                AIBrain.SetResourceSharing = function(self, value) return SetSharing(self, false) end
            end
            for _, brain in ArmyBrains do
                if not ArmyIsCivilian(brain:GetArmyIndex()) then brain:SetResourceSharing(on) end
            end
            LOG("Reforged: overflow to allies is " .. (on and "on" or "off") .. " in this game")
        end
        ForkThread(EconomyCounts)
    end
end
