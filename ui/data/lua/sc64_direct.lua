-- [supcom-fork] An online battle started straight from the launcher's lobby (SupCom 64 step 6 task E; requested:
-- the multiplayer lobby in the launcher, not in the game, working as the Skirmish page does). The lobby
-- itself (map, options, starts, Ready, chat) is the launcher's, kept on our server; by the time this runs the host
-- has launched it. No lobby screen: one screen says who the game is connecting to. FAF's automatch lobby
-- (autolobby.lua: connect, then launch with a given setup) is the idea; this one takes our setups, with AIs, options
-- and observers. The launcher's link (main.lua's hook: CreateLobby with init mode 1) drives it:
--   the host's game: SC64Setup [the setup, as Skirmish's --session text], then HostGame
--   a joiner's: JoinGame [the host], ConnectToPeer [each other player]
-- Then, between the games:
--   each joiner, once connected to the host: SC64Hello; the host answers with the setup (SC64Setup)
--   each joiner, once connected to every other player of that setup and its version check made: SC64Ready with its
--     identity (the program, the game's code, our scripts: moho64ui_GameIdentity) and its copy of the map and mods
--     (moho64ui_ContentId), as lobby.lua's hook checks them
--   the host, with every player Ready: compares them with its own. Equal: Launch to everyone with the setup, and its
--     own LaunchGame; each joiner launches with it. Not: SC64Problem [what] to the launcher, which calls the start
--     off for everyone (they're back in the launcher's lobby).
-- Every game launches with the host's setup; its mods from its own copy (Mods.GetGameMods, as FAF's lobby does).
local Mods = import('/lua/mods.lua')

-- What it did, for the tests and the log
State = { comm = false, config = false, isHost = false, myId = false, hostId = false, peers = {}, problem = false,
          launching = false, launched = false, said = {}, screen = false, mine = false, take = false, heard = false, logged = {} }
