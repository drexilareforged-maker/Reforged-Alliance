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

    -- [U4] (bugs1, 2026-12-11; F-ui-137, F-sim-432 to 435) A Reforged game takes the launcher's Unit Manager list:
    -- 93 presets, single units by blueprint id and enhancement names, resolved by /moho64ui/reforged/restrictions.lua
    -- (with the upgrade chain) and given to every army; the enhancements through the game's own RestrictEnhancements
    -- (the build menus leave them out, and Reforged's enhancement task refuses them); ScenarioInfo.ReforgedRestricted
    -- keeps the units for the start check of our restrict hook (/lua/sim/Unit.lua). Names of the original game's own
    -- list that are not ours still go to the game's BeginSession. A Vanilla game: below, as before.
    local GameBeginSession = BeginSession
    local function ReforgedRestrictions(options, chosen)
        local known = import('/lua/ui/lobby/restrictedUnitsData.lua').restrictedUnits
        local R = import('/moho64ui/reforged/restrictions.lua')
        local theirs, mine = {}, {}
        for _, name in chosen do
            if type(name) == 'string' and known[name] and not R.Preset(name) then
                table.insert(theirs, name)
            else
                table.insert(mine, name)
            end
        end
        options.SC64Restricted = chosen
        options.RestrictedCategories = theirs
        GameBeginSession()
        if not mine[1] then return end
        local r = R.Resolve(mine, known)
        if r.category then
            for index, _ in ListArmies() do
                AddBuildRestriction(index, r.category)
            end
        end
        ScenarioInfo.ReforgedRestricted = r.units
        if r.enh[1] then import('/lua/ScenarioFramework.lua').RestrictEnhancements(r.enh) end
        for _, name in r.unknown do
            WARN("Reforged: the unit restriction " .. tostring(name) .. " is not one this game knows: left out")
        end
        LOG(string.format("Reforged: units that can't be built in this game: %s (%d kinds of units, %d of them by upgrade; %d enhancements)",
            table.concat(r.presets, ", "), table.getn(r.ids), table.getn(r.chained), table.getn(r.enh)))
    end

    function BeginSession()
        local options = ScenarioInfo.Options or {}
        local chosen, ours = options.RestrictedCategories, {}
        if type(chosen) == 'table' and options.ReforgedMode ~= 'vanilla' then  -- [U4] (above)
            return ReforgedRestrictions(options, chosen)
        end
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

    -- [m28] (2026-12-29) The built-in M28 asks which units this game forbids: ScenarioInfo.M28Restricted[lower-case unit id] = true,
    -- the lobby's choice in both modes, ours and the game's own names. Only in a game with that mod: nothing is made in any other.
    for _, m in __active_mods or {} do
        if m.uid == '7b0d2c54-1f7e-4c1b-9a35-m28reforged332' then
            local BeginSessionBeforeM28 = BeginSession
            function BeginSession()
                BeginSessionBeforeM28()
                local units = {}
                for id in ScenarioInfo.ReforgedRestricted or {} do units[id] = true end
                local vanilla = (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla'
                local presets = vanilla and MakePresets() or {}
                local known = import('/lua/ui/lobby/restrictedUnitsData.lua').restrictedUnits
                local function Add(cat)
                    for _, id in cat and EntityCategoryGetUnitList(cat) or {} do units[string.lower(id)] = true end
                end
                for _, name in (ScenarioInfo.Options or {}).SC64Restricted or {} do
                    if presets[name] then
                        Add(presets[name])
                    elseif known[name] and (vanilla or not import('/moho64ui/reforged/restrictions.lua').Preset(name)) then
                        for _, cat in known[name].categories do Add(categories[cat]) end
                    end
                end
                ScenarioInfo.M28Restricted = units
                LOG("SupCom 64: M28: " .. table.getsize(units) .. " kinds of units can't be built in this game")
            end
            break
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
-- up = n, idle = { the tech 1, the tech 2 ones not upgrading: entity ids } }. Only read from the simulation, never changed; the interface shows the focus army's (our hook of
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
                    local c = { 0, 0, 0, up = 0, idle = { {}, {} } }
                    for _, u in brain:GetListOfUnits(extractors, false) or {} do
                        if not u.Dead and not u:IsBeingBuilt() then
                            local upgrading = u:IsUnitState('Upgrading')
                            for t = 1, 3 do
                                if EntityCategoryContains(tiers[t], u) then
                                    c[t] = c[t] + 1
                                    if t < 3 and not upgrading then table.insert(c.idle[t], u:GetEntityId()) end
                                    break
                                end
                            end
                            if upgrading then c.up = c.up + 1 end
                        end
                    end
                    all[index] = c
                end
            end
            Sync.ReforgedEconomy = ReforgedSeenHere(all)  -- ([ui3] what this client's player may see: below)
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

-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-063) The figures of Reforged's score board's mass and energy columns: every
-- second, each army's average over the last second of its income with reclaim left out, its spending, and what it has
-- stored and can store, in Sync.ReforgedBoard[army] = { mi, mo, ms, mm, ei, eo, es, em } (a second's mass in, out,
-- stored, storage; then energy). From the army's own statistics (the engine's: produced and consumed since the game
-- began, reclaimed since the game began, stored, storage); only read, never changed. The interface shows its player's
-- and allies' (every army's to a watcher and in a replay: /moho64ui/reforged/hud.lua). Not in a Vanilla game.
-- What a player may see: while the game goes on, a player's interface is sent the figures of its own army and its
-- allies alone; a watcher, a replay and, once the game is over, every player get every army's (ReforgedSeenHere; the
-- extractor counts above go the same way). GetFocusArmy is this client's own and no part of the game: the Sync table
-- goes to this client's interface alone, so every client's simulation stays the same (the beats' check leaves the Lua
-- heap out).
function ReforgedSeenHere(all)
    local focus = GetFocusArmy()
    if focus == -1 or SessionIsReplay() or IsGameOver() then return all end
    local seen = {}
    for index, v in all do
        if index == focus or IsAlly(focus, index) then seen[index] = v end
    end
    return seen
