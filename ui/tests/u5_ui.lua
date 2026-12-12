-- [U5] (bugs1, 2026-12-11) The interface's half of the U5 checks: gifts of units (the Diplomacy panel's question, the
-- queued gift, the lobby's Players May Give Units, the gift's chat line), the Share Resources switch, and the team recall
-- vote (the Recall section, the question, the vote panel, /recall, what the interface hears). The simulation's checks
-- are u5_sim.lua's (test-only callbacks TestU5...). Run by work/bugs1/checks/run_test_u5.ps1 -Teams -Test u5_ui.lua
-- -SimTest u5_sim.lua -StopAtDone with -Options 'CheatsEnabled=false;Victory=sandbox' (seven armies: 1-3 a team of
-- players, 4-5 another, 6 a player with 7 an AI), and again with ReforgedMode=vanilla, with ReforgedGive=none and
-- ReforgedOverflow=off, and with ReforgedGive=nobuilders and TeamLock=unlocked. Every check logs "TEST ok ..." or
-- "TEST FAIL ..."; the last line is "TEST done: <n> failed" (the simulation's too).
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
local function Sim(name, args)
    SimCallback({ Func = name, Args = args or {} }, false)
    WaitSeconds(0.4)
end
local function Ask(army, yes)
    SimCallback({ Func = 'ReforgedRecall', Args = { Army = army, Vote = yes } }, false)
end
local function Has(list, text)
    for _, x in list or {} do
        if x == text then return true end
    end
    return false
end
local function Contains(list, part)
    for _, x in list or {} do
        if string.find(x, part, 1, true) then return true end
    end
    return false
end

local simFailed, pings = nil, 0
local G = getfenv(0)
local OnSyncBeforeTest = G.OnSync
G.OnSync = function()
    OnSyncBeforeTest()
    if Sync.U5SimFailed then simFailed = Sync.U5SimFailed end
    for _, p in Sync.Ping or {} do
        if type(p) == 'table' and p.Type == 'alert' then pings = pings + 1 end
    end
end

ForkThread(function()
    WaitSeconds(3)
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    local vanilla = options.ReforgedMode == 'vanilla'
    local mode = (options.ReforgedGive == 'none' and 'none') or (options.ReforgedGive == 'nobuilders' and 'nobuilders')
        or (vanilla and 'vanilla') or 'full'
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game (" .. mode .. "), cheats " .. tostring(options.CheatsEnabled))
    local gift = import('/moho64ui/reforged/gift.lua')
    local recall = import('/moho64ui/reforged/recall.lua')
    local diplomacy = import('/lua/ui/game/diplomacy.lua')

    if mode == 'full' or mode == 'vanilla' then
        -- 1. a gift through the callback: the commander, the tech 3 and tech 2 tanks, two tech 1 tanks, an unfinished
        --    power generator and an enemy's tank, to army 2 with room for two
        Sim('TestU5Find', { army = 1, bp = 'uel0001', name = 'cdr1' })
        Sim('TestU5Spawn', { army = 1, bp = 'uel0303', name = 't3' })
        Sim('TestU5Spawn', { army = 1, bp = 'uel0202', name = 't2' })
        Sim('TestU5Spawn', { army = 1, bp = 'uel0201', count = 2, name = 't1' })
        Sim('TestU5Spawn', { army = 4, bp = 'uel0201', name = 'enemy' })
        Sim('TestU5Spawn', { army = 2, bp = 'uel0201', name = 'ally' })
        Sim('TestU5Spawn', { army = 4, bp = 'uel0202', name = 'rival' })
        Sim('TestU5Spawn', { army = 5, bp = 'uel0301', name = 'sacu5' })
        Sim('TestU5Unfinished', { army = 1 })
        Sim('TestU5Cap', { army = 2, room = 2 })
        WaitSeconds(3)
        Sim('TestU5Give', { From = 1, To = 2, Pick = { 'cdr1', 't3', 't2', 't1', 'unfinished', 'enemy' } })
        WaitSeconds(1)
        Sim('TestU5Check', { what = 'gift' })
        check("the gift's chat line for the giver's team", Has(gift.State.told, "Commander sent Mate A 2 units"), not vanilla)
        -- 2. refused: from an army this sender does not command (cheats off), and to an enemy
        Sim('TestU5Cap', { army = 2, room = 50 })
        Sim('TestU5Give', { From = 2, To = 1, Pick = { 'ally' } })
        Sim('TestU5Give', { From = 1, To = 4, Pick = { 't1' } })
        WaitSeconds(1)
        Sim('TestU5Check', { what = 'refused' })

        -- 3. the Diplomacy panel
        local panel = diplomacy.CreateContent(GetFrame(0))
        local section = panel.ReforgedRecall
        check("the Recall section", section ~= nil, not vanilla)
        if section then
            check("the Recall button is off in the first minutes", section.button:IsDisabled(), true)
            check("its reason under it", string.find(section.why or '', 'first', 1, true) ~= nil, true)
        end
        local btn = nil
        for _, item in panel.Items do
            if item.giveUnitBtn and item.Data and item.Data.armyIndex == 2 then btn = item.giveUnitBtn end
        end
        check("the ally's Units button", btn ~= nil, true)
        if btn and not vanilla then
            check("the Units button is on", btn:IsDisabled(), false)
            SelectUnits(own('LAND MOBILE DIRECTFIRE TECH1'))
            local asked = gift.State.asked
            local d = btn.OnClick(btn)
            check("the Units button asks first", gift.State.asked, asked + 1)
            check("the question is up", d ~= nil, true)
            if d then d._button1.OnClick(d._button1) end  -- (its Yes, without Shift)
            WaitSeconds(1.5)
            Sim('TestU5Check', { what = 'dialog' })
            check("the gift's record: two now", gift.State.given[1] and gift.State.given[1].count, 2)
            check("not queued", gift.State.given[1] and gift.State.given[1].queued, false)
        end
        local srCheck = panel.Items[1] and panel.Items[1].srCheck
        check("the Share Resources switch is on (the lobby's overflow: not off)", srCheck and srCheck:IsChecked(), true)
        panel:Destroy()
    end

    if mode == 'full' then
        -- 4. a queued gift: a tech 2 engineer sent off, then given at the end of its orders
        Sim('TestU5Spawn', { army = 1, bp = 'uel0208', name = 'eng' })
        WaitSeconds(0.5)
        Sim('TestU5Order', { name = 'eng', dx = 16 })
        local engs = own('ENGINEER TECH2')
        check("one tech 2 engineer of the player's", table.getn(engs), 1)
        SelectUnits(engs)
        check("queued: Give with Shift sends one", gift.Give(2, true), 1)
        WaitSeconds(1)
        Sim('TestU5Check', { what = 'queued_moving' })
        local waited = 0
        while own('ENGINEER TECH2')[1] and waited < 25 do
            WaitSeconds(1)
            waited = waited + 1
        end
        LOG("TEST note: the queued engineer went after about " .. waited .. " s more")
        WaitSeconds(1)
        Sim('TestU5Check', { what = 'queued_done' })
        check("queued: an alert ping for the receiver's team", pings >= 1, true)
        check("queued: the chat line says an engineer", Has(gift.State.told, "Commander sent Mate A an engineer"), true)
        -- a queued gift to an enemy (a changed interface): nothing moves
        Sim('TestU5Spawn', { army = 1, bp = 'uel0208', name = 'eng2' })
        WaitSeconds(0.5)
        local e2 = own('ENGINEER TECH2')
        IssueUnitCommand(e2, "UNITCOMMAND_Script", { TaskName = 'ReforgedGive', ReforgedGiveTo = 4 }, false)
        WaitSeconds(2)
        Sim('TestU5Check', { what = 'queued_enemy' })

        -- 5. the recall vote
        Sim('TestU5Rules', { StartIn = 12, Mine = 8, Team = 4, Open = 8 })
        Ask(1, true)   -- (before the start time)
        Ask(2, true)   -- (army 2: this sender does not command it)
        WaitSeconds(1)
        check("the player's own refusal reached the interface", recall.State.refused[1], 'early')
        check("the reason before the start time", string.find(recall.Why() or '', 'first', 1, true) ~= nil, true)
        Sim('TestU5Sources', { armies = { 2, 4, 5, 6 }, on = true })
        Ask(6, true)   -- (army 6 has an AI ally)
        WaitSeconds(1)
        check("another team's refusal is not told here", table.getn(recall.State.refused), 1)
        Sim('TestU5Check', { what = 'recall_early' })
        local waited2 = 0
        while GetGameTimeSeconds() < (recall.Known().rules.Start or 0) + 0.5 and waited2 < 60 do
            WaitSeconds(0.5)
            waited2 = waited2 + 1
        end
        check("no reason left at the start time", recall.Why(), nil)
        local d = recall.Ask()
        check("the Recall question", d ~= nil, true)
        if d then d._button1.OnClick(d._button1) end
        WaitSeconds(1.5)
        local v = (recall.Known().armies[1] or {}).vote or {}
        check("the vote: asked by the player", v.by, 1)
        check("the vote: a team of 3", v.size, 3)
        check("the vote: 3 needed", v.need, 3)
        check("the vote: the player's yes", v.mine, 'yes')
        check("the vote panel is up", recall.State.panel, true)
        check("the button's reason while it is open", recall.Why(), "Your team's recall vote is open")
        Ask(4, true)   -- (the other team's vote opens)
        WaitSeconds(1.5)
        Sim('TestU5Check', { what = 'recall_open' })
        local seen = {}
        for a in recall.Known().armies do table.insert(seen, a) end
        table.sort(seen)
        for k, a in seen do seen[k] = tostring(a) end
        check("the interface hears of its own team alone", table.concat(seen, ','), '1,2,3')
        Ask(2, false)  -- (no: the team of 3 needs every yes)
        WaitSeconds(1.5)
        check("the result: did not pass", Has(recall.State.results, "The recall vote did not pass"), true)
        Ask(1, true)   -- (at once again)
        WaitSeconds(1)
        check("asked again at once: refused, the player's own wait", recall.State.refused[2], 'mine')
        Sim('TestU5Check', { what = 'recall_failed' })
        -- the other team's vote runs out (8 s): it did not pass, and this player is not told
        WaitSeconds(7)
        Sim('TestU5Check', { what = 'recall_timeout' })
        check("another team's vote that did not pass is not told here", Contains(recall.State.results, "Team 2"), false)
        -- the player's team: army 2 asks, the player votes with /recall, army 3 votes yes
        Sim('TestU5Sources', { armies = { 3 }, on = true })
        Ask(2, true)
        WaitSeconds(1.5)
        v = (recall.Known().armies[1] or {}).vote or {}
        check("army 2's vote reaches the player", v.by, 2)
        check("the player has not voted yet", v.mine, nil)
        check("the vote panel is up again", recall.State.panel, true)
        import('/moho64ui/reforged/chat.lua').Typed('/recall')
        WaitSeconds(1.5)
        v = (recall.Known().armies[1] or {}).vote or {}
        check("/recall voted yes", v.mine, 'yes')
        Ask(3, true)
        -- (this test's one client speaks for several armies; a real player commands their own alone. The engine moves
        --  the view of a defeated player who still commands another army to that army, so the other armies are let go
        --  here and taken back once the player watches)
        Sim('TestU5Sources', { armies = { 2, 3, 4, 5, 6 }, on = false })
        WaitSeconds(1)
        check("the result: passed", Has(recall.State.results, "The recall vote passed"), true)
        Sim('TestU5Check', { what = 'recall_passed' })
        Sim('TestU5Check', { what = 'recall_going' })
        -- the player's team is out; the player then watches the whole map (a click on the score list's Observer line:
        --  SetFocusArmy(-1)) and hears of every team. (The test's own step takes this client's seat off the defeated
        --  army first, as a watcher's client has none: the engine frees the view only for a seat that commands no
        --  army, where observing is allowed)
        local waited3 = 0
        while not ((GetArmiesTable().armiesTable or {})[1] or {}).outOfGame and waited3 < 20 do
            WaitSeconds(0.5)
            waited3 = waited3 + 1
        end
        Sim('TestU5Check', { what = 'recall_out' })
        Sim('TestU5Sources', { armies = { 1 }, on = false })
        waited3 = 0
        while GetFocusArmy() ~= -1 and waited3 < 20 do
            WaitSeconds(0.5)
            pcall(SetFocusArmy, -1)
            waited3 = waited3 + 1
        end
        WaitSeconds(0.5)
        check("the player watches now", GetFocusArmy(), -1)
        check("the Recall button's reason for a watcher", recall.Why(), "Only a player in the game can ask for a recall")
        Sim('TestU5Sources', { armies = { 4, 5, 6 }, on = true })
        WaitSeconds(0.5)
        check("the player still watches", GetFocusArmy(), -1)
        Ask(5, true)   -- (the other team again: army 5 asks)
        WaitSeconds(1.5)
        local row5 = recall.Known().armies[5] or {}
        check("a watcher hears of the other team's vote", row5.vote and row5.vote.by, 5)
        check("a watcher hears of every army", recall.Known().armies[4] ~= nil and recall.Known().armies[6] ~= nil, true)
        Ask(4, true)   -- (its second yes: it passes)
        WaitSeconds(1)
        check("everybody hears that the other team recalled", Has(recall.State.results, "Team 2 has recalled from battle"), true)
        WaitSeconds(4)
        Ask(4, true)   -- (a defeated player votes)
        WaitSeconds(1)
        Sim('TestU5Check', { what = 'recall_b_out' })
        Sim('TestU5Defeat', { army = 7 })
        WaitSeconds(1)
        Ask(6, true)   -- (alone now)
        WaitSeconds(4.5)
        Sim('TestU5Check', { what = 'recall_alone' })
        check("everybody hears that army 6's team recalled", Has(recall.State.results, "Team 3 has recalled from battle"), true)
    elseif mode == 'vanilla' then
        Sim('TestU5Sources', { armies = { 2 }, on = true })
        Sim('TestU5Rules', { StartIn = 0 })
        Ask(1, true)
        Ask(2, true)
        WaitSeconds(1.5)
        Sim('TestU5Check', { what = 'vanilla' })
        local n = 0
        for _ in recall.Known().armies do n = n + 1 end
        check("Vanilla: the interface hears of no recall", n, 0)
        check("Vanilla: no gift line", table.getn(gift.State.told), 0)
    elseif mode == 'none' then
        Sim('TestU5Spawn', { army = 1, bp = 'uel0201', name = 't1' })
        WaitSeconds(0.5)
        local panel = diplomacy.CreateContent(GetFrame(0))
        local btn = nil
        for _, item in panel.Items do
            if item.giveUnitBtn and item.Data and item.Data.armyIndex == 2 then btn = item.giveUnitBtn end
        end
        check("none: the ally's Units button is there", btn ~= nil, true)
        check("none: and off", btn and btn:IsDisabled(), true)
        local srCheck = panel.Items[1] and panel.Items[1].srCheck
        check("overflow off: the Share Resources switch is off", srCheck and srCheck:IsChecked(), false)
        check("overflow off: and can't be switched on", srCheck and srCheck:IsDisabled(), true)
        panel:Destroy()
        SelectUnits(own('LAND MOBILE DIRECTFIRE TECH1'))
        check("none: Give sends nothing", gift.Give(2, false), 0)
        check("none: the score board's Shift+click sends nothing", import('/moho64ui/reforged/hud.lua').GiveUnits(2), 0)
        SelectUnits(nil)
        Sim('TestU5Give', { From = 1, To = 2, Pick = { 't1' } })
        WaitSeconds(1)
        Sim('TestU5Check', { what = 'none' })
    elseif mode == 'nobuilders' then
        Sim('TestU5Spawn', { army = 1, bp = 'uel0201', name = 't1' })
        Sim('TestU5Spawn', { army = 1, bp = 'uel0105', name = 'builder' })
        WaitSeconds(0.5)
        local list = own('LAND MOBILE DIRECTFIRE TECH1')
        for _, u in own('ENGINEER TECH1 MOBILE') do table.insert(list, u) end
        local cdr = GetArmyAvatars()[1]
        local listed = false
        for _, u in list do if u == cdr then listed = true end end
        if cdr and not listed then table.insert(list, cdr) end
        local give, kept = gift.Giveable(list)
        check("nobuilders: the interface gives the tank alone", table.getn(give), 1)
        check("nobuilders: the engineer and the commander stay", table.getn(kept), 2)
        Sim('TestU5Give', { From = 1, To = 2, Pick = { 't1', 'builder' } })
        WaitSeconds(1)
        Sim('TestU5Check', { what = 'nobuilders' })
        Sim('TestU5Rules', { StartIn = 0 })
        WaitSeconds(0.5)
        check("teams unlocked: the reason", recall.Why(), "Recall is for team games with locked teams")
        Ask(1, true)
        WaitSeconds(1.5)
        check("teams unlocked: refused", recall.State.refused[1], 'teams')
        Sim('TestU5Check', { what = 'teams' })
    end

    Sim('TestU5Done')
    local waited = 0
    while simFailed == nil and waited < 30 do
        WaitSeconds(0.5)
        waited = waited + 1
    end
    check("the simulation's checks finished", simFailed ~= nil, true)
    LOG("TEST done: " .. (failed + (simFailed or 0)) .. " failed")
end)