local S = State
local kAnswerSeconds = 30  -- [start2] (how long the host waits for every game's answer right before the start)
local kSilentSeconds, kLostSeconds = 15, 60  -- [start2] (the host's game unheard at a joiner that is ready: said, then given up)
local kConnectSeconds = 240  -- (a fresh install's first version check takes 30 s and more: game fix 13)
local kFactions = { 'uef', 'aeon', 'cybran', 'seraphim' }

local function Clock() return (rawget(_G, 'moho64ui_WallSeconds') or GetSystemTimeSeconds)() end

-- [waitlist] the starting screen's words in Russian for a Russian game (locru.lua's Russian()); the log and the launcher keep the English
local kRu = {
    ["STARTING THE ONLINE BATTLE"] = "СЕТЕВОЙ БОЙ НАЧИНАЕТСЯ",
    ["Not here yet: their game is still starting"] = "Ещё нет: игра запускается",
    ["Connected, getting ready"] = "На связи, готовится",
    ["Connecting to the other players"] = "Подключается к остальным",
    ["Ready"] = "Готов",
    ["Host"] = "Хост",
    ["%s (you)"] = "%s (вы)",
    ["%d ms"] = "%d мс",
    ["Waiting for %d:%02d"] = "Прошло %d:%02d",
    [". If somebody never comes, everyone goes back to the lobby after %d minutes."] = ". Если кто-то не подключится, через %d мин. все вернутся в лобби.",
    ["Connecting"] = "Подключение",
    ["This PC's version check is being made (once after an install or an update)"] = "Проверяется версия игры на этом компьютере (один раз после установки или обновления)",
    ["Everyone is connected: the battle starts"] = "Все на связи, бой начинается",
    ["Waiting for the other players' games"] = "Ждём игры остальных игроков",
    ["Connected to the host's game: waiting for the setup"] = "Есть связь с игрой хоста, ждём настройки боя",
    ["Connected: the host's game starts the battle when everyone is"] = "Есть связь: игра хоста начнёт бой, когда подключатся все",
    ["You don't have this map: the host's game will say so"] = "У вас нет этой карты: игра хоста сообщит об этом",
    ["The battle starts"] = "Бой начинается",
    ["The host's game isn't answering: waiting for it"] = "Игра хоста не отвечает, ждём её",
    ["Catching up with the saved game: every player's game alike"] = "Сохранённая игра догоняется, у всех одинаково",
}
local kRuNames = { { "^Waiting for (.+) to connect$", "Ждём подключения: " }, { "^Waiting for (.+) to answer the start$", "Ждём ответа перед началом боя: " }, { "^Connecting to (.+)$", "Подключение к игрокам: " } }
local russian = nil
local function Words(en)
    if russian == nil then
        russian = false
        pcall(function() russian = import('/moho64ui/reforged/locru.lua').Russian() end)
    end
    if not russian then return en end
    if kRu[en] then return kRu[en] end
    for _, p in kRuNames do
        local _, _, names = string.find(en, p[1])
        if names then return p[2] .. names end
    end
    return en
end

local function Status(text)
    if S.status == text then return end
    S.status = text
    LOG("SupCom 64 online: " .. text)
    table.insert(S.said, text)
    local screen = S.screen
    if screen and not IsDestroyed(screen) and screen.line then pcall(function() screen.line:SetText(Words(text)) end) end
end

-- what stops the battle, to the launcher (once): it calls the start off for everyone
local function Problem(text)
    if S.problem or S.launched then return end
    S.problem = text
    WARN("SupCom 64 online: the battle can't start: " .. text)
    Status(text)
    GpgNetSend('SC64Problem', text)
end

local function Mine()
    if not S.mine then
        if rawget(_G, 'moho64ui_GameIdentity') then S.mine = moho64ui_GameIdentity() or false else S.mine = { none = true } end
        if S.mine then  -- [editions375]
            local ok, limits = pcall(function() return import('/moho64ui/lua/identity_diff.lua').Limits() end)
            S.mine.limits = ok and limits or nil
        end
    end
    return S.mine
end

-- the parts of two identities that differ, in words, or nil (as lobby.lua's hook says them)
local kParts = { { 'program', "the program" }, { 'code', "the game code" }, { 'ours', "our scripts" },
    { 'limits', "the list of unit restrictions" } }
-- [editions375] the restrictions' list counts only in a battle that forbids units (identity_diff.lua)
local function Parts()
    if import('/moho64ui/lua/identity_diff.lua').Limited((S.config or {}).GameOptions) then return kParts end
    return { kParts[1], kParts[2], kParts[3] }
end
local function Differs(a, b, plain)  -- (plain: without the detail of which archive differs, PR-81)
    if not a or not b then return "the version check" end
    local parts = {}
    for _, p in Parts() do
        if a[p[1]] ~= b[p[1]] then
            local text = p[2]
            if p[1] == 'code' and not plain then  -- (PR-81: which archive differs, when both identities list their sources)
                local ok, detail = pcall(function() return import('/moho64ui/lua/identity_diff.lua').Detail(a, b) end)
                if ok and detail then text = text .. " [" .. detail .. "]" end
            end
            table.insert(parts, text)
        end
    end
    if table.getn(parts) == 0 then return nil end
    return table.concat(parts, " and ")
end
DiffersForTests = Differs  -- (ui/tests/ident_sources.lua: the host's line for a player whose game code differs)

-- (PR-152) what to do about a difference in the game's own archives, in English and Russian, 'long' | 'short' | 'tiny'
-- (identity_diff.lua's Hint); nil unless the game code differs and the difference is in gamedata archives
local function HintFor(a, b, size)
    if not a or not b then return nil end
    if a.code == b.code then return import('/moho64ui/lua/identity_diff.lua').LimitsHint(a, b, (S.config or {}).GameOptions) end  -- [editions375]
    local ok, hint = pcall(function() return import('/moho64ui/lua/identity_diff.lua').Hint(a, b, size) end)
    if ok then return hint end
    return nil
end
HintForTests = HintFor  -- (ui/tests/ident_hint.lua)

-- (the launcher's line for a cancelled start holds 300 characters, for all the problems together. Each level says less than
-- the one before: which archive differs (PR-81) and what to do about it (PR-152: long, short, tiny), then neither. Fit sends
-- the first level that fits; the game's log keeps the long hint of every player.)
local kLevels = {
    { detail = true, hint = 'long' }, { detail = true, hint = 'short' }, { detail = true, hint = 'tiny' },  -- [differs]
    { detail = false, hint = 'short' }, { detail = false, hint = 'tiny' }, { detail = true, hint = false }, { detail = false, hint = false },
}
local kLineChars = 290
local function Chars(text)  -- (UTF-8 continuation bytes are not characters)
    local _, marks = string.gsub(text, "[\128-\191]", "")
    return string.len(text) - marks
end
-- what the host says of one player whose game differs from its own, or nil
local function Sentence(name, a, b, level)
    local differs = Differs(a, b, not level.detail)
    if not differs then return nil end
    local hint = level.hint and HintFor(a, b, level.hint)
    return name .. "'s game differs from the host's: " .. differs .. ". " .. (hint or "Everyone needs the same version.")
end
-- [differs] (2026-12-23, TODO 53) The sentences for everyone whose game differs from the host's, and the names they are about.
-- `people`: { { name, identity }, ... }. When the others (two or more) have the same game and only the host's is another, the
-- host's is named, once: until ui-86 every other player was blamed for it. Players with the same other game share a sentence, so
-- the archive's name has room more often.
local function Same(a, b)
    if not a or not b then return false end
    for _, p in Parts() do if a[p[1]] ~= b[p[1]] then return false end end
    return true
end
local function DifferLines(mine, people, level)
    local groups, about = {}, {}
    for _, one in people do
        if Differs(mine, one.identity, true) then
            about[one.name] = true
            local found = false
            for _, g in groups do
                if Same(g.identity, one.identity) then found = g break end
            end
            if found then table.insert(found.names, one.name) else table.insert(groups, { identity = one.identity, names = { one.name } }) end
        end
    end
    local lines = {}
    local all = groups[1] and table.getn(groups[1].names) == table.getn(people)
    if all and table.getn(people) > 1 and groups[1].identity then
        local theirs = groups[1].identity
        local hint = level.hint and HintFor(theirs, mine, level.hint)
        table.insert(lines, "The host's game differs from everyone else's: " .. Differs(theirs, mine, not level.detail) .. ". "
            .. (hint or "Everyone needs the same version."))
    else
        for _, g in groups do
            table.sort(g.names)
            table.insert(lines, Sentence(table.concat(g.names, ", "), mine, g.identity, level))
        end
    end
    return lines, about
end
DifferLinesForTests = DifferLines  -- (ui/tests/ident_host.lua)
-- build(level) -> the list of problems at that level; the first level whose text fits (the last one when none does)
local function Fit(build)
    local problems
    for _, level in kLevels do
        problems = build(level)
        if Chars(table.concat(problems, " ")) <= kLineChars then break end
    end
    return problems
end
SentenceForTests, FitForTests = Sentence, Fit  -- (ui/tests/ident_hint.lua)

-- this copy's map and mods for a setup: { scenario, map, mods = { [uid] = id } }
local function ContentFor(config)
    local options = config and config.GameOptions or {}
    local scenario = options.ScenarioFile or ""
    local content = { scenario = string.lower(scenario), mods = {} }
    local folder = string.gsub(scenario, "[^/]*$", "")
    if folder ~= "" and rawget(_G, 'moho64ui_ContentId') then content.map = moho64ui_ContentId(folder) or "none" end
    local all = Mods.AllMods()
    for k, v in (config and config.GameMods) or {} do
        local uid = type(v) == 'table' and v.uid or v
        local mod = all[uid]
        content.mods[uid] = mod and mod.location and rawget(_G, 'moho64ui_ContentId') and moho64ui_ContentId(mod.location .. "/") or "none"
    end
    -- (a resumed online game: this copy's saved game, by its SHA-256 as the launcher checked it; task F)
    if config and config.SC64Resume then content.save = S.resumeSha or "none" end
    -- [cheats] (TODO 300) whether this game's launcher said that the lobby has cheats on (the engine's --online-cheats):
    -- a game that was not told plays without them, another battle than the others'
    content.cheats = HasCommandLineArg('/onlinecheats') and "on" or "off"
    return content
end

-- the setup's other people (players and observers), by their id: { [id] = name }, without this game's own
local function Others(config)
    local out = {}
    for _, p in (config and config.PlayerOptions) or {} do
        if p.Human and p.OwnerID and p.OwnerID ~= S.myId then out[p.OwnerID] = p.PlayerName or p.OwnerID end
    end
    for _, o in (config and config.Observers) or {} do
        if o.OwnerID and o.OwnerID ~= S.myId then out[o.OwnerID] = o.PlayerName or o.OwnerID end
    end
    return out
end

-- The setup as this copy launches it: its mods from its own copy, as FAF's lobby takes them (a mod it doesn't find
-- by its uid stays as the setup gives it)
local function Launchable(config)
    local out = {}
    for k, v in config do out[k] = v end
    local uids, given = {}, {}
    for _, v in config.GameMods or {} do
        local uid = type(v) == 'table' and v.uid or v
        if uid then uids[uid] = true; given[uid] = v end
    end
    local mods = Mods.GetGameMods(uids)
    local found = {}
    for _, m in mods do found[m.uid] = true end
    for uid, v in given do
        if not found[uid] and type(v) == 'table' and v.location then table.insert(mods, v) end
    end
    out.GameMods = mods
    return out
end

-- the interface's skin by this player's faction, as FAF's lobby sets it at the launch (observers: the UEF's)
local function SetSkin(config)
    local skin = 'uef'
    for _, p in config.PlayerOptions or {} do
        if p.Human and p.OwnerID == S.myId and kFactions[p.Faction] then
            skin = kFactions[p.Faction]
            pcall(function() import('/lua/user/prefs.lua').SetToCurrentProfile('LoadingFaction', p.Faction) end)
        end
    end
    pcall(function() import('/lua/ui/uiutil.lua').SetCurrentSkin(skin) end)
end

-- [waitlist] (2026-12-27, TODO 167, a player: "There's not enough information here about connections") The screen while the
-- games connect: every person of the battle on a line of their own, with where their game is, the ping to it, the time
-- waited and when the start is given up. Before, its title stood off the screen and its one line was cut in half: both were
-- centred in the plain background, whose own width and height are 0 (now: in the window's frame).
local kWait = {
    away = { "Not here yet: their game is still starting", 'FFFFB43C' },
    here = { "Connected, getting ready", 'FF8FC7FF' },
    linking = { "Connecting to the other players", 'FF8FC7FF' },
    ready = { "Ready", 'FF5BE38A' },
    host = { "Host", 'FF5BE38A' },
}

-- the battle's people in the setup's order: { id, name, colour }; before a joiner has the setup, whoever the connections name
local function People()
    local out, seen = {}, {}
    local function Add(id, name, colour)
        if id and not seen[id] then seen[id] = true table.insert(out, { id = id, name = name or id, colour = colour }) end
    end
    local palette = {}
    pcall(function() palette = import('/lua/gamecolors.lua').GameColors.PlayerColors end)
    for _, p in (S.config and S.config.PlayerOptions) or {} do
        if p.Human then Add(p.OwnerID, p.PlayerName, palette[p.PlayerColor or 0]) end
    end
    for _, o in (S.config and S.config.Observers) or {} do Add(o.OwnerID, o.PlayerName) end
    if not S.config and S.comm then
        pcall(function() Add(S.myId, S.comm:GetLocalPlayerName()) end)
        for _, p in S.comm:GetPeers() or {} do Add(p.id, p.name) end
    end
    return out
end

-- where a person's game is, one of kWait's: the host knows it of everyone and tells the others (SC64Wait)
local function StateOf(id)
    if id == S.hostId then return 'host' end
    if S.isHost then
        local p = S.peers[id]
        return p and p.ready and 'ready' or p and p.here and 'here' or 'away'
    end
    local told = S.states and S.states[id]
    return kWait[told] and told or (id == S.myId and 'here' or 'away')
end

local function DrawScreen()
    local bg = S.screen
    if not bg or IsDestroyed(bg) or not bg.rows then return end
    local UIUtil = import('/lua/ui/uiutil.lua')
    local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
    local pings, linked = {}, {}
    if S.comm then
        pcall(function()
            for _, p in S.comm:GetPeers() or {} do pings[p.id], linked[p.id] = p.ping, p.status == 'Established' end
        end)
    end
    local people = (not S.isHost or S.hostId) and People() or {}  -- (nobody's state is known before the host's own game is up)
    local missing = 0
    for k, who in people do
        local row = bg.rows[k]
        if not row then
            row = {}
            row.name = UIUtil.CreateText(bg, "", 16, UIUtil.bodyFont)
            row.state = UIUtil.CreateText(bg, "", 16, UIUtil.bodyFont)
            row.ping = UIUtil.CreateText(bg, "", 16, UIUtil.bodyFont)
            row.colour = import('/lua/maui/bitmap.lua').Bitmap(bg)  -- (a square in the army's colour: a dark name could not be read)
            row.colour.Width:Set(12)
            row.colour.Height:Set(12)
            row.colour.Left:Set(function() return math.floor(bg.table.Left()) end)
            row.colour.Top:Set(function() return math.floor(row.name.Top() + (row.name.Height() - 12) / 2) end)
            local y = (k - 1) * 26
            row.name.Left:Set(function() return math.floor(bg.table.Left() + 22) end)
            row.state.Left:Set(function() return math.floor(bg.table.Left() + 230) end)
            row.ping.Right:Set(function() return math.floor(bg.table.Right()) end)
            for _, t in { row.name, row.state, row.ping } do t.Top:Set(function() return math.floor(bg.table.Top() + y) end) end
            bg.rows[k] = row
        end
        local state = StateOf(who.id)
        if state == 'away' or state == 'here' or state == 'linking' then missing = missing + 1 end
        if S.config and S.logged[who.id] ~= state then  -- [start2] (the log shows whose game was where, and when)
            S.logged[who.id] = state
            LOG("SupCom 64 online: " .. tostring(who.name) .. ": " .. state)
        end
        local me = who.id == S.myId
        row.name:SetText(me and string.format(Words("%s (you)"), who.name) or who.name)
        row.name:SetColor('FFEFEAFF')
        row.colour:SetSolidColor(who.colour or '00000000')
        row.state:SetText(Words(kWait[state][1]))
        row.state:SetColor(kWait[state][2])
        row.ping:SetText(not me and linked[who.id] and pings[who.id] and string.format(Words("%d ms"), pings[who.id]) or "")
        row.ping:SetColor('FF9AA4C0')
    end
    for k = table.getn(people) + 1, table.getn(bg.rows) do
        for _, t in { bg.rows[k].name, bg.rows[k].state, bg.rows[k].ping } do t:SetText("") end
        bg.rows[k].colour:SetSolidColor('00000000')
    end
    bg.count = math.max(1, table.getn(people))
    bg.high:Set(bg.count * 26)
    local waited = math.floor(Clock() - S.since)
    local text = string.format(Words("Waiting for %d:%02d"), math.floor(waited / 60), math.mod(waited, 60))
    if missing > 0 and not S.problem then
        text = text .. string.format(Words(". If somebody never comes, everyone goes back to the lobby after %d minutes."), math.floor(kConnectSeconds / 60))
    end
    bg.foot:SetText(S.problem and "" or text)
end

local function ShowScreen()
    if S.screen and not IsDestroyed(S.screen) then return end
    S.since = S.since or Clock()
    local ok, why = pcall(function()
        local UIUtil = import('/lua/ui/uiutil.lua')
        local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
        local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
        local Group = import('/lua/maui/group.lua').Group
        local root = GetFrame(0)
        local bg = Bitmap(root)
        bg:SetSolidColor('FF05040B')
        LayoutHelpers.FillParent(bg, root)
        bg.Depth:Set(function() return root.Depth() + 50 end)
        bg.high = import('/lua/lazyvar.lua').Create(26)
        bg.table = Group(bg)
        bg.table.Width:Set(640)
        bg.table.Height:Set(function() return bg.high() end)
        LayoutHelpers.AtCenterIn(bg.table, root, 10)
        local title = UIUtil.CreateText(bg, Words("STARTING THE ONLINE BATTLE"), 30, UIUtil.titleFont)
        title:SetColor('FF00E8FF')
        LayoutHelpers.AtHorizontalCenterIn(title, root)
        title.Bottom:Set(function() return math.floor(bg.table.Top() - 62) end)
        local line = UIUtil.CreateText(bg, Words(S.status or "Connecting"), 16, UIUtil.bodyFont)
        line:SetColor('FFEFEAFF')
        LayoutHelpers.AtHorizontalCenterIn(line, root)
        line.Bottom:Set(function() return math.floor(bg.table.Top() - 24) end)
        local foot = UIUtil.CreateText(bg, "", 14, UIUtil.bodyFont)
        foot:SetColor('FF9AA4C0')
        LayoutHelpers.AtHorizontalCenterIn(foot, root)
        foot.Top:Set(function() return math.floor(bg.table.Bottom() + 24) end)
        bg.line, bg.title, bg.foot, bg.rows = line, title, foot, {}
        S.screen = bg
    end)
    if not ok then WARN("SupCom 64 online: the starting screen: " .. tostring(why)) return end
    ForkThread(function()
        local told = 0
        while S.screen and not IsDestroyed(S.screen) do
            local ok, why = pcall(DrawScreen)
            if not ok then WARN("SupCom 64 online: the starting screen: " .. tostring(why)) return end
            -- (the host tells every game that has come where the others are)
            if S.isHost and S.comm and S.config and not S.launching and not S.problem and Clock() - told >= 1 then
                told = Clock()
                local states = {}
                for _, who in People() do states[who.id] = StateOf(who.id) end
                pcall(function() S.comm:BroadcastData({ Type = 'SC64Wait', States = states, Waited = Clock() - S.since }) end)
            end
            WaitSeconds(0.25)
        end
    end)
end

local function SendTo(id, data)
    local ok, why = pcall(function() S.comm:SendData(id, data) end)
    if not ok then WARN("SupCom 64 online: " .. tostring(data.Type) .. " to " .. tostring(id) .. ": " .. tostring(why)) end
    return ok
end

local function Launch(config)
    if S.launching then return end
    S.launching = true
    SetSkin(config)
    local launch = Launchable(config)
    -- (a resumed online game: each game catches up from its own copy of the save, the file its launcher fetched)
    if launch.SC64Resume then
        local resume = {}
        for k, v in launch.SC64Resume do resume[k] = v end
        if S.resumeFile then resume.File = S.resumeFile end
        launch.SC64Resume = resume
        Status("Catching up with the saved game: every player's game alike")
    end
    local ok, why = pcall(function() S.comm:LaunchGame(launch) end)
    if not ok then Problem("The game couldn't start the battle: " .. tostring(why)) end
end

-- [start2] (TODO 356, 2027-01-01, a player's game: the battle began for the host and one player; the two others never got the
-- word and waited without one.) The start in two steps: the host asks every game once more, and begins only when each has
-- answered. The word itself is then a few bytes, and every game that gets it hands it on to the others before it begins: a
-- player the host's own word does not reach still hears it. Whoever hears nothing more from the host is told so.
local function Agreed(others)
    S.take = tostring(math.floor(Clock() * 1000))
    local ok, why = pcall(function() S.comm:BroadcastData({ Type = 'SC64Take', Take = S.take }) end)
    if not ok then Problem("The host's game couldn't send the launch: " .. tostring(why)) return false end
    local from = Clock()
    while S.comm and not S.launching and not S.problem do
        local waiting = {}
        for id, name in others do
            if not (S.peers[id] and S.peers[id].took == S.take) then table.insert(waiting, name) end
        end
        if table.getn(waiting) == 0 then return true end
        table.sort(waiting)
        local names = table.concat(waiting, ", ")
        if Clock() - from > kAnswerSeconds then
            Problem(names .. (table.getn(waiting) > 1 and "'s games" or "'s game") .. " stopped answering right before the start.")
        elseif Clock() - from > 3 then
            Status("Waiting for " .. names .. " to answer the start")
        end
        WaitFrames(1)
    end
    return false
end

-- the host: waits for every other player's Ready, compares, launches (or says what stops it)
local function HostThread()
    local from = Clock()
    while S.comm and not S.launching and not S.problem do
        local others = Others(S.config)
        local waiting = {}
        for id, name in others do
            if not (S.peers[id] and S.peers[id].ready) then table.insert(waiting, name) end
        end
        if not Mine() then
            Status("This PC's version check is being made (once after an install or an update)")
        elseif table.getn(waiting) > 0 then
            Status("Waiting for " .. table.concat(waiting, ", ") .. " to connect")
        else
            local mine = ContentFor(S.config)
            local function Build(level)
                local problems = {}
                if mine.map == "none" then table.insert(problems, "The host doesn't have this map.") end
                local people = {}
                for id, name in others do table.insert(people, { name = name, identity = S.peers[id].identity }) end
                local lines, about = DifferLines(Mine(), people, level)
                for _, line in lines do table.insert(problems, line) end
                for id, name in others do
                    local p = S.peers[id]
                    if about[name] then
                        -- (said above)
                    elseif not p.content or p.content.scenario ~= mine.scenario then
                        table.insert(problems, name .. "'s game didn't check this map.")
                    else
                        if p.content.map ~= mine.map then
                            table.insert(problems, name .. (p.content.map == "none" and " doesn't have this map." or "'s copy of this map differs from the host's."))
                        end
                        for uid, mod in mine.mods do
                            local theirs = (p.content.mods or {})[uid]
                            if theirs ~= mod then
                                local title = (Mods.AllMods()[uid] or {}).name or uid
                                table.insert(problems, name .. (theirs == "none" and " doesn't have the mod " or "'s copy of the mod ") .. title .. (theirs == "none" and "." or " differs from the host's."))
                            end
                        end
                        if (p.content.cheats or "off") ~= mine.cheats then
                            table.insert(problems, mine.cheats == "on" and (name .. "'s game was not told that cheats are on. Their launcher needs an update.")
                                or (name .. "'s game was told that cheats are on, the host's was not. The host's launcher needs an update."))
                        end
                        if mine.save and p.content.save ~= mine.save then
                            table.insert(problems, name .. (p.content.save == "none" and " doesn't have the saved game." or "'s copy of the saved game differs from the host's."))
                        end
                    end
                end
                return problems
            end
            local problems = Fit(Build)
            for id, name in others do  -- (the log keeps the whole hint, whichever level was sent)
                local p = S.peers[id]
                local hint = p and HintFor(Mine(), p.identity, 'long')
                if hint then LOG("SupCom 64 online: what to do about " .. name .. "'s game: " .. hint) end
            end
            if table.getn(problems) > 0 then
                Problem(table.concat(problems, " "))
                return
            end
            if not Agreed(others) then return end
            Status("Everyone is connected: the battle starts")
            local ok, why = pcall(function() S.comm:BroadcastData({ Type = 'Launch', Take = S.take }) end)
            if not ok then Problem("The host's game couldn't send the launch: " .. tostring(why)) return end
            Launch(S.config)
            return
        end
        if Clock() - from > kConnectSeconds then
            Problem(table.getn(waiting) > 0 and (table.concat(waiting, ", ") .. (table.getn(waiting) > 1 and "'s games" or "'s game") .. " didn't connect in time.")
                or "The host's version check took too long.")
            return
        end
        WaitSeconds(0.25)
    end
end

-- [start2] how long nothing came from the host's game: its link's silence (a game that runs sends something every 2 s), and
-- once it has asked for the start, its words' (it says where everyone is every second until it begins)
local function HostSilence()
    local silent = S.take and Clock() - S.heard or 0
    for _, p in S.comm:GetPeers() or {} do
        if p.id == S.hostId then silent = math.max(silent, (p.quiet or 0) / 1000) end
    end
    return silent
end

-- [start2] a joiner that is ready: when the host's game is not heard any more and no word to start came either, the player is
-- told, and after a minute goes back to the lobby
local function ReadyThread()
    while S.comm and not S.launching and not S.problem do
        local silent = HostSilence()
        if silent > kLostSeconds then
            Problem("The host's game stopped answering right before the start: " .. tostring(S.comm:GetLocalPlayerName()) .. "'s game never got the word to begin.")
            return
        end
        Status(silent > kSilentSeconds and "The host's game isn't answering: waiting for it" or S.readyLine)
        WaitSeconds(0.25)
    end
end

-- a joiner, with the setup: Ready once connected to everyone in it and its version check made
local function JoinerThread()
    while S.comm and not S.launching and not S.problem and S.config do
        local others = Others(S.config)
        local status = {}
        for _, p in S.comm:GetPeers() or {} do status[p.id] = p.status end
        local waiting = {}
        for id, name in others do
            if id ~= S.hostId and status[id] ~= 'Established' then table.insert(waiting, name) end
        end
        if not Mine() then
            Status("This PC's version check is being made (once after an install or an update)")
        elseif table.getn(waiting) > 0 then
            Status("Connecting to " .. table.concat(waiting, ", "))
        else
            local content = ContentFor(S.config)
            if SendTo(S.hostId, { Type = 'SC64Ready', Identity = Mine(), Content = content }) then
                S.readyLine = content.map == "none" and "You don't have this map: the host's game will say so"
                    or "Connected: the host's game starts the battle when everyone is"
                ReadyThread()
                return
            end
        end
        WaitSeconds(0.25)
    end
end

local Comm = Class(moho.lobby_methods) {
    Hosting = function(self)
        S.myId = self:GetLocalPlayerID()
        S.hostId = S.myId
        Status("Waiting for the other players' games")
        ForkThread(HostThread)
    end,

    ConnectionToHostEstablished = function(self, myID, myName, hostID)
        S.myId, S.hostId = myID, hostID
        Status("Connected to the host's game: waiting for the setup")
        SendTo(hostID, { Type = 'SC64Hello' })
    end,

    ConnectionFailed = function(self, reason)
        Problem(tostring(self:GetLocalPlayerName()) .. "'s game couldn't reach the host's (" .. tostring(reason) .. ").")
    end,

    EstablishedPeers = function(self, uid, peers) end,

    DataReceived = function(self, data)
        local from = data.SenderID
        if from == S.hostId then S.heard = Clock() end  -- [start2]
        if data.Type == 'SC64Hello' and S.isHost then
            local p = S.peers[from] or {}
            S.peers[from] = p
            p.name, p.here = data.SenderName, true
            if S.config then SendTo(from, { Type = 'SC64Setup', GameConfig = S.config }) end
        elseif data.Type == 'SC64Ready' and S.isHost then
            local p = S.peers[from] or {}
            S.peers[from] = p
            p.name, p.ready = data.SenderName, true
            p.identity = type(data.Identity) == 'table' and data.Identity or nil
            p.content = type(data.Content) == 'table' and data.Content or nil
        elseif data.Type == 'SC64Setup' and from == S.hostId and not S.isHost and type(data.GameConfig) == 'table' then
            if not S.config then
                S.config = data.GameConfig
                ForkThread(JoinerThread)
            end
        elseif data.Type == 'SC64Wait' and from == S.hostId and not S.isHost and type(data.States) == 'table' then
            S.states = data.States  -- ([waitlist] where everyone's game is, as the host sees it)
            if type(data.Waited) == 'number' then S.since = Clock() - data.Waited end
        elseif data.Type == 'SC64Take' and from == S.hostId and not S.isHost and S.config and not S.launching then
            S.take = data.Take
            SendTo(from, { Type = 'SC64Took', Take = S.take })
        elseif data.Type == 'SC64Took' and S.isHost and S.peers[from] then
            S.peers[from].took = data.Take
        elseif data.Type == 'Launch' and not S.isHost and S.take and data.Take == S.take and not S.launching and not S.problem then
            if from ~= S.hostId then LOG("SupCom 64 online: the word to start came from " .. tostring(data.SenderName) .. "'s game, the host's own did not arrive") end
            Status("The battle starts")
            for id, _ in Others(S.config) do
                if id ~= S.hostId and id ~= from then SendTo(id, { Type = 'Launch', Take = S.take }) end
            end
            Launch(S.config)
        end
    end,

    PeerDisconnected = function(self, peerName, peerID)
        if S.launching or S.launched then return end
        if S.isHost then Problem(tostring(peerName) .. " left before the battle.") end
        if S.peers[peerID] then S.peers[peerID].ready, S.peers[peerID].here = false, false end
    end,

    Ejected = function(self, reason)
        Problem(tostring(self:GetLocalPlayerName()) .. "'s game was refused by the host's (" .. tostring(reason) .. ").")
    end,

    SystemMessage = function(self, text) LOG("SupCom 64 online: the lobby: " .. tostring(text)) end,

    GameConfigRequested = function(self) end,

    LaunchFailed = function(self, reasonKey)
        S.launching = false
        Problem("The battle couldn't start: " .. tostring(LOC(reasonKey or "")))
    end,

    GameLaunched = function(self)
        S.launched = true
        rawset(_G, 'SC64BattleLaunched', true)  -- (the menu's loop leaves the launcher's link to the battle: ui/menus/main.lua's hook)
        LOG("SupCom 64 online: the battle has started")
        GpgNetSend('GameState', 'Launching')
        if S.screen and not IsDestroyed(S.screen) then S.screen:Destroy() end
        S.screen = false
        pcall(function() import('/lua/ui/menus/menucommon.lua').MenuCleanup() end)
        S.comm = false
        self:Destroy()
        pcall(function()
            if not DebugFacilitiesEnabled() then
                IN_ClearKeyMap()
                IN_AddKeyMapTable(import("/lua/keymap/keymapper.lua").GetKeyMappings(false))
            end
        end)
    end,
}

-- The launcher's link calls these, as it would FAF's lobby.lua (main.lua's hook)
function CreateLobby(protocol, port, name, uid)
    S.comm = InternalCreateLobby(Comm, protocol, port, 17, name, uid, nil)
    if not S.comm then
        Problem(tostring(name) .. "'s game couldn't open its network port " .. tostring(port) .. ". Most likely another program on that PC uses it. Start the battle again: the game then normally gets another port.")
        return nil
    end
    ShowScreen()
    Status("Connecting")
    Mine()  -- (the first ask starts the version check, on a thread of its own)
    return S.comm
end

-- the host's setup, from its launcher: the session text Skirmish's --session takes (GameConfig = {...}), which the
-- launcher has checked holds only that table (no calls, no functions); read here with nothing else in reach
function SetSetup(text)
    local chunk, why = loadstring(tostring(text or ""), "=the launcher's setup")
    if not chunk then return Problem("The host's setup couldn't be read: " .. tostring(why)) end
    local env = {}
    setfenv(chunk, env)
    local ok, err = pcall(chunk)
    if not ok or type(env.GameConfig) ~= 'table' or type(env.GameConfig.GameOptions) ~= 'table' or type(env.GameConfig.PlayerOptions) ~= 'table' then
        return Problem("The host's setup isn't a game configuration: " .. tostring(err or "no GameConfig"))
    end
    S.config = env.GameConfig
    S.config.Observers = S.config.Observers or {}
    -- [coop] (2026-12-27) a campaign mission with partners: its own armies beside the players'
    -- (a saved mission resumed needs none of it: the engine takes the setup from the save)
    local together = S.config.GameOptions.ReforgedCoop
    if (together == 'on' or together == 'shared') and not S.config.SC64Resume then
        local ok2, made, reason = pcall(function() return import('/moho64ui/reforged/coop_setup.lua').MissionSetup(S.config) end)
        if not ok2 or not made then return Problem("The mission's setup couldn't be made: " .. tostring(ok2 and reason or made)) end
        S.config = made
    end
    LOG("SupCom 64 online: the setup: " .. tostring(S.config.GameOptions.ScenarioFile))
end

-- (a resumed online game: this copy's saved game, as its launcher fetched and checked it)
function SetResumeFile(path, sha)
    S.resumeFile, S.resumeSha = tostring(path or ""), tostring(sha or "")
    LOG("SupCom 64 online: the saved game to resume: " .. S.resumeFile .. " (" .. string.sub(S.resumeSha, 1, 8) .. ")")
end

function HostGame(gameName, scenario, singlePlayer)
    if not S.comm then return end
    S.isHost = true
    if not S.config then return Problem("The host's game has no setup from its launcher.") end
    -- (tests only: the host's game slow to host, so that the joiners' connections come first; game fix 15)
    local delay = rawget(_G, 'SC64_TEST_HOST_DELAY')
    if delay then
        ForkThread(function() WaitSeconds(delay) if S.comm then S.comm:HostGame() end end)
    else
        S.comm:HostGame()
    end
end

function JoinGame(address, asObserver, hostName, hostID)
    if not S.comm then return end
    S.comm:JoinGame(address, hostName, hostID)
end

function ConnectToPeer(address, name, id)
    if S.comm then S.comm:ConnectToPeer(address, name, id) end
end

function DisconnectFromPeer(id)
    if S.comm then S.comm:DisconnectFromPeer(id) end
end

-- (for the tests: the screen and its line without a lobby)
function ShowForTests() ShowScreen() end
function StatusForTests(text) Status(text) end
