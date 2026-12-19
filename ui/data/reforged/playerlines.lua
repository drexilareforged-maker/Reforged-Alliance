-- [ui5] Chat lines for players leaving, rejoining and armies taken over (ours, 2026-12-19; players' report PR-113 "chat lines when a
-- player leaves, joins or a commander is taken over"). The original game says nothing in the chat when a player goes (its
-- connectivity window lists quiet players; the console prints "<name> disconnected."). In a Reforged network game (never a Vanilla one,
-- a replay or a local game) each player's chat gets a line, in the colour of the player it is about, from what the interface is told:
--   - a client of the session going from connected to not (GetSessionClients: a player who quit, was ejected or lost the link):
--     "<name> left the game." (a watcher too);
--   - the same client coming back connected: "<name> rejoined the game."; the launcher's word that a player comes back
--     (ReforgedRejoinPeer): "<name> is rejoining the game.";
--   - the simulation's takeover note (Sync.ReforgedTakeover, which exists with the lobby's "When a player leaves" set to a teammate or an AI taking
--     over): "<taker> took over <name>'s army.", "<name> is replaced by an AI.", "<name> is back and commands their army again."
-- Each client works its lines out for itself from the same facts; nothing is sent, nothing of the simulation is touched.
Lines = {}       -- (for the tests) every line made: { name, text }
local seen = nil -- the clients' last state by uid: { connected, name }

Forced = false   -- (for the tests: lines in a game that is not a network game)

function Active()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    if not ok or vanilla then return false end
    if Forced then return true end
    return SessionIsMultiplayer() and not SessionIsReplay()
end

-- a line in the chat window as a line from `name` (his colour), the words after the name
function Say(name, text)
    if not Active() then return end
    table.insert(Lines, { name = name, text = text })
    if table.getn(Lines) > 100 then table.remove(Lines, 1) end
    local ok, why = pcall(function()
        import('/lua/ui/game/chat.lua').ReceiveChat(name, { Chat = true, text = text, to = 'reforgedline' })
    end)
    if not ok then WARN("Reforged player lines: " .. tostring(why)) end
end

-- the session's clients as GetSessionClients gives them: lines for the changes since the last call (the first call only learns)
function Clients(list)
    local now = {}
    for index, c in list or {} do
        if type(c) == 'table' and not c['local'] then
            local key = tostring(c.uid or c.name or index)
            now[key] = { connected = c.connected and true or false, name = c.name or key }
        end
    end
    if seen then
        for key, c in now do
            local before = seen[key]
            if before and before.connected and not c.connected then
                Say(c.name, "left the game.")
            elseif before and not before.connected and c.connected then
                Say(c.name, "rejoined the game.")
            end
        end
    end
    seen = now
end

function Poll()
    if not Active() then return end
    Clients(GetSessionClients())
end

-- the launcher says a player comes back
function Rejoining(name)
    if not Active() then return end
    Say(tostring(name), "is rejoining the game.")
end

-- Sync.ReforgedTakeover's entries { army, by, what }; `nickname(army)` the army's player name
function Takeover(list, nickname)
    if not Active() or type(list) ~= 'table' then return end
    for _, t in list do
        if type(t) == 'table' and t.army then
            local who = nickname(t.army)
            if t.what == 'teammate' and t.by then
                Say(nickname(t.by), "took over " .. who .. "'s army.")
            elseif t.what == 'ai' then
                Say(who, "is replaced by an AI.")
            elseif t.what == 'back' then
                Say(who, "is back and commands their army again.")
            end
        end
    end
end