end

do
    local function Stat(brain, name)
        local s = brain:GetArmyStat(name, 0.0)
        return s and s.Value or 0
    end
    local function BoardFigures()
        local last = {}
        while true do
            WaitSeconds(1)
            local now = GetGameTimeSeconds()
            local all = {}
            for _, brain in ArmyBrains do
                local index = brain:GetArmyIndex()
                if not ArmyIsCivilian(index) then
                    local c = {
                        mp = Stat(brain, 'Economy_TotalProduced_Mass'), mc = Stat(brain, 'Economy_TotalConsumed_Mass'),
                        mr = Stat(brain, 'Economy_Reclaimed_Mass'),
                        ep = Stat(brain, 'Economy_TotalProduced_Energy'), ec = Stat(brain, 'Economy_TotalConsumed_Energy'),
                        er = Stat(brain, 'Economy_Reclaimed_Energy'), t = now,
                    }
                    local p = last[index]
                    local dt = p and (now - p.t) or 0
                    local f = {
                        ms = Stat(brain, 'Economy_Stored_Mass'), mm = Stat(brain, 'Economy_MaxStorage_Mass'),
                        es = Stat(brain, 'Economy_Stored_Energy'), em = Stat(brain, 'Economy_MaxStorage_Energy'),
                        mi = 0, mo = 0, ei = 0, eo = 0,
                    }
                    if dt > 0 then
                        f.mi = math.max(0, (c.mp - p.mp) - (c.mr - p.mr)) / dt
                        f.mo = math.max(0, c.mc - p.mc) / dt
                        f.ei = math.max(0, (c.ep - p.ep) - (c.er - p.er)) / dt
                        f.eo = math.max(0, c.ec - p.ec) / dt
                    end
                    last[index] = c
                    all[index] = f
                end
            end
            Sync.ReforgedBoard = ReforgedSeenHere(all)
        end
    end

    local BeginSessionBeforeBoard = BeginSession
    function BeginSession()
        BeginSessionBeforeBoard()
        if (ScenarioInfo.Options or {}).ReforgedMode ~= 'vanilla' then ForkThread(BoardFigures) end
    end
end

