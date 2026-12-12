-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-071, the rest) The unit panel's reclaimed totals, decimals, upgrade icons and more
-- stats (/moho64ui/reforged/vetbar.lua; the sim half is the vetsync package's second block). Run by
-- work/ui3/checks/run_ui3_test.sh with the sim helper reclaim_total_sim.lua: Seton's Clutch, three armies, cheats on:
-- - an engineer of the player's reclaims a wreck: its total (Sync.ReforgedReclaimed) is the mass and energy the army's own
--   figure rose by, within 2 per cent; the real panel, the mouse on the engineer, shows the "Reclaimed" line;
-- - an ally's engineer is told too; an enemy's is not;
-- - the decimals: 0.6 -> +0.6, 1.25 -> +1.25, 12.34 -> +12.3, 130.2 -> +130, -3 -> -3;
-- - the commander with the mouse on it: no more stats at first; with the Options' Display More Unit Stats on, the health
--   with its regeneration, and "Build rate"; the fitted upgrade as an icon.
-- With -Options 'ReforgedMode=vanilla': nothing told, no line, no icon.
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
local function done()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end
local G = getfenv(0)
local fired = {}
local OnSyncBeforeTest = G.OnSync
G.OnSync = function()
    OnSyncBeforeTest()
    if Sync.UI3Rec then for k, v in Sync.UI3Rec do fired[k] = v end end
end
local function Wait(key, seconds)
    local waited = 0
    while not fired[key] and waited < seconds do
        WaitSeconds(0.25)
        waited = waited + 0.25
    end
    return fired[key]
end

ForkThread(function()
    WaitSeconds(5)
    local vetbar = import('/moho64ui/reforged/vetbar.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local cdr = GetArmyAvatars()[1]
    if not cdr or not view then
        check("a commander and a world view", false, true)
        done()
        return
    end
    local home = cdr:GetPosition()
    GetCamera('WorldCamera'):SnapTo(home, nil, 70)
    WaitSeconds(3)
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local function Hover(pos)
        local p = view:Project(pos)
        local x, y = view.Left() + p.x, view.Top() + p.y
        moho64ui_MouseMove(x - 30, y - 30)
        WaitSeconds(0.2)
        moho64ui_MouseMove(x, y)
        WaitSeconds(2)
        return GetRolloverInfo()
    end

    -- 1. a reclaim: the player's engineer, an ally's, an enemy's
    SimCallback({ Func = 'UI3ReclaimTotal', Args = { army = 1, x = home[1] + 12, z = home[3] + 12, key = 'own' } })
    SimCallback({ Func = 'UI3ReclaimTotal', Args = { army = 2, x = home[1] - 25, z = home[3] + 12, key = 'ally' } })
    SimCallback({ Func = 'UI3ReclaimTotal', Args = { army = 3, x = home[1] + 30, z = home[3] - 30, key = 'enemy' } })
    local own = Wait('own', 90)
    check("the helper reclaimed a wreck for the player", own ~= nil and not own.none and own.done, true)
    if not own or own.none then done() return end
    WaitSeconds(2)
    if vanilla then
        check("Vanilla: the unit's total is not told", vetbar.State.reclaimedCount, 0)
        local info = Hover(home)
        check("Vanilla: no extra line", table.getn(vetbar.State.extra or {}), 0)
        done()
        return
    end
    check("the army's own reclaim figure rose", own.army > 0, true)
    check("the unit's total is the army's (mass, within 2 per cent)", math.abs(own.mine - own.army) <= 0.02 * own.army + 0.01, true)
    check("the unit's total is the army's (energy, within 2 per cent)", math.abs(own.mineE - own.armyE) <= 0.02 * own.armyE + 0.01, true)
    LOG(string.format("TEST note: mass army %.2f unit %.2f, energy army %.2f unit %.2f", own.army, own.mine, own.armyE, own.mineE))
    local told = vetbar.State.reclaimed[own.id]
    check("the interface was told the total", told ~= nil, true)
    check("  as the unit has it (mass)", told and math.abs(told.m - own.mine) < 0.01, true)
    local ally = Wait('ally', 60)
    check("an ally's engineer is told", ally and not ally.none and vetbar.State.reclaimed[ally.id] ~= nil, true)
    local enemy = Wait('enemy', 60)
    check("an enemy's engineer is not told", enemy and not enemy.none and vetbar.State.reclaimed[enemy.id] == nil, true)

    -- the real panel on the player's engineer
    local u = GetUnitById(own.id)
    local info = u and Hover(u:GetPosition())
    check("the mouse is on the engineer", info and tostring(info.entityId), own.id)
    local line = vetbar.State.extra and vetbar.State.extra[1]
    check("the panel's first extra line is the reclaimed totals", line and string.find(line, 'Reclaimed', 1, true) ~= nil, true)
    LOG("TEST note: " .. tostring(line))

    -- 2. the decimals
    check("0.6", vetbar.Signed(0.6), '+0.6')
    check("1.25", vetbar.Signed(1.25), '+1.25')
    check("12.34", vetbar.Signed(12.34), '+12.3')
    check("130.2", vetbar.Signed(130.2), '+130')
    check("-3", vetbar.Signed(-3), '-3')
    check("0.05", vetbar.Signed(0.05), '+0.05')

    -- 3. the commander: more stats off, then on
    Prefs.SetOption('reforged_more_unit_stats', 0)
    info = Hover(home)
    check("the mouse is on the commander", info and info.userUnit and info.userUnit:IsInCategory('COMMAND'), true)
    check("more stats off: no build rate line", (vetbar.State.extra[1] or '') == '' or string.find(vetbar.State.extra[1], 'Build rate', 1, true) == nil, true)
    Prefs.SetOption('reforged_more_unit_stats', 1)
    WaitSeconds(1)
    local lines = table.concat(vetbar.State.extra or {}, ' | ')
    check("more stats on: the build rate line", string.find(lines, 'Build rate', 1, true) ~= nil, true)
    LOG("TEST note: " .. lines)
    local unitview = import('/lua/ui/game/unitview.lua')
    local hp = unitview.controls.health:GetText()
    check("more stats on: the health with its regeneration", string.find(hp, '/s', 1, true) ~= nil, true)
    LOG("TEST note: health " .. tostring(hp))
    -- the fitted upgrade as an icon
    local enh = import('/lua/enhancementcommon.lua')
    local bp = __blueprints[info.blueprintId]
    local names = {}
    for n, e in bp.Enhancements or {} do
        if e.Slot == 'Back' and e.Icon and not string.find(n, 'Remove$') then table.insert(names, n) end
    end
    check("the commander has an upgrade to fit", table.getn(names) > 0, true)
    -- (one of them has a picture: each is tried)
    local found = 0
    for _, name in names do
        local all = {}
        all[tostring(info.entityId)] = { Back = name }
        enh.SetEnhancementTable(all)
        WaitSeconds(0.6)
        if vetbar.State.upgrades == 1 then found = found + 1 end
    end
    LOG("TEST note: " .. found .. " of " .. table.getn(names) .. " back upgrades show an icon")
    check("a fitted upgrade shows as one icon", found > 0, true)
    enh.SetEnhancementTable({})
    WaitSeconds(1)
    check("no upgrade: no icon", vetbar.State.upgrades, 0)
    done()
end)
