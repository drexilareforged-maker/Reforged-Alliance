-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-145 and F-ui-146) The chat commands /gift, /giveres, /engineers and /? and the marker's
-- chat line (/moho64ui/reforged/chat.lua; the ping hook's ReforgedMarkerLine). Run with -Window, three armies (1 the player,
-- 2 an ally, 3 an enemy), cheats on, -Callbacks (TestSpawn); Vanilla keeps the game's chat: the commands say they are Reforged's.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
local function last(rchat) return rchat.State.answers[table.getn(rchat.State.answers)] or '' end
local function said(rchat, text) return string.find(last(rchat), text, 1, true) ~= nil end

ForkThread(function()
    WaitSeconds(6)
    local rchat = import('/moho64ui/reforged/chat.lua')
    local gift = import('/moho64ui/reforged/gift.lua')
    local chat = import('/lua/ui/game/chat.lua')
    local ping = import('/lua/ui/game/ping.lua')
    local armies = GetArmiesTable().armiesTable
    local ally, enemy = armies[2].nickname, armies[3].nickname
    local home = GetArmyAvatars()[1]:GetPosition()

    if vanilla then
        rchat.State.answers = {}
        check("Vanilla: /gift is Reforged's", rchat.Typed('/gift ' .. ally), true)
        check("Vanilla: it says so", said(rchat, "Reforged's"), true)
        rchat.Typed('/engineers')
        check("Vanilla: /engineers says so", said(rchat, "Reforged's"), true)
        local before = ping.ReforgedMarkerLines
        if ping.ReforgedMarkerLine then ping.ReforgedMarkerLine('here') end
        check("Vanilla: a marker makes no chat line", ping.ReforgedMarkerLines, before)
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end

    -- /? and the hints
    rchat.State.answers = {}
    check("/? is a command", rchat.Typed('/?'), true)
    check("/? lists the commands, with /gift", said(rchat, '/gift'), true)
    check("the hint of /gi names both", string.find(chat.ReforgedHint('/gi'), '/giveres', 1, true) ~= nil and string.find(chat.ReforgedHint('/gi'), '/gift', 1, true) ~= nil, true)
    check("the hint of /giveres names its arguments", string.find(chat.ReforgedHint('/giveres x'), 'percent', 1, true) ~= nil, true)

    -- /engineers
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0105', x = home[1] + 10, z = home[3] + 4, count = 2 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0201', x = home[1] + 12, z = home[3] - 6, count = 2 } })
    WaitSeconds(2)
    UISelectionByCategory('MOBILE', false, false, false, false)
    local all = GetSelectedUnits() or {}
    check("the engineers and the tanks are selected", table.getn(all) >= 4, true)
    rchat.Typed('/engineers')
    local after = GetSelectedUnits() or {}
    local onlyEng = table.getn(after) >= 1
    for _, u in after do
        if not EntityCategoryContains(categories.ENGINEER, u) then onlyEng = false end
    end
    check("/engineers keeps only engineers", onlyEng and table.getn(after) < table.getn(all), true)
    SelectUnits(nil)
    rchat.Typed('/engineers')
    check("/engineers with none selected says so", said(rchat, 'No engineers'), true)

    -- /gift
    rchat.Typed('/gift ' .. ally)
    check("/gift with nothing selected asks for a selection", said(rchat, 'Select the units'), true)
    UISelectionByCategory('MOBILE', false, false, false, false)
    local tanks = {}
    for _, u in GetSelectedUnits() or {} do
        if EntityCategoryContains(categories.LAND - categories.ENGINEER - categories.COMMAND, u) then table.insert(tanks, u) end
    end
    SelectUnits(tanks)
    rchat.Typed('/gift ' .. enemy)
    check("/gift to an enemy is refused", said(rchat, 'not your ally'), true)
    rchat.Typed('/gift Nobody')
    check("/gift to nobody is refused", said(rchat, 'no player'), true)
    rchat.Typed('/gift ' .. armies[1].nickname)
    check("/gift to oneself is refused", said(rchat, 'yours already'), true)
    local given = table.getn(gift.State.given)
    rchat.Typed('/gift ' .. ally)
    check("/gift to an ally gives the selection", table.getn(gift.State.given), given + 1)
    check("  to that ally", gift.State.given[given + 1] and gift.State.given[given + 1].army, 2)

    -- /giveres
    rchat.Typed('/giveres 0 mass ' .. ally)
    check("/giveres 0 is refused", said(rchat, '1 to 100'), true)
    rchat.Typed('/giveres 10 gold ' .. ally)
    check("/giveres of something else is refused", said(rchat, 'percent mass|energy'), true)
    rchat.Typed('/giveres 10 mass ' .. enemy)
    check("/giveres to an enemy is refused", said(rchat, 'not your ally'), true)
    rchat.Typed('/giveres 10 mass')
    check("/giveres without a name or a private recipient asks for one", said(rchat, 'Say a name'), true)
    rchat.State.gaveRes = nil
    rchat.Typed('/giveres 10 mass ' .. ally)
    check("/giveres 10 mass to an ally", rchat.State.gaveRes ~= nil and rchat.State.gaveRes.percent == 10 and rchat.State.gaveRes.kind == 'mass' and rchat.State.gaveRes.to == 2, true)
    check("  and says so", said(rchat, '10% of your mass'), true)
    -- the marker's chat line
    WaitSeconds(2)   -- (the gift's own line comes with the next beat)
    local function marks()
        local n, found = 0, nil
        for _, e in chat.ReforgedHistory() do
            if e.text == 'here' then n = n + 1 found = e end
        end
        return n, found
    end
    local before = marks()
    local count = ping.ReforgedMarkerLines
    ping.ReforgedMarkerLine('here')
    WaitSeconds(1)
    check("a named marker makes a chat line", ping.ReforgedMarkerLines, count + 1)
    local n, entry = marks()
    check("it is in the chat once", n, before + 1)
    check("with a camera link", entry and entry.camera ~= nil, true)
    ping.ReforgedMarkerLine('')
    check("a marker with no name makes none", ping.ReforgedMarkerLines, count + 1)
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
