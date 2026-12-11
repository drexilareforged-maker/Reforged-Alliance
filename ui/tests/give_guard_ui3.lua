-- [ui3] (ours, 2026-12-11; Q3-ui3) Giving to an ally, checked by the simulation (our fixes' SimCallbacks.lua). The gives
-- are sent as a changed interface could send them (the test-only callback TestAsSent of give_guard_sim.lua: the units sent with it
-- plus another army's), and the simulation tells what moved (Sync.UI3Give).
-- Run by work/ui3/checks/run_test_ui3.ps1 -Test give_guard_ui3.lua -ThreeArmies -Callbacks -SimTest give_guard_sim.lua:
-- Seton's Clutch, 1 the player and 2 an allied Reforged AI on one team, 3 an enemy Rush AI. With cheats on (the
-- runner's default; TestSpawn makes the units) and again with -Options 'CheatsEnabled=false' (the sender giving from
-- another army's store or units: OkayToMessWithArmy, which cheats let through); and with -Options 'ReforgedMode=vanilla'
-- (the checks are in both modes).
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function own(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end

-- what the simulation told of each TestAsSent
local reports = {}
local G = getfenv(0)
local OnSyncBeforeTest = G.OnSync
G.OnSync = function()
    OnSyncBeforeTest()
    if Sync.UI3Give then
        for _, r in Sync.UI3Give do table.insert(reports, r) end
    end
end

local function Sent(name, data, take, withSelection)
    local n0 = table.getn(reports)
    SimCallback({ Func = 'TestAsSent', Args = { Name = name, Data = data, Take = take } }, withSelection and true or false)
    local waited = 0
    while table.getn(reports) == n0 and waited < 50 do
        WaitSeconds(0.1)
        waited = waited + 1
    end
    return reports[n0 + 1]
end
-- how many units of the list moved, those of the army `was` and the others
local function Moved(r, was)
    local mine, others = 0, 0
    for _, u in (r and r.units or {}) do
        if not u.kept then
            if u.was == was then mine = mine + 1 else others = others + 1 end
        end
    end
    return mine, others
end
local function Count(r, was)
    local n = 0
    for _, u in (r and r.units or {}) do
        if u.was == was then n = n + 1 end
    end
    return n
end
local function Change(r, army)
    if not r then return nil end
    return math.floor((r.after[army] - r.before[army]) + 0.5)
end

ForkThread(function()
    WaitSeconds(5)
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    local cheats = options.CheatsEnabled ~= 'false'
    LOG("TEST note: cheats " .. (cheats and "on" or "off"))

    LOG("TEST note: " .. (options.ReforgedMode == 'vanilla' and "Vanilla" or "Reforged"))

    if cheats then
        -- 1. units: the player's own two tanks and two of the enemy's, sent to the ally
        local cdr = GetArmyAvatars()[1]
        local home = cdr:GetPosition()
        SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0201', army = 1, x = home[1] + 8, z = home[3] + 8, count = 2 } })
        SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0201', army = 3, x = home[1] - 30, z = home[3] - 30, count = 2 } })
        WaitSeconds(1)
        SelectUnits(own('LAND MOBILE DIRECTFIRE TECH1'))
        local r = Sent('GiveUnitsToPlayer', { From = 1, To = 2 }, { army = 3, count = 2 }, true)
        check("a give with another army's units: told", r ~= nil, true)
        check("the list held the player's two and the enemy's two", r and Count(r, 1) == 2 and Count(r, 3) == 2, true)
        local mine, others = Moved(r, 1)
        check("the player's own two given", mine, 2)
        check("the enemy's not given", others, 0)

        -- 2. units to an enemy: nothing moves
        SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0201', army = 1, x = home[1] + 8, z = home[3] + 12, count = 2 } })
        WaitSeconds(1)
        SelectUnits(own('LAND MOBILE DIRECTFIRE TECH1'))
        r = Sent('GiveUnitsToPlayer', { From = 1, To = 3 }, nil, true)
        check("units to an enemy: told", r and Count(r, 1) == 2, true)
        mine, others = Moved(r, 1)
        check("units to an enemy: none given", mine + others, 0)

        -- 3. another army's units alone, to the player's ally: nothing moves
        SelectUnits(nil)
        r = Sent('GiveUnitsToPlayer', { From = 1, To = 2 }, { army = 3, count = 2 }, false)
        check("the enemy's units alone: told", r and Count(r, 3) == 2, true)
        mine, others = Moved(r, 1)
        check("the enemy's units alone: none given", mine + others, 0)

        -- 4. resources to an enemy, a share below nothing; a right one; more than all
        r = Sent('GiveResourcesToPlayer', { From = 1, To = 3, Mass = 0.5, Energy = 0 })
        check("mass to an enemy: the player's store unchanged", Change(r, 1), 0)
        r = Sent('GiveResourcesToPlayer', { From = 1, To = 2, Mass = -1, Energy = 0 })
        check("a share below nothing: the player's store unchanged", Change(r, 1), 0)
        check("a share below nothing: the ally's store not taken from", r and Change(r, 2) >= 0, true)
        r = Sent('GiveResourcesToPlayer', { From = 3, To = 2, Mass = 1, Energy = 0 })
        check("from the enemy to the player's ally (not allies): the enemy's store unchanged", Change(r, 3), 0)
        r = Sent('GiveResourcesToPlayer', { From = 1, To = 2, Mass = 0.5, Energy = 0 })
        local half = r and math.floor(r.before[1] * 0.5 + 0.5) or -1
        check("a right give (half to the ally, the store full): half the player's store taken", r and r.before[1] > 100 and math.abs((r.before[1] - r.after[1]) - half) <= 1, true)
        LOG(string.format("TEST note: a right give: stored %.0f before, %.0f after", r and r.before[1] or -1, r and r.after[1] or -1))
        r = Sent('GiveResourcesToPlayer', { From = 1, To = 2, Mass = 5, Energy = 0 })
        check("a share of five: no more than what was stored taken", r and r.after[1] >= 0 and r.before[1] - r.after[1] <= r.before[1] + 0.5, true)
        check("a share of five: taken as all of it", r and r.after[1] < 1, true)
        LOG(string.format("TEST note: a share of five: stored %.0f before, %.0f after", r and r.before[1] or -1, r and r.after[1] or -1))
    else
        -- 5. cheats off: giving from another army's store or units is the sender's to do only for its own army
        local r = Sent('GiveResourcesToPlayer', { From = 2, To = 1, Mass = 1, Energy = 0 })
        check("from the ally's store to the player: the ally's store unchanged", Change(r, 2), 0)
        r = Sent('GiveUnitsToPlayer', { From = 2, To = 1 }, { army = 2, count = 2, all = true }, false)
        local n = r and Count(r, 2) or 0
        LOG("TEST note: the ally's units in the list: " .. n)
        local mine, others = Moved(r, 2)
        check("the ally's units to the player: none given", mine + others, 0)
        r = Sent('GiveResourcesToPlayer', { From = 1, To = 2, Mass = 0.5, Energy = 0 })
        local half = r and math.floor(r.before[1] * 0.5 + 0.5) or -1
        check("a right give without cheats: half the player's store taken", r and math.abs((r.before[1] - r.after[1]) - half) <= 1, true)
    end

    LOG("TEST done: " .. failed .. " failed")
end)
