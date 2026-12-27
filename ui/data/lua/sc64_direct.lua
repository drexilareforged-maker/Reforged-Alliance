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
          launching = false, launched = false, said = {}, screen = false, mine = false }
local S = State
local kConnectSeconds = 240  -- (a fresh install's first version check takes 30 s and more: game fix 13)
local kFactions = { 'uef', 'aeon', 'cybran', 'seraphim' }

local function Clock() return (rawget(_G, 'moho64ui_WallSeconds') or GetSystemTimeSeconds)() end

local function Status(text)
    if S.status == text then return end
    S.status = text
    LOG("SupCom 64 online: " .. text)
    table.insert(S.said, text)
    local screen = S.screen
    if screen and not IsDestroyed(screen) and screen.line then pcall(function() screen.line:SetText(text) end) end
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
    end
    return S.mine
end

-- the parts of two identities that differ, in words, or nil (as lobby.lua's hook says them)
local kParts = { { 'program', "the program" }, { 'code', "the game code" }, { 'ours', "our scripts" } }
local function Differs(a, b, plain)  -- (plain: without the detail of which archive differs, PR-81)
    if not a or not b then return "the version check" end
    local parts = {}
    for _, p in kParts do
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
    if not a or not b or a.code == b.code then return nil end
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
    for _, p in kParts do if a[p[1]] ~= b[p[1]] then return false end end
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

local function ShowScreen()
    if S.screen and not IsDestroyed(S.screen) then return end
    local ok, why = pcall(function()
        local UIUtil = import('/lua/ui/uiutil.lua')
        local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
        local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
        local root = GetFrame(0)
        local bg = Bitmap(root)
        bg:SetSolidColor('FF05040B')
        LayoutHelpers.FillParent(bg, root)
        bg.Depth:Set(function() return root.Depth() + 50 end)
        local title = UIUtil.CreateText(bg, "STARTING THE ONLINE BATTLE", 30, UIUtil.titleFont)
        title:SetColor('FF00E8FF')
        LayoutHelpers.AtCenterIn(title, bg, -40)
        local line = UIUtil.CreateText(bg, S.status or "Connecting", 16, UIUtil.bodyFont)
        line:SetColor('FFEFEAFF')
        LayoutHelpers.Below(line, title, 18)
        LayoutHelpers.AtHorizontalCenterIn(line, bg)
        bg.line = line
        S.screen = bg
    end)
    if not ok then WARN("SupCom 64 online: the starting screen: " .. tostring(why)) end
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
            Status("Everyone is connected: the battle starts")
            local ok, why = pcall(function() S.comm:BroadcastData({ Type = 'Launch', GameConfig = S.config }) end)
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
                Status(content.map == "none" and "You don't have this map: the host's game will say so"
                    or "Connected: the host's game starts the battle when everyone is")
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
        if data.Type == 'SC64Hello' and S.isHost then
            local p = S.peers[from] or {}
            S.peers[from] = p
            p.name = data.SenderName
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
        elseif data.Type == 'Launch' and from == S.hostId and not S.isHost and type(data.GameConfig) == 'table' then
            Status("The battle starts")
            Launch(data.GameConfig)
        end
    end,

    PeerDisconnected = function(self, peerName, peerID)
        if S.launching or S.launched then return end
        if S.isHost then Problem(tostring(peerName) .. " left before the battle.") end
        if S.peers[peerID] then S.peers[peerID].ready = false end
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
        Problem(tostring(name) .. "'s game couldn't open its network port.")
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
    if S.config.GameOptions.ReforgedCoop == 'on' then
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
