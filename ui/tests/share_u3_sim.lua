-- (TEST ONLY: work/bugs1/checks/run_test_u3.ps1 -SimTest share_u3_sim.lua joins this to a scratch copy of the fixes'
-- SimCallbacks.lua; no build has it.) [U3] (bugs1, 2026-12-11) Share on defeat's choices, the unit cap on defeat and the
-- give rule, in the simulation (our fixes' aibrain.lua part 3, SimCallbacks.lua's give guard, the share hooks). The
-- interface's test (share_u3_ui.lua) sends TestShareU3 once; this then runs the whole story in a thread of the
-- simulation, each case's lobby option set just before it (test only), and logs "TEST ok [sim] ..." or
-- "TEST FAIL [sim] ..."; at the end Sync.U3ShareDone = the number failed. Eight armies (run_test_u3.ps1 -Eight): 1 the
-- player (UEF), 2-4 its allies, 5-8 the enemies (Aeon or Cybran Easy AIs, so the UEF units counted below are only the
-- test's). Cheats on (OkayToMessWithArmy lets the gifts of the AIs' armies through). In a Vanilla game (ReforgedMode
-- 'vanilla') the same story, with the game's own outcome expected: nothing kept back, nothing marked, nothing handed
-- over, every cap set back to the starting one.
do
    local DoCallbackBeforeShareTest = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestShareU3' then return DoCallbackBeforeShareTest(name, data, units) end
        if ScenarioInfo.U3ShareStarted then return end
        ScenarioInfo.U3ShareStarted = true
        ForkThread(function()
            local options = ScenarioInfo.Options
            local vanilla = options.ReforgedMode == 'vanilla'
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
            -- (at army `near`'s start, else its own: what is lent and checked 20 s after a defeat sits at the player's start,
            --  since the original KillArmy ends a defeated army's commander then, and its death blast clears its own start)
            local function Spawn(bp, army, dx, dz, near)
                local p = SU.GetMarker('ARMY_' .. (near or army)).position
                local x, z = p[1] + (dx or 0), p[3] + (dz or 0)
                return CreateUnitHPR(bp, army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
            end
            local function Of(army, bp)
                local out = {}
                for _, u in GetArmyBrain(army):GetListOfUnits(categories.ALLUNITS, false) or {} do
                    if not u.Dead and not u:BeenDestroyed() and u:GetBlueprint().BlueprintId == bp then table.insert(out, u) end
                end
                return out
            end
            local function Count(army, bp) return table.getn(Of(army, bp)) end
            local function Give(from, to, list) DoCallback('GiveUnitsToPlayer', { From = from, To = to }, list) end
            local function Mark(army, bp) local u = Of(army, bp)[1]; return u and u.ReforgedGiver end
            local function Defeat(army, share, cap)
                options.ReforgedShare, options.ReforgedCapShare = share, cap
                GetArmyBrain(army):OnDefeat()
                WaitTicks(2)
            end
            LOG("TEST note: [sim] the share story starts, a " .. (vanilla and "Vanilla" or "Reforged") .. " game")

            -- 1. The give rule: 'nobuilders' keeps the engineer, gives the scout (marked 2); 'none' keeps all; 'all' gives
            options.ReforgedGive = 'nobuilders'
            local eng, scout = Spawn('uel0105', 2, 12, 0, 1), Spawn('uel0101', 2, 14, 0, 1)
            Give(2, 1, { eng, scout })
            check("give, any but builders: the scout goes", Count(1, 'uel0101'), 1)
            check("give, any but builders: the engineer stays", Count(1, 'uel0105'), R(0, 1))
            check("give: the scout given is marked with its giver, army 2", Mark(1, 'uel0101'), R(2, nil))
            options.ReforgedGive = 'none'
            local aa = Spawn('uel0104', 2, 16, 0)
            Give(2, 1, { aa })
            check("give, none: the anti-air stays", Count(2, 'uel0104'), R(1, 0))
            options.ReforgedGive = 'all'
            if not vanilla then Give(2, 1, Of(2, 'uel0105')) end
            check("give, any unit: the engineer goes (marked 2)", Count(1, 'uel0105') == 1 and Mark(1, 'uel0105') == R(2, nil), true)
            WaitTicks(2)

            -- 2. 'allies' with the cap kept ('none'): army 4's units, the most valuable first, to the player (a human
            --    first) until its cap is full, the rest to the next teammate; what 4 lent (a bot to 3) stays, unmarked
            local titan = Spawn('uel0303', 4, 10, 0)
            Spawn('uel0201', 4, 12, 0); Spawn('uel0201', 4, 14, 0)
            Give(4, 3, { Spawn('uel0106', 4, 16, 0) })
            check("allies: the bot army 4 lent is marked 4", Mark(3, 'uel0106'), R(4, nil))
            SetArmyUnitCap(1, GetArmyUnitCostTotal(1) + 1)
            Defeat(4, 'allies', 'none')
            check("allies: the most valuable (a Titan) goes to the player", Count(1, 'uel0303'), R(1, 0))
            check("allies: the player's cap full, the tanks go to the next teammate", Count(2, 'uel0201') + Count(3, 'uel0201'), R(2, 0))
            check("allies: none of the tanks to the player (its cap)", Count(1, 'uel0201'), 0)
            check("allies: the bot lent stays with army 3, unmarked", Count(3, 'uel0106') == 1 and Mark(3, 'uel0106') == nil, true)
            check("allies, cap kept: army 2's cap unchanged", GetArmyUnitCap(2), 1000)
            check("the player's cap (Vanilla: set back to the starting one)", GetArmyUnitCap(1) == 1000, vanilla)
            SetArmyUnitCap(1, 1000)

            -- 3. 'untildeath', cap 'allies': what 3 borrowed (artillery from 1) goes back at once; 20 s later what it lent
            --    (a T2 anti-air with 1) and its wall die; its cap shared between 1 and 2 (+500 each)
            Give(1, 3, { Spawn('uel0103', 1, 10, 6) })
            Give(3, 1, { Spawn('uel0205', 3, 14, 6, 1) })
            Spawn('ueb5101', 3, 20, 20)
            check("until death: army 3 holds the artillery borrowed from 1", Count(3, 'uel0103'), 1)
            Defeat(3, 'untildeath', 'allies')
            local t3 = GetGameTimeSeconds()
            check("until death: the artillery is back with its giver at once", Count(1, 'uel0103'), R(1, 0))
            check("cap allies: the player's cap +500", GetArmyUnitCap(1), R(1500, 1000))
            check("cap allies: army 2's cap +500", GetArmyUnitCap(2), R(1500, 1000))
            check("cap allies: an enemy's cap unchanged", GetArmyUnitCap(5), 1000)

            -- 4. 'partial', cap kept: what 2 borrowed (a missile launcher from 1) goes back; its factory and its point
            --    defence go to 1; its T2 tank stays (destroyed 20 s later); 20 s later the scout it lent dies, the engineer
            --    it lent stays (unmarked)
            Give(1, 2, { Spawn('uel0111', 1, 10, -6) })
            Spawn('ueb0101', 2, -20, -20); Spawn('ueb2101', 2, -30, -20); Spawn('uel0202', 2, 12, -6)
            Defeat(2, 'partial', 'none')
            local t2 = GetGameTimeSeconds()
            check("partial: the missile launcher back with its giver", Count(1, 'uel0111'), R(1, 0))
            check("partial: the factory to the player", Count(1, 'ueb0101'), R(1, 0))
            check("partial: the point defence to the player", Count(1, 'ueb2101'), R(1, 0))
            check("partial: the T2 tank not handed over", Count(1, 'uel0202'), 0)
            check("partial: the engineer it lent is no longer marked", Mark(1, 'uel0105'), nil)

            -- 5. 'traitors' won otherwise than by the commanders: army 8's units to the army that last killed one of
            --    its units (the player)
            local killer = Spawn('uel0201', 1, 0, 30)
            local victim = Spawn('uel0101', 8, 30, 0)
            Spawn('uel0307', 8, 32, 0)
            WaitTicks(1)
            victim:Kill(killer, 'Normal', 0)
            WaitTicks(2)
            local victory = options.Victory
            options.Victory = 'domination'
            Defeat(8, 'traitors', 'none')
            options.Victory = victory
            check("traitors (supremacy): the shield to the killer, the player", Count(1, 'uel0307'), R(1, 0))

            -- 6. 'traitors' in Assassination: army 7's commander killed by army 5 (its teammate): its units go to 5
            local aa7 = Spawn('uel0205', 7, 120, 0)
            local killer5 = Spawn('uel0201', 5, 0, 30)
            options.ReforgedShare, options.ReforgedCapShare = 'traitors', 'none'
            for _, c in GetArmyBrain(7):GetListOfUnits(categories.COMMAND, false) or {} do c:Kill(killer5, 'Normal', 0) end
            for i = 1, 100 do
                if GetArmyBrain(7):IsDefeated() then break end
                WaitTicks(1)
            end
            if not GetArmyBrain(7):IsDefeated() then GetArmyBrain(7):OnDefeat() WaitTicks(2) end
            check("traitors (assassination): the T2 anti-air to the commander's killer, army 5", Count(5, 'uel0205'), R(1, 0))

            -- 7. 'defectors', cap 'all': army 6's units to its enemies still in the game (the player alone); its cap shared
            --    among every army still in the game (1 and 5)
            Spawn('uel0304', 6, 10, 0)
            Defeat(6, 'defectors', 'all')
            check("defectors: the heavy artillery to the enemy still in the game, the player", Count(1, 'uel0304'), R(1, 0))
            check("cap all: the player's cap +500", GetArmyUnitCap(1), R(2000, 1000))
            check("cap all: army 5's cap +500", GetArmyUnitCap(5), R(1500, 1000))

            -- 8. 20 s after 3's and 2's defeats: what they lent died (until death: all; partial: all but structures and
            --    engineers), 3's wall too
            while GetGameTimeSeconds() < math.max(t3, t2) + 21 do WaitTicks(5) end
            check("until death: the T2 anti-air army 3 lent died with it", Count(1, 'uel0205'), R(0, 1))
            check("until death: army 3's wall destroyed", Count(3, 'ueb5101'), R(0, 1))
            check("partial: the scout army 2 lent died with it", Count(1, 'uel0101'), R(0, 1))
            check("partial: the engineer army 2 lent stays", Count(1, 'uel0105'), 1)
            check("the game goes on (two teams left)", IsGameOver(), false)
            LOG("TEST note: [sim] the share story is over, " .. failed .. " failed")
            Sync.U3ShareDone = failed
        end)
    end
end
