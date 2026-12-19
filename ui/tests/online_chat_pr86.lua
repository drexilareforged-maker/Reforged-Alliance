-- (builder online4, PR-86) Run by work/online4 tools: an online test game of Alice (host), an AI and Bob (joiner) on teams that the host set; see the handoff work/handoff/online4.md.
-- (builder online4, PR-86) put in front of a copy of ui/tests/online_direct.lua by online_o4.ps1, which calls O3Run(check, WaitFor, ROLE)
-- in the battle. Alice (host, army 1), an AI (army 2) and Bob (joiner, army 3) on teams the script set. Each game:
--  * logs the armies' command sources and the clients', and what the game's chat window's FindClients() answers;
--  * sends a line to allies (Shift+Enter, text, Enter: the player's own keys) and a line to everyone;
--  * checks which of the other player's lines it heard (gamemain.ReceiveChat): an allied line only from an ally,
--    an open line always, and its own echo.
O3Notes, O3Printed = 0, {}
function O3Run(check, WaitFor, ROLE)
    local function Frames(n) for i = 1, n do WaitFrames(1) end end
    local Chat = import('/lua/ui/game/chat.lua')
    local gm = import('/lua/ui/game/gamemain.lua')
    local heard = {}
    local oldReceive = gm.ReceiveChat
    gm.ReceiveChat = function(sender, data)
        if type(data) == 'table' and data.Chat and type(data.text) == 'string' then heard[data.text] = (heard[data.text] or 0) + 1 end
        return oldReceive(sender, data)
    end
    WaitFor(function() return GameTick() >= 20 end, 60)
    WaitFor(function() return not AnyInputCapture() end, 30)
    local me = GetFocusArmy()
    local t = GetArmiesTable()
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG(string.format("TEST note: %s %s, focus army %d", ROLE, vanilla and "Vanilla" or "Reforged", me))
    local otherHuman, otherName = nil, nil
    for i, a in t.armiesTable do
        local srcs = {}
        for _, s in a.authorizedCommandSources or {} do table.insert(srcs, tostring(s)) end
        LOG(string.format("TEST note: army %d %s human=%s ally of me=%s sources={%s}", i, tostring(a.nickname), tostring(a.human),
            tostring(IsAlly(me, i)), table.concat(srcs, ",")))
        if a.human and i ~= me then otherHuman, otherName = i, a.nickname end
    end
    local clients = GetSessionClients()
    for i, c in clients do
        local srcs = {}
        for _, s in c.authorizedCommandSources or {} do table.insert(srcs, tostring(s)) end
        LOG(string.format("TEST note: client %d %s local=%s sources={%s}", i, tostring(c.name), tostring(c["local"]), table.concat(srcs, ",")))
    end
    local function names(list)
        local out = {}
        for _, i in list do table.insert(out, tostring(clients[i] and clients[i].name or ('?' .. i))) end
        table.sort(out)
        return table.concat(out, "+")
    end
    -- what the game's own FindClients answers; what it should: the clients named like the human armies that are allies
    local mineName = t.armiesTable[me].nickname
    local want = {}
    for i, a in t.armiesTable do
        if a.human and IsAlly(me, i) then table.insert(want, a.nickname) end
    end
    table.sort(want)
    local wantAllies = table.concat(want, "+")
    local gotAllies = names(Chat.FindClients())
    LOG("TEST note: FindClients() allies = [" .. gotAllies .. "], should be [" .. wantAllies .. "]")
    check("allied chat goes to the allies' clients (and this one) only", gotAllies, wantAllies)
    if otherHuman then
        local gotPrivate = names(Chat.FindClients(otherHuman))
        LOG("TEST note: FindClients(" .. otherHuman .. ") = [" .. gotPrivate .. "], should be [" .. tostring(otherName) .. "]")
        check("a private line goes to that player's client only", gotPrivate, tostring(otherName))
    end
    -- the lines, as a player types them
    local function Shown() return Chat.GUI.bg and not Chat.GUI.bg:IsHidden() and true or false end
    local function Close() if Shown() then Chat.CloseChat() end Frames(2) end
    local function Say(text, allies)
        if allies then moho64ui_Key(13, 'Shift') else moho64ui_Key(13) end
        Frames(3)
        if not Shown() then Chat.ActivateChat({}) Frames(3) end
        Chat.GUI.chatEdit.edit:SetText(text)
        moho64ui_Key(13)
        Frames(3)
        Close()
    end
    WaitFor(function() return GameTick() >= 60 end, 60)
    local lineA, lineO = "o4 allies from " .. ROLE, "o4 open from " .. ROLE
    Say(lineA, true)
    Say(lineO, false)
    local other = ROLE == 'host' and 'join' or 'host'
    local ownA, ownO = lineA, lineO
    check("the sender sees its own open line", WaitFor(function() return heard[ownO] ~= nil end, 30), true)
    check("the sender sees its own allied line", WaitFor(function() return heard[ownA] ~= nil end, 10), true)
    local oA, oO = "o4 allies from " .. other, "o4 open from " .. other
    check("the other player's open line arrives", WaitFor(function() return heard[oO] ~= nil end, 30), true)
    local t0 = moho64ui_WallSeconds()
    WaitFor(function() return moho64ui_WallSeconds() - t0 >= 10 end, 20)
    local ally = otherHuman and IsAlly(me, otherHuman) and IsAlly(otherHuman, me)
    LOG("TEST note: the other player is " .. (ally and "an ally" or "an enemy") .. "; heard its allied line: " .. tostring(heard[oA] ~= nil))
    if ally then
        check("an ally's allied line arrives", heard[oA] ~= nil, true)
    else
        check("an enemy's allied line does not arrive", heard[oA], nil)
    end
end