-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-062) The figures of Reforged's mass fabricator panel: every second, for each army
-- the interface may be told of (ReforgedSeenHere above: its own and its allies' while it plays, every army's to a watcher,
-- in a replay and after the game), Sync.ReforgedFabs[army] = { on, off, need, use, mass }: how many of its finished mass
-- fabricators run and how many are switched off (the production switch, script bit RULEUTC_ProductionToggle set, or paused by the
-- economy rule: ReforgedFabState 'off'), the
-- energy a second they would all draw (their blueprints' own figure), what the running ones draw now and the mass they
-- make now (both scaled by what the economy gives them). Only read, never changed. Not in a Vanilla game.
do
    local function FabFigures()
        local fabs = categories.MASSFABRICATION
        while true do
            WaitSeconds(1)
            local want = {}
            for _, brain in ArmyBrains do
                local index = brain:GetArmyIndex()
                if not ArmyIsCivilian(index) then want[index] = true end
            end
            local all = {}
            for index, _ in ReforgedSeenHere(want) do
                local c = { on = 0, off = 0, need = 0, use = 0, mass = 0 }
                for _, u in ArmyBrains[index]:GetListOfUnits(fabs, false) or {} do
                    if not u.Dead and not u:IsBeingBuilt() then
                        local bp = u:GetBlueprint()
                        c.need = c.need + ((bp.Economy and bp.Economy.MaintenanceConsumptionPerSecondEnergy) or 0)
                        if u:GetScriptBit('RULEUTC_ProductionToggle') or u.ReforgedFabState == 'off' then
                            c.off = c.off + 1
                        else
                            c.on = c.on + 1
                            local got = u:GetResourceConsumed() or 0
                            c.use = c.use + u:GetConsumptionPerSecondEnergy() * got
                            c.mass = c.mass + u:GetProductionPerSecondMass() * got
                        end
                    end
                end
                all[index] = c
            end
            Sync.ReforgedFabs = all
        end
    end

    local BeginSessionBeforeFabs = BeginSession
    function BeginSession()
        BeginSessionBeforeFabs()
        if (ScenarioInfo.Options or {}).ReforgedMode ~= 'vanilla' then ForkThread(FabFigures) end
    end
end

-- [looks3] (2026-12-19, PR-63 "T1 storages do not look fuller") The original's storages (the tier 1 mass and energy storage
-- of each faction and a few others, eight scripts) slide a bone of their model by how full the army's storage is:
-- CreateStorageManip(unit, bone, 'MASS' or 'ENERGY', minX, minY, minZ, maxX, maxY, maxZ) puts the bone at the first
-- offset with nothing stored and at the second with the storage full (UEF energy storage: its block sinks 0.7 when empty).
-- The engine here made no such manipulator (the call did nothing), so the buildings never changed. This makes one from a
-- slider, set again every half second from the army's stored ratio (both game modes: it is the original's own look).
-- [fix-air] (2026-12-21, PR-63 again: "the storages move, but how full they look does not match what is stored") The
-- scripts' offsets are in WORLD units (0.3 to 0.8 in all eight, whatever the model's UniformScale, which runs from 0.05
-- to 0.375): the first slider here counted them in model units, so each bone moved 3 to 20 times too little (UEF energy
-- 0.087 instead of 0.6, Seraphim mass 0.037 instead of 0.75) and the storages hardly changed between empty and full.
do
    function CreateStorageManip(unit, bone, resource, x0, y0, z0, x1, y1, z1)
        local slider = CreateSlider(unit, bone)
        slider:SetWorldUnits(true)
        slider:SetSpeed(1.5)
        local brain = unit:GetAIBrain()
        unit:ForkThread(function()
            local last = -1
            -- (the engine's own wait, which looks at the unit, the slider and the ratio as this loop does and comes back only
            -- when there is something to do: src/sim/script_natives.cpp. Only while WaitTicks is the engine's own; the wait
            -- itself looks at every turn whether the functions these lines call still are, and hands the turn back if not.
            -- No `or {}` here: this runs once per storage, and with MOHO64_NO_REMASTERED=1 each would make a table more.)
            local Remastered = rawget(_G, 'Remastered'); local WaitStorage = Remastered and Remastered.WaitStorage
            while not unit.Dead and not slider:BeenDestroyed() do
                local ratio = brain:GetEconomyStoredRatio(resource) or 0
                if ratio < 0 then ratio = 0 elseif ratio > 1 then ratio = 1 end
                if math.abs(ratio - last) > 0.01 then
                    last = ratio
                    slider:SetGoal(x0 + (x1 - x0) * ratio, y0 + (y1 - y0) * ratio, z0 + (z1 - z0) * ratio)
                end
                local wait = WaitTicks
                if WaitStorage and WaitStorage(wait) then WaitStorage(5, unit, slider, brain, resource, last) else wait(5) end
            end
        end)
        return slider
    end
end

-- [loudai2] (2026-12-20) The LOUD AI (ours, adapted from the LOUD project's AI with its developer's permission; the AI is
-- /moho64ui/loud/). Its brains are made in the armies' set-up (aibrain.lua's hook); what it needs of the whole game
-- (teams, the mass points, the cheat set-up) is done here, once the game's BeginSession has put the armies and their
-- alliances in place. Nothing when no army plays the LOUD AI.
do
    local BeginSessionBeforeLoud = BeginSession
    function BeginSession()
        BeginSessionBeforeLoud()
        if ScenarioInfo.LoudBrains then
            local ok, why = pcall(function() import('/moho64ui/loud/setup.lua').Run() end)
            if not ok then WARN("SupCom 64: the LOUD AI's start-up failed: " .. tostring(why)) end
        end
    end
