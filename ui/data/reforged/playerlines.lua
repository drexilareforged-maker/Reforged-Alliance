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
local rejoinSeen = {} -- [net1] a player catching up by uid: { told = the last of 25, 50, 75 said, asked }

-- [net1] The same lines in Russian, for a game whose language is Russian (the table's key is the English text as said; the
-- %d of the progress lines is kept).
local ru = {
    ["left the game."] = "покинул игру.",
    ["rejoined the game."] = "вернулся в игру.",
    ["is rejoining the game."] = "возвращается в игру: загружает ход игры.",
    ["is rejoining the game: caught up %d%%."] = "возвращается в игру: загружено %d%%.",
    ["has caught up and joins the game now: the game waits a moment."] = "догнал игру и входит в неё: игра ненадолго ждёт.",
    ["took over %s's army."] = "взял под управление армию игрока %s.",
    ["is replaced by an AI."] = "заменён ИИ.",
    ["is back and commands their army again."] = "вернулся и снова командует своей армией.",
    ["is rejoining the battle: the game waits a moment for them"] = "возвращается в бой: игра ненадолго подождёт",
    ["is rejoining the battle: catching up with the game, the others play on"] = "возвращается в бой: догоняет игру, остальные играют дальше",
    -- the line a player catching up sees on their own screen (gamemain.lua SC64SavedGameNote)
    ["Rejoining the battle: catching up with the game, %d%% (%s of %s). The others play on; you join when you have caught up."] =
        "Возвращение в бой: игра догоняется, %d%% (%s из %s). Остальные играют дальше; вы войдёте в игру, когда догоните её.",
    ["Rejoining the battle: catching up with the game, %d%% (%s of %s). The others wait for you."] =
        "Возвращение в бой: игра догоняется, %d%% (%s из %s). Остальные ждут вас.",
    ["Rejoining the battle: you have caught up. Joining the game now, the others wait a moment."] =
        "Возвращение в бой: вы догнали игру. Входите в неё, остальные ненадолго ждут.",
    -- [backin]
    ["Rejoining the battle: waiting for a connection to %s. The others play on. This game gives up in %d s."] =
        "Возвращение в бой: ожидание связи с %s. Остальные играют дальше. Попытка закончится через %d с.",
    ["Could not reach %s, so you cannot come back into the battle now. The others play on. This game closes in %d s; you can try again from the launcher."] =
        "Нет связи с %s, поэтому сейчас вернуться в бой нельзя. Остальные играют дальше. Эта игра закроется через %d с; попробуйте ещё раз из лаунчера.",
    ["The rest of the battle did not arrive, so you cannot come back into it now. The others play on. This game closes in %d s; you can try again from the launcher."] =
        "Остаток боя не пришёл, поэтому сейчас вернуться нельзя. Остальные играют дальше. Эта игра закроется через %d с; попробуйте ещё раз из лаунчера.",
    -- (TODO 284: main.lua SC64RejoinFailed)
    ["This game could not come back into the battle: %s.\n\nIt closes in 20 s; you can try again from the launcher."] =
        "Игра не смогла вернуться в бой: %s.\n\nОна закроется через 20 с; попробуйте ещё раз из лаунчера.",
    ["Nobody is left in the battle. This game closes in %d s."] = "В бою никого не осталось. Эта игра закроется через %d с.",
}
Config = {}      -- (for the tests: language = 'ru' or 'en')

-- the text in the game's language (an English game: as it is)
function Tr(text)
    local l = Config.language
    if not l then
        local okl, got = pcall(function() return import('/moho64ui/reforged/locru.lua').Russian() end)
        if okl and got then l = 'ru' end
    end
    if l == 'ru' and ru[text] then return ru[text] end
    return text
end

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
                Say(c.name, Tr("left the game."))
            elseif before and not before.connected and c.connected then
                Say(c.name, Tr("rejoined the game."))
            end
        end
    end
    seen = now
    -- [net1] a player catching up with the game (message 63: GetSessionClients' rejoining, rejoinAt, rejoinHead, rejoinAsking):
    -- how far they are at a quarter, a half and three quarters, and the word that they are joining now (the game waits for
    -- them from then)
    local rejoining = {}
    for index, c in list or {} do
        if type(c) == 'table' and not c['local'] and c.rejoining then
            local key = tostring(c.uid or c.name or index)
            rejoining[key] = true
            local st = rejoinSeen[key]
            if not st then
                st = { told = 0, asked = false }
                rejoinSeen[key] = st
            end
            local head = tonumber(c.rejoinHead) or 0
            local at = tonumber(c.rejoinAt) or 0
            if c.rejoinAsking then
                if not st.asked then
                    st.asked = true
                    Say(c.name or key, Tr("has caught up and joins the game now: the game waits a moment."))
                end
            elseif head > 0 then
                local percent = math.floor(100 * math.min(at, head) / head)
                for _, step in { 25, 50, 75 } do
                    if percent >= step and st.told < step then
                        st.told = step
                        Say(c.name or key, string.format(Tr("is rejoining the game: caught up %d%%."), step))
                    end
                end
            end
        end
    end
    for key, _ in rejoinSeen do
        if not rejoining[key] then rejoinSeen[key] = nil end
    end
end

function Poll()
    if not Active() then return end
    Clients(GetSessionClients())
end

-- the launcher says a player comes back
function Rejoining(name)
    if not Active() then return end
    Say(tostring(name), Tr("is rejoining the game."))
end

-- Sync.ReforgedTakeover's entries { army, by, what }; `nickname(army)` the army's player name
function Takeover(list, nickname)
    if not Active() or type(list) ~= 'table' then return end
    for _, t in list do
        if type(t) == 'table' and t.army then
            local who = nickname(t.army)
            if t.what == 'teammate' and t.by then
                Say(nickname(t.by), string.format(Tr("took over %s's army."), who))
            elseif t.what == 'ai' then
                Say(who, Tr("is replaced by an AI."))
            elseif t.what == 'back' then
                Say(who, Tr("is back and commands their army again."))
            end
        end
    end
end
