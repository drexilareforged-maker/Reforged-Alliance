-- (TEST ONLY: work/bugs1/checks/run_test_u4.ps1 -SimTest restrict_u4_sim.lua joins this to a scratch copy of the
-- fixes' SimCallbacks.lua; no build has it.) [U4] (bugs1, 2026-12-11) The Unit Manager's restrictions in the
-- simulation: our fixes' simInit.lua restriction block, /moho64ui/reforged/restrictions.lua and the restrict hook of
-- /lua/sim/Unit.lua. The session's list (run_test_u4.ps1 -Restrict): GUNSHIPST3, AMPHIBIOUS, T4, ENHTELEPORT, the units
-- uel0201, ueb1103 and uel0301 by id, the original game's GAMEENDERS, and NOSUCHTHING. The interface's test
-- (restrict_u4_ui.lua) sends TestRestrictU4 once; this logs "TEST ok [sim] ..." or "TEST FAIL [sim] ..." and at the end
-- sets Sync.U4RestrictDone = the number failed. A Vanilla game (ReforgedMode 'vanilla') expects the game as it was:
-- only the old presets (T4) and the original's own names (GAMEENDERS); the rest is not known there.
do
    local DoCallbackBeforeRestrictTest = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestRestrictU4' then return DoCallbackBeforeRestrictTest(name, data, units) end
        if ScenarioInfo.U4RestrictStarted then return end
        ScenarioInfo.U4RestrictStarted = true
        ForkThread(function()
            local vanilla = (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla'
            local failed = 0
            local function check(what, got, want)
                if got == want then
                    LOG("TEST ok   [sim] " .. what)
                else
                    failed = failed + 1
                    LOG("TEST FAIL [sim] " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
                end
            end
            local function R(reforged, plain) if vanilla then return plain end return reforged end
            local SU = import('/lua/sim/ScenarioUtilities.lua')
            local spawned = 0
            local function Spawn(bp, army)
                local p = SU.GetMarker('ARMY_' .. army).position
                spawned = spawned + 1
                local x, z = p[1] + 20 + math.mod(spawned, 5) * 12, p[3] + 20 + math.floor(spawned / 5) * 12
                return CreateUnitHPR(bp, army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            end
            local function Of(army, bp)
                local out = {}
                for _, u in GetArmyBrain(army):GetListOfUnits(categories.ALLUNITS, false) or {} do
                    if not u.Dead and not u:BeenDestroyed() and u:GetBlueprint().BlueprintId == bp then table.insert(out, u) end
                end
                return out
            end
            LOG("TEST note: [sim] the restriction story starts, a " .. (vanilla and "Vanilla" or "Reforged") .. " game")

            -- 1. presets: T3 gunships gone from the T3 air factory, the strategic bomber still there
            local air = Spawn('ueb0302', 1)
            check("preset GUNSHIPST3: the T3 air factory can't build the heavy gunship", air:CanBuild('uea0305'), R(false, true))
            check("preset GUNSHIPST3: the strategic bomber can still be built", air:CanBuild('uea0304'), true)
            local cyb = Spawn('urb0201', 1)
            check("preset AMPHIBIOUS: no amphibious tank (url0203)", cyb:CanBuild('url0203'), R(false, true))
            check("preset AMPHIBIOUS: the T2 heavy tank (url0202) stays", cyb:CanBuild('url0202'), true)
            local eng3 = Spawn('uel0309', 1)
            check("old preset T4 (both modes): no experimental", eng3:CanBuild('uel0401'), false)
            -- 2. single units by id, and the original's GAMEENDERS (handed to the game's own BeginSession)
            local land = Spawn('ueb0101', 1)
            check("unit uel0201: the T1 land factory can't build it", land:CanBuild('uel0201'), R(false, true))
            check("unit uel0201: the scout stays", land:CanBuild('uel0101'), true)
            check("the original's GAMEENDERS: no heavy artillery (ueb2302)", eng3:CanBuild('ueb2302'), false)
            check("the original's list kept for the game's own BeginSession", table.concat((ScenarioInfo.Options or {}).RestrictedCategories or {}, ','),
                R('GAMEENDERS', 'GAMEENDERS'))
            -- 3. the upgrade chain: T1 extractor by id, so the T2 and T3 extractors too; the T2 power generator stays
            local eng1 = Spawn('uel0105', 1)
            check("unit ueb1103: the T1 engineer can't build the T1 extractor", eng1:CanBuild('ueb1103'), R(false, true))
            check("upgrade chain: the T3 engineer can't build the T2 extractor", eng3:CanBuild('ueb1202'), R(false, true))
            check("upgrade chain: nor the T3 extractor", eng3:CanBuild('ueb1302'), R(false, true))
            check("upgrade chain: the T2 power generator stays", eng3:CanBuild('ueb1201'), true)
            -- ready-fitted support commanders go with their plain one
            local gate = Spawn('ueb0304', 1)
            check("unit uel0301: the gate can't build the support commander", gate:CanBuild('uel0301'), R(false, true))
            if not vanilla then
                check("unit uel0301: nor a ready-fitted one (uel0301_rf_eco)", gate:CanBuild('uel0301_rf_eco'), false)
                check("unit uel0301: the restricted list holds uel0301_rf_combat", (ScenarioInfo.ReforgedRestricted or {}).uel0301_rf_combat, true)
            end
            -- 4. an extractor placed by the test (as one given by an ally) can't be upgraded into a restricted one
            local mex = Spawn('ueb1103', 1)
            WaitTicks(2)
            IssueUpgrade({ mex }, 'ueb1202')
            WaitSeconds(3)
            local t2 = table.getn(Of(1, 'ueb1202'))
            check("upgrade refused: no T2 extractor 3 s after the order", t2 > 0, R(false, true))
            check("upgrade refused: the T1 extractor is still there", not mex.Dead and not mex:BeenDestroyed(), true)
            check("upgrade refused: it is not upgrading", not mex.Dead and mex:IsUnitState('Upgrading') or false, R(false, true))
            -- 5. the commander's teleporter: restricted, with its removal step; ordered anyway, nothing happens
            local restricted = import('/lua/sim/simuistate.lua').ReforgedEnhancementRestriction() or {}
            local set = {}
            for _, e in restricted do set[e] = true end
            check("ENHTELEPORT: Teleporter restricted", set.Teleporter or false, R(true, false))
            check("ENHTELEPORT: its removal step too", set.TeleporterRemove or false, R(true, false))
            local acu = Of(1, 'uel0001')[1]
            check("the player's commander found", acu ~= nil, true)
            if acu and not vanilla then
                IssueClearCommands({ acu })
                IssueScript({ acu }, { TaskName = 'EnhanceTask', Enhancement = 'Teleporter' })
                WaitSeconds(3)
                check("ENHTELEPORT: the commander did not start the teleporter", acu:IsUnitState('Enhancing') or acu:HasEnhancement('Teleporter'), false)
            end
            -- 6. the Reforged list itself: 93 presets, each key once, each one resolves
            if not vanilla then
                local RM = import('/moho64ui/reforged/restrictions.lua')
                local list = RM.PresetList()
                check("93 presets", table.getn(list), 93)
                local keys, dup, empty, errs = {}, 0, {}, 0
                for _, p in list do
                    if keys[p.key] then dup = dup + 1 end
                    keys[p.key] = true
                    local ok, r = pcall(RM.Resolve, { p.key }, {})
                    if not ok then
                        errs = errs + 1
                        LOG("TEST note: [sim] preset " .. p.key .. " raised " .. tostring(r))
                    elseif table.getn(r.ids) == 0 and table.getn(r.enh) == 0 then
                        table.insert(empty, p.key)
                    end
                end
                check("each preset key once", dup, 0)
                check("no preset raises an error", errs, 0)
                LOG("TEST note: [sim] presets with nothing in this game: " .. table.concat(empty, ", "))
                check("at most 4 presets empty in this game", table.getn(empty) <= 4, true)
                local r = RM.Resolve({ 'MEX' }, {})
                check("MEX: 12 extractors (4 factions x 3)", table.getn(r.ids), 12)
                r = RM.Resolve({ 'NOSUCHTHING', 'Teleporter' }, {})
                check("an unknown name is reported", r.unknown[1], 'NOSUCHTHING')
                check("an enhancement by name", table.concat(r.enh, ','), 'Teleporter,TeleporterRemove')
            end
            LOG("TEST note: [sim] the restriction story is over: " .. failed .. " failed")
            Sync.U4RestrictDone = failed
        end)
    end
end