end

-- [fix-transport] (2026-12-23; a player's map "20x20 White Fire 8v8" did not start: its save places a DALK003, a unit of
-- another version of the game; CreateUnitHPR stops at an id it does not know, the error goes up through the map's OnPopulate
-- and the session ends before it begins.) As the session begins, before the map's own scripts run, the units and props this
-- game does not have are taken out of the map's lists (Scenario.Armies, every group in them, wreckage too, and
-- Scenario.Props), so InitializeArmies, CreateArmyGroup, CreatePlatoons, CreateProps and all that read them place the rest;
-- one log line names what was left out. The same for a map's script that makes such a unit or prop itself in OnPopulate or
-- OnStart: the call gives back nothing (nil) instead of ending the game. Only while the session begins: afterwards the
-- calls are the game's own again. Both modes: a map without unknown ids starts exactly as before.
do
    local function Known(id)
        return type(id) == 'string' and (__blueprints[id] or __blueprints[string.lower(id)]) and true or false
    end
    local function Note(left, id)
        id = tostring(id)
        local key = string.lower(id)  -- (ids have no case: DALK003 and dalk003 are one)
        if not left[key] then table.insert(left, id) end
        left[key] = (left[key] or 0) + 1
    end
    local function Text(left)
        local t = {}
        for i, id in ipairs(left) do
            local n = left[string.lower(id)]
            t[i] = id .. (n > 1 and ' (' .. n .. ' times)' or '')
        end
        return table.concat(t, ', ')
    end
    local function Prune(node, left)
        if type(node) ~= 'table' or type(node.Units) ~= 'table' then return end
        local out = {}
        for name, data in pairs(node.Units) do
            if type(data) == 'table' then
                if data.type == 'GROUP' then
                    Prune(data, left)
                elseif not Known(data.type) then
                    table.insert(out, name)
                    Note(left, data.type)
                end
            end
        end
        for _, name in ipairs(out) do node.Units[name] = nil end
    end

    -- the calls a map's script makes units and props with, and which argument is the id
    local Calls = { CreateUnit = 1, CreateUnit2 = 1, CreateUnitHPR = 1, CreatePropHPR = 1, CreateProp = 2 }

    local BeginSessionBeforeUnknown = BeginSession
    function BeginSession()
        local scenario, left = rawget(_G, 'Scenario'), {}
        if type(scenario) == 'table' then
            for _, army in pairs(scenario.Armies or {}) do
                if type(army) == 'table' then Prune(army.Units, left) end
            end
            if type(scenario.Props) == 'table' then
                local out = {}
                for name, data in pairs(scenario.Props) do
                    if type(data) == 'table' and not Known(data.prop) then
                        table.insert(out, name)
                        Note(left, data.prop)
                    end
                end
                for _, name in ipairs(out) do scenario.Props[name] = nil end
            end
        end
        if left[1] then WARN("SupCom 64: the map places units this game does not have, left out: " .. Text(left)) end

        local own, called = {}, {}
        for name, at in pairs(Calls) do
            local call, at = rawget(_G, name), at
            if call then
                own[name] = call
                rawset(_G, name, function(...)
                    local id = arg[at]
                    if type(id) == 'string' and not Known(id) then
                        if not called[string.lower(id)] then
                            WARN("SupCom 64: the map's script makes a unit or prop this game does not have, left out: " .. id)
                        end
                        Note(called, id)
                        return nil
                    end
                    return call(unpack(arg))
                end)
            end
        end
        BeginSessionBeforeUnknown()
        for name, call in pairs(own) do rawset(_G, name, call) end
    end
end

-- [campcap] (TODO 114, 2026-12-26, players' wish) The player's own unit limit in a campaign operation, as chosen in Options >
-- Gameplay ("Unit Limit in Campaign Operations"): the original gives every army 500 and an operation's script then sets some of
-- the others', never the player's. Only the player's army; nothing when it stands on the original's 500. Both modes.
do
    local BeginSessionBeforeCampaignUnits = BeginSession
    function BeginSession()
        BeginSessionBeforeCampaignUnits()
        local units = tonumber((ScenarioInfo.Options or {}).ReforgedCampaignUnits)
        if not units or units <= 500 then return end
        for index, name in ListArmies() do
            local setup = (ScenarioInfo.ArmySetup or {})[name]
            if setup and setup.Human then SetArmyUnitCap(setup.ArmyIndex or index, math.min(units, 8000)) end
        end
    end
end
