-- (TEST ONLY: work/bugs1/checks/run_test_u5.ps1 -SimTest u5_sim.lua joins this to a scratch copy of the fixes'
-- SimCallbacks.lua; no build has it.) [U5] (bugs1, 2026-12-11) The simulation's half of the U5 checks (gifts of units,
-- the queued gift, the team recall vote). The interface's test (u5_ui.lua) sends the TestU5... callbacks below, which
-- set things up the way a test needs (units, caps, command sources, the recall's times; no cheats needed: test-only
-- callbacks) and check the simulation's state, each check logging "TEST ok   [sim] ..." or "TEST FAIL [sim] ...";
-- TestU5Done sets Sync.U5SimFailed = the number failed.
do
    local SU = import('/lua/sim/ScenarioUtilities.lua')
    local failed = 0
    local function check(what, got, want)
        if got == want then
            LOG("TEST ok   [sim] " .. what)
        else
            failed = failed + 1
            LOG("TEST FAIL [sim] " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
        end
    end
    local function Vanilla() return (ScenarioInfo.Options or {}).ReforgedMode == 'vanilla' end
    local function R(reforged, plain) if Vanilla() then return plain end return reforged end
    local function Alive(u) return u and not u.Dead and not u:BeenDestroyed() end
    local Named = {}      -- the units a step made or found, by name
    local spawned = 0
    local function Spawn(bp, army)
        local p = SU.GetMarker('ARMY_' .. army).position
        spawned = spawned + 1
        local x, z = p[1] + 14 + math.mod(spawned, 4) * 8, p[3] + 14 + math.mod(math.floor(spawned / 4), 4) * 8
        return CreateUnitHPR(bp, army, x, GetTerrainHeight(x, z), z, 0, 0, 0)
    end
    local function Of(army, bp)
        local out = {}
        for _, u in GetArmyBrain(army):GetListOfUnits(categories.ALLUNITS, false) or {} do
            if Alive(u) and u:GetBlueprint().BlueprintId == bp then table.insert(out, u) end
        end
        return out
    end
    local function N(army, bp) return table.getn(Of(army, bp)) end
    -- whether each unit of a named list is still alive and its army's
    local function Kept(name, army)
        local n = 0
        for _, u in Named[name] or {} do
            if Alive(u) and u:GetArmy() == army then n = n + 1 end
        end
        return n
    end
    local function Recall() return import('/moho64ui/reforged/recall_sim.lua') end
    local function Logged(pattern)
        for _, line in Recall().State.log do
            if string.find(line, pattern) then return true end
        end
        return false
    end

    local Steps = {}
    -- { army, bp, count, name }
    Steps.TestU5Spawn = function(d)
        Named[d.name] = Named[d.name] or {}
        for i = 1, d.count or 1 do table.insert(Named[d.name], Spawn(d.bp, d.army)) end
    end
    -- { army }: an engineer starts a tech 1 power generator; the unfinished one is Named.unfinished
    Steps.TestU5Unfinished = function(d)
        local eng = Spawn('uel0105', d.army)
        Named.builder = { eng }
        local p = eng:GetPosition()
        IssueBuildMobile({ eng }, { p[1] + 6, p[2], p[3] }, 'ueb1101', {})
        ForkThread(function()
            WaitSeconds(2)
            Named.unfinished = {}
            for _, u in Of(d.army, 'ueb1101') do
                if u:GetFractionComplete() < 1 then table.insert(Named.unfinished, u) end
            end
            LOG("TEST note: [sim] unfinished power generators of army " .. d.army .. ": " .. table.getn(Named.unfinished))
        end)
    end
    -- { army, room }: the army's unit cap set to what it has plus `room`
    Steps.TestU5Cap = function(d)
        local have = table.getn(GetArmyBrain(d.army):GetListOfUnits(categories.ALLUNITS, false) or {})
        SetArmyUnitCap(d.army, have + d.room)
        LOG(string.format("TEST note: [sim] army %d: %d units, cap %d", d.army, have, GetArmyUnitCap(d.army)))
    end
    -- { From, To, Pick = { names } }: the game's GiveUnitsToPlayer with those units, as a changed interface could send
    -- it (the whole DoCallback, the checks included), under this sender's command source
    Steps.TestU5Give = function(d)
        local list = {}
        for _, name in d.Pick or {} do
            for _, u in Named[name] or {} do table.insert(list, u) end
        end
        DoCallback('GiveUnitsToPlayer', { From = d.From, To = d.To }, list)
    end
    -- { name, dx }: the named units sent off (a move order), so that a queued gift waits behind it
    Steps.TestU5Order = function(d)
        for _, u in Named[d.name] or {} do
            local p = u:GetPosition()
            IssueMove({ u }, { p[1] + (d.dx or 30), p[2], p[3] })
        end
    end
    -- { StartIn, Mine, Team, Open }: the recall's times for the test (StartIn: seconds from now)
    Steps.TestU5Rules = function(d)
        local rules = Recall().Rules
        rules.Start = GetGameTimeSeconds() + (d.StartIn or 0)
        rules.Mine, rules.Team, rules.Open = d.Mine or rules.Mine, d.Team or rules.Team, d.Open or rules.Open
        LOG(string.format("TEST note: [sim] recall times: start %.0f, mine %d, team %d, open %d", rules.Start, rules.Mine, rules.Team, rules.Open))
    end
    -- { armies, on }: this client's command source (0) may command those armies too (or not)
    Steps.TestU5Sources = function(d)
        for _, a in d.armies or {} do SetCommandSource(a - 1, 0, d.on ~= false) end
        LOG("TEST note: [sim] this client's source now commands armies " .. table.concat((function() local s = {} for k, v in d.armies or {} do s[k] = tostring(v) end return s end)(), ', ') .. (d.on == false and " no more" or " too"))
    end
    Steps.TestU5Defeat = function(d)
        ArmyBrains[d.army]:OnDefeat()
    end
    -- { army, bp }: the units of that type the army has now, as Named[name]
    Steps.TestU5Find = function(d)
        Named[d.name] = Of(d.army, d.bp)
    end

    local Checks = {}
    Checks.gift = function()
        -- army 1 sent: its commander, the tech 3 and tech 2 tanks, two tech 1 tanks, the unfinished power generator, and
        -- army 4's tank; army 2 had room for 2
        check("gift: the tech 3 tank went (the most valuable first)", N(2, 'uel0303'), 1)
        check("gift: the tech 2 tank went (Vanilla: the commander, first in the list, took that room)", N(2, 'uel0202'), R(1, 0))
        check("gift: the tech 1 tanks stayed (no room left)", Kept('t1', 1), R(2, 2))
        check("gift: the commander stayed with army 1", N(1, 'uel0001'), R(1, 0))
        check("gift: the unfinished power generator stayed", Kept('unfinished', 1), table.getn(Named.unfinished or {}))
        check("gift: there was an unfinished power generator", table.getn(Named.unfinished or {}) > 0, true)
        check("gift: army 4's tank in the list stayed army 4's", Kept('enemy', 4), 1)
        local marked = 0
        for _, u in Of(2, 'uel0303') do if u.ReforgedGiver == 1 then marked = marked + 1 end end
        check("gift: the given tech 3 tank is marked with its giver", marked, R(1, 0))
    end
    Checks.refused = function()
        check("refused: army 2's tank, sent by a sender that does not command army 2, stayed", Kept('ally', 2), 1)
        check("refused: tanks to an enemy stayed", Kept('t1', 1), 2)
        check("refused: no tank went to the enemy", Kept('t1', 4), 0)
    end
    Checks.dialog = function()
        check("the panel's Yes: the two tech 1 tanks are army 2's (and its own one)", N(2, 'uel0201'), 3)
        check("the panel's Yes: none left with army 1", N(1, 'uel0201'), 0)
    end
    Checks.queued_moving = function()
        check("queued gift: the engineer is still army 1's while it moves", Kept('eng', 1), 1)
    end
    Checks.queued_done = function()
        check("queued gift: the tech 2 engineer is army 2's at the end of its orders", N(2, 'uel0208'), 1)
        check("queued gift: none left with army 1", N(1, 'uel0208'), 0)
    end
    Checks.queued_enemy = function()
        check("queued gift to an enemy: the engineer stayed army 1's", Kept('eng2', 1), 1)
    end
    Checks.nobuilders = function()
        check("nobuilders: the tank went", N(2, 'uel0201'), 1)
        check("nobuilders: the engineer stayed", Kept('builder', 1), 1)
    end
    Checks.none = function()
        check("none: the tank stayed", Kept('t1', 1), 1)
    end
    Checks.recall_early = function()
        check("recall: asked before the start time, refused", Logged("army 1 may not ask now %(early%)"), true)
        check("recall: a vote for army 2 from a sender that does not command it, refused", Logged("army 2 from a sender that does not command it"), true)
        check("recall: army 6 with an AI ally, refused", Logged("army 6 may not ask now %(ai%)"), true)
    end
    Checks.recall_open = function()
        check("recall: army 1's vote is open for 1, 2 and 3", Logged("army 1 asks its team %(1, 2, 3%)"), true)
        check("recall: army 4's vote is open for 4 and 5", Logged("army 4 asks its team %(4, 5%)"), true)
    end
    Checks.recall_failed = function()
        check("recall: army 2's no ends army 1's vote", Logged("the vote of army 1 did not pass"), true)
        check("recall: army 1 asks again at once, refused (its own wait)", Logged("army 1 may not ask now %(mine%)"), true)
    end
    -- the commanders of `armies` leaving: still there, charging, unharmable; the armies not defeated yet
    Checks.recall_going = function()
        local team = { 1, 2, 3 }
        local marked, going, safe = 0, 0, 0
        for _, a in team do
            if ArmyBrains[a].ReforgedRecalled then marked = marked + 1 end
            for _, u in GetArmyBrain(a):GetListOfUnits(categories.COMMAND, false) or {} do
                if Alive(u) then
                    going = going + 1
                    if u.ReforgedRecalling and u.CanTakeDamage == false and u.CanBeKilled == false then safe = safe + 1 end
                end
            end
        end
        check("recall: armies 1, 2 and 3 are marked recalled", marked, 3)
        check("recall: their commanders are still there, charging", going, 3)
        check("recall: and can't be harmed", safe, 3)
        check("recall: not defeated yet", ArmyBrains[1]:IsDefeated(), false)
    end
    -- the armies out, their commanders gone without a wreck or a kill, their other units handed to nobody
    local function Out(team, what, kept)
        for _, a in team do check("recall: army " .. a .. " is defeated", ArmyBrains[a]:IsDefeated(), true) end
        local cdrs, wrecks, kills = 0, 0, false
        for _, a in team do
            cdrs = cdrs + N(a, 'uel0001')
            if ArmyBrains[a].ReforgedKilledBy then kills = true end
            local p = SU.GetMarker('ARMY_' .. a).position
            for _, prop in GetReclaimablesInRect(Rect(p[1] - 6, p[3] - 6, p[1] + 6, p[3] + 6)) or {} do
                if not prop:BeenDestroyed() and (prop.MaxMassReclaim or 0) >= 500 then wrecks = wrecks + 1 end
            end
        end
        check("recall: " .. what .. ": the commanders are gone", cdrs, 0)
        check("recall: " .. what .. ": no wreck where they stood (they left, not died)", wrecks, 0)
        check("recall: " .. what .. ": no kill counted for anyone", kills, false)
        check("recall: " .. what .. ": its other units handed to nobody (the share rule hands a recalled army's units on only with Defectors or Civilian Desertion)", Kept(kept[1], kept[2]), 1)
    end
    Checks.recall_timeout = function()
        check("recall: army 4's vote ran out without the second yes", Logged("the vote of army 4 did not pass %(1 yes, 0 no of 2%)"), true)
    end
    Checks.recall_out = function()
        Out({ 1, 2, 3 }, "the player's team", { 'builder', 1 })
    end
    Checks.recall_b_out = function()
        Out({ 4, 5 }, "the other team", { 'rival', 4 })
        check("recall: army 5's support commander left too", N(5, 'uel0301'), 0)
        check("recall: a defeated player's vote is refused and logged", Logged("army 4 is out of the game: its vote is refused"), true)
    end
    Checks.recall_alone = function()
        check("recall: army 6 alone (its AI ally out) is recalled at once", Logged("army 6 has no teammate left: recalled at once"), true)
        check("recall: army 6 is defeated", ArmyBrains[6]:IsDefeated(), true)
    end
    Checks.recall_passed = function()
        check("recall: army 2's vote passed", Logged("the vote of army 2 passed"), true)
        check("recall: armies 1, 2 and 3 marked recalled", (ArmyBrains[1].ReforgedRecalled and ArmyBrains[2].ReforgedRecalled and ArmyBrains[3].ReforgedRecalled) or false, true)
    end
    Checks.vanilla = function()
        check("Vanilla: no recall vote taken", table.getn(Recall().State.log), 0)
    end
    Checks.teams = function()
        check("teams unlocked: the request is refused", Logged("army 1 may not ask now %(teams%)"), true)
    end
    Steps.TestU5Check = function(d)
        local f = Checks[d.what]
        if not f then
            failed = failed + 1
            return LOG("TEST FAIL [sim] no check named " .. tostring(d.what))
        end
        f()
    end
    Steps.TestU5Done = function()
        LOG("TEST note: [sim] the simulation's checks are over: " .. failed .. " failed")
        Sync.U5SimFailed = failed
    end

    local DoCallbackBeforeU5Test = DoCallback
    function DoCallback(name, data, units)
        local step = Steps[name]
        if not step then return DoCallbackBeforeU5Test(name, data, units) end
        local ok, why = pcall(step, type(data) == 'table' and data or {}, units)
        if not ok then
            failed = failed + 1
            LOG("TEST FAIL [sim] " .. name .. " raised " .. tostring(why))
        end
    end
end
