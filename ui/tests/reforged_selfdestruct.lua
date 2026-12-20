-- Reforged's self-destruct (task AQ item 3, 2026-12-11): the countdown key's toggle, the units the key kills at once,
-- the instant key, Share on Defeat's commander rule, and in a Vanilla game the game's own countdown with no instant key.
-- Run as tools/reforged_tests.ps1's game (three armies, cheats on, the test callbacks TestSpawn, ReforgedShare 'allies'),
-- once as it is and once with ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last
-- line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function ours(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end
local function ofKind(list, bp)
    local found = {}
    for _, u in list do
        if u:GetBlueprint().BlueprintId == bp then table.insert(found, u) end
    end
    return found
end
local function alive(list)
    local n = 0
    for _, u in list do
        if not u:IsDead() then n = n + 1 end
    end
    return n
end
local function ids(list)
    local out = {}
    for _, u in list do table.insert(out, u:GetEntityId()) end
    return out
end
-- the units of a kind made since `before` (a set of ids)
local function newOf(bp, before)
    local out = {}
    for _, u in ofKind(ours('ALLUNITS'), bp) do
        if not before[u:GetEntityId()] then table.insert(out, u) end
    end
    return out
end
local function idSet(list)
    local s = {}
    for _, u in list do s[u:GetEntityId()] = true end
    return s
end

ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local SD = import('/moho64ui/reforged/selfdestruct.lua')
    local CUD = import('/lua/ui/game/confirmunitdestroy.lua')
    local UT = import('/lua/ui/game/unittext.lua')
    local told = {}
    local ToldBefore = SD.Told
    SD.Told = function(list)
        for _, t in list or {} do table.insert(told, t) end
        return ToldBefore(list)
    end
    local started, cancelled = {}, {}
    local StartBefore, CancelBefore = UT.StartCountdown, UT.CancelCountdown
    UT.StartCountdown = function(d) started[tostring(d.entity)] = (started[tostring(d.entity)] or 0) + 1 return StartBefore(d) end
    UT.CancelCountdown = function(d) cancelled[tostring(d.entity)] = (cancelled[tostring(d.entity)] or 0) + 1 return CancelBefore(d) end
    local function count(t, list)
        local n = 0
        -- (`list`: units, or their ids for units that may be gone)
        for _, u in list do
            local id = type(u) == "table" and u:GetEntityId() or u
            if t[tostring(id)] then n = n + 1 end
        end
        return n
    end
    local function reset() started, cancelled = {}, {} end

    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local home = cdr:GetPosition()
    local function spawn(bp, n, dx, dz)
        local before = idSet(ours('ALLUNITS'))
        SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = bp, x = home[1] + dx, z = home[3] + dz, count = n } })
        WaitSeconds(1.5)
        return newOf(bp, before)
    end

    -- the key action and its key
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
    -- ([wishes2, PR-66b] a Reforged-only key action: listed in Key Bindings in a Reforged game, not in a Vanilla one)
    check("the instant key's action is listed (Reforged games only)", actions['reforged_self_destruct_instant'] ~= nil, not vanilla)
    check("with a description", import('/lua/keymap/keydescriptions.lua').keyDescriptions['reforged_self_destruct_instant'] ~= nil, true)
    if not vanilla then
        local HK = import('/moho64ui/reforged/hotkeys.lua')
        check("Hotbuild preset: Ctrl-Shift-K is Self-Destruct at Once", HK.DefaultOrders('hotbuild')['Ctrl-Shift-K'], 'reforged_self_destruct_instant')
        check("Hotbuild preset: Ctrl-K is still the countdown", HK.DefaultOrders('hotbuild')['Ctrl-K'], 'suicide')
        check("Reforged (Alt) preset: the instant key unbound", HK.DefaultOrders('alt')['Ctrl-Shift-K'], nil)
        check("Reforged (Alt) preset: Ctrl-K the countdown", HK.Current().orders['Ctrl-K'], 'suicide')
    end

    -- 1. the countdown key: three tanks count down; pressed again, all three called off
    local a = spawn('uel0201', 3, 14, 4)
    check("three tanks made", table.getn(a), 3)
    SelectUnits(a)
    WaitSeconds(0.3)
    reset()
    CUD.ConfirmUnitDestruction()
    WaitSeconds(1.2)
    check("countdown: three counters", count(started, a), 3)
    check("countdown: nobody dead yet", alive(a), 3)
    CUD.ConfirmUnitDestruction()
    WaitSeconds(1.2)
    check("pressed again: three called off", count(cancelled, a), 3)
    WaitSeconds(6)
    check("called off: all three still there after 7 s", alive(a), 3)

    -- 2. a countdown that runs out: the three die after 5 s
    reset()
    SelectUnits(a)
    WaitSeconds(0.3)
    CUD.ConfirmUnitDestruction()
    WaitSeconds(3)
    check("3 s into the countdown: all three still there", alive(a), 3)
    WaitSeconds(4.5)
    check("after the countdown: all three gone", alive(a), 0)

    if vanilla then
        -- the game's own: no instant key
        local b = spawn('uel0201', 2, 14, 10)
        SelectUnits(b)
        WaitSeconds(0.3)
        SD.Instant()
        check("Vanilla: the instant key sends nothing", SD.Last, 'vanilla')
        SimCallback({ Func = 'ReforgedSelfDestruct', Args = { instant = true } }, true)
        WaitSeconds(1.5)
        check("Vanilla: Reforged's callback is not taken", alive(b), 2)
        SelectUnits(nil)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- 3. the Fire Beetle dies at once on the countdown key, with no counter
    reset()
    local beetle = spawn('xrl0302', 1, 14, -6)
    check("a Fire Beetle made", table.getn(beetle), 1)
    local beetleIds = ids(beetle)
    SelectUnits(beetle)
    WaitSeconds(0.3)
    CUD.ConfirmUnitDestruction()
    WaitSeconds(1)
    check("the Fire Beetle is gone at once", alive(beetle), 0)
    check("with no counter", count(started, beetleIds), 0)

    -- 4. the toggle over a mixed selection: two counting and one not -> all called off, nothing new starts
    reset()
    local c = spawn('uel0201', 3, 14, 14)
    SelectUnits({ c[1], c[2] })
    WaitSeconds(0.3)
    CUD.ConfirmUnitDestruction()
    WaitSeconds(1)
    check("mixed: two counting", count(started, c), 2)
    reset()
    SelectUnits(c)
    WaitSeconds(0.3)
    CUD.ConfirmUnitDestruction()
    WaitSeconds(1)
    check("mixed: the two called off", count(cancelled, c), 2)
    check("mixed: no new counter", count(started, c), 0)
    WaitSeconds(5)
    check("mixed: all three still there", alive(c), 3)

    -- 5. the instant key: ten tanks die at once
    local d = spawn('uel0201', 10, -14, 8)
    check("ten tanks made", table.getn(d), 10)
    local dIds = ids(d)
    SelectUnits(d)
    WaitSeconds(0.3)
    reset()
    SD.Instant()
    check("instant: sent for ten", type(SD.Last) == 'table' and SD.Last.units, 10)
    WaitSeconds(0.8)
    check("instant: all ten gone", alive(d), 0)
    check("instant: no counter", count(started, dIds), 0)
    local last = told[table.getn(told)]
    check("instant: the others are told: army 1, ten units, instant", last and (last.army .. ' ' .. last.count .. ' ' .. tostring(last.instant)), '1 10 true')
    local shownBefore = table.getn(SD.Shown)
    check("instant: not shown to the player who did it", shownBefore, 0)
    SD.Told({ { army = 2, count = 3, instant = false } })
    check("another army's self-destruct is shown", SD.Shown[1], 'Ally self-destructed 3 units')

    -- 6. Share on Defeat 'allies': the commander with tanks selected -> only the commander counts down
    reset()
    SelectUnits({ cdr, c[1], c[2] })
    WaitSeconds(0.3)
    CUD.ConfirmUnitDestruction()
    WaitSeconds(1)
    check("share: the commander counts down", count(started, { cdr }), 1)
    check("share: the tanks do not", count(started, { c[1], c[2] }), 0)
    CUD.ConfirmUnitDestruction()
    WaitSeconds(1)
    check("share: the commander's called off", count(cancelled, { cdr }), 1)
    WaitSeconds(5)
    check("share: the commander still there", cdr:IsDead(), false)
    check("share: the tanks still there", alive({ c[1], c[2] }), 2)

    -- 7. nothing selected: nothing sent
    SelectUnits(nil)
    WaitSeconds(0.2)
    SD.Instant()
    check("nothing selected: nothing sent", SD.Last, 'nothing selected')

    UT.StartCountdown, UT.CancelCountdown = StartBefore, CancelBefore
    SD.Told = ToldBefore
    LOG("TEST done: " .. failed .. " failed")
end)
