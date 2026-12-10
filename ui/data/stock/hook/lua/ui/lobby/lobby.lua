-- FA Remastered: our AI's per-slot options in the lobby (this file is a hook: the program reads it after the game's
-- /lua/ui/lobby/lobby.lua, which stays as it is). The slot's AI key carries type and skill only (our aitypes hook);
-- personality, aggression, economy and teacher mode are options of the slot (docs/ai-architecture.md 2.7, 2.8),
-- kept in its PlayerOptions (our playerdata hook gives every slot the four keys) and so sent to the other players
-- and into the launch as the slot's other options are.
--   A slot with our AI has "Remastered AI Settings..." first in its name's list: a small dialog of the four, which
--   the host changes and the other players only see. Another of our AIs picked for the same slot keeps them.
--   The slot's row shows the settings that differ from the defaults after the AI's name, as much as fits: in words,
--   else in short ("Rusher A+1 E-2 T"), else "(...)" (the dialog has them).
-- The lobby keeps its controls (GUI) and its connection (lobbyComm) in locals of its module, which a hook does not
-- see: they are read through the game's SetSlotInfo, which uses both. If a later lobby changes that, the entry and
-- the dialog are left out and the slots stay as the game makes them.
-- [menu-skirmish] (2026-12-09, game ui-51) only on a lobby that has GetAIPlayerData: the original game's has none, and
-- reading it stopped the whole lobby loading (the main menu's Skirmish did nothing; the launcher's battles never load this file)
if rawget(getfenv(1), 'GetAIPlayerData') then
    local kSettingsKey = 'remaster_ai_settings'
    local kChoices = {
        {
            key = 'RemasterPersonality', label = "Personality",
            values = {
                { key = 'random', text = "Random" },
                { key = 'balanced', text = "Balanced" },
                { key = 'rusher', text = "Rusher" },
                { key = 'turtle', text = "Turtle" },
            },
        },
        {
            key = 'RemasterAggression', label = "Aggression",
            values = {
                { key = -2, text = "-2  Defensive" }, { key = -1, text = "-1" }, { key = 0, text = "0  Normal" },
                { key = 1, text = "+1" }, { key = 2, text = "+2  Aggressive" },
            },
        },
        {
            key = 'RemasterEconomy', label = "Economy",
            values = {
                { key = -2, text = "-2  Army first" }, { key = -1, text = "-1" }, { key = 0, text = "0  Normal" },
                { key = 1, text = "+1" }, { key = 2, text = "+2  Economy first" },
            },
        },
        {
            key = 'RemasterTeacher', label = "Teacher Mode",
            values = { { key = 'off', text = "Off" }, { key = 'on', text = "On" } },
        },
    }

    local function IsOurs(aiKey)
        return type(aiKey) == 'string' and string.sub(aiKey, 1, 10) == 'remastered'
    end
    local function OursIn(playerInfo)
        return playerInfo and not playerInfo.Human and IsOurs(playerInfo.AIPersonality)
    end

    local RemasterGameSetSlotInfo = SetSlotInfo
    local RemasterGoneSaid = {}
    local function LobbyLocal(name)
        for i = 1, 200 do
            local n, v = debug.getupvalue(RemasterGameSetSlotInfo, i)
            if not n then
                -- (the game's script has no such local any more, a FAF update: said once, so that the feature that
                -- is left out does not go in silence; the lab's hook_contract.py says the same before a push)
                if not RemasterGoneSaid[name] then
                    RemasterGoneSaid[name] = true
                    WARN("FA Remastered: /lua/ui/lobby/lobby.lua has no local '" .. tostring(name) .. "' where our hook reads it: a feature of ours is left out")
                end
                return nil
            end
            if n == name then return v end
        end
    end

    -- the settings that differ from the defaults: "Rusher, A+1, E-2, Teacher", or short "Rusher A+1 E-2 T"
    function RemasterAISettingsText(playerInfo, short)
        local parts = {}
        local personality = playerInfo.RemasterPersonality
        if personality and personality ~= 'random' then
            for _, v in kChoices[1].values do
                if v.key == personality then table.insert(parts, v.text) end
            end
        end
        local function signed(letter, value)
            value = tonumber(value) or 0
            if value > 0 then table.insert(parts, letter .. '+' .. value)
            elseif value < 0 then table.insert(parts, letter .. value) end
        end
        signed('A', playerInfo.RemasterAggression)
        signed('E', playerInfo.RemasterEconomy)
        if playerInfo.RemasterTeacher == 'on' then table.insert(parts, short and "T" or "Teacher") end
        return table.concat(parts, short and " " or ", ")
    end

    -- the four in one line for the log: "rusher 2 -1 off"
    local function SettingsLine(playerInfo)
        local parts = {}
        for _, choice in kChoices do table.insert(parts, tostring(playerInfo[choice.key])) end
        return table.concat(parts, " ")
    end

    -- another of our AIs picked for a slot that has one keeps the slot's settings. Each of our AIs added, and each
    -- setting changed in the dialog, is a line in the log ("FA Remastered lobby: ..."): the order of a player's steps
    -- for a later look (Chris's second test, 2026-11-04: of four slots set, two reached the launch, not reproduced by
    -- ui/tests/lobby_aislots.lua nor lobby_secondvisit.lua)
    local RemasterGameGetAIPlayerData = GetAIPlayerData
    function GetAIPlayerData(name, AIPersonality, slot)
        local data = RemasterGameGetAIPlayerData(name, AIPersonality, slot)
        local old = GetGameSettings().PlayerOptions[slot]
        if IsOurs(AIPersonality) then
            local kept = OursIn(old)
            if kept then
                for _, choice in kChoices do data[choice.key] = old[choice.key] end
            end
            local had = not old and "nobody" or old.Human and "a player" or tostring(old.AIPersonality)
            LOG("FA Remastered lobby: slot " .. tostring(slot) .. ": " .. AIPersonality .. ", " .. SettingsLine(data) ..
                (kept and " (kept from the slot's " .. had .. ")" or " (the defaults: the slot had " .. had .. ")"))
        end
        return data
    end

    -- the dialog of the four for the AI in `slot`: the host's to change, the other players' to see
    function ShowRemasterAISettings(slot)
        local GUI, lobbyComm = LobbyLocal('GUI'), LobbyLocal('lobbyComm')
        local players = GetGameSettings().PlayerOptions
        if not GUI or not lobbyComm or not OursIn(players[slot]) then return end
        local editable = lobbyComm:IsHost()
        if GUI.remasterAISettings then GUI.remasterAISettings:Close() end
        local UIUtil = import('/lua/ui/uiutil.lua')
        local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
        local Group = import('/lua/maui/group.lua').Group
        local Combo = import('/lua/ui/controls/combo.lua').Combo
        local Popup = import('/lua/ui/controls/popups/popup.lua').Popup

        local content = Group(GUI)
        LayoutHelpers.SetDimensions(content, 420, 80 + 40 * table.getn(kChoices) + 50)
        local dialog = Popup(GUI, content)
        GUI.remasterAISettings = dialog
        local closed = dialog.OnClosed
        dialog.OnClosed = function(self)
            if GUI.remasterAISettings == self then GUI.remasterAISettings = nil end
            closed(self)
        end

        local title = UIUtil.CreateText(content, "Remastered AI, slot " .. slot, 20, UIUtil.titleFont)
        LayoutHelpers.AtHorizontalCenterIn(title, content)
        LayoutHelpers.AtTopIn(title, content, 15)
        local who = UIUtil.CreateText(content, players[slot].PlayerName .. (editable and "" or "  (set by the host)"), 14, UIUtil.bodyFont)
        LayoutHelpers.AtHorizontalCenterIn(who, content)
        LayoutHelpers.AtTopIn(who, content, 45)

        dialog.combos = {}
        for row, choice in kChoices do
            local label = UIUtil.CreateText(content, choice.label, 16, UIUtil.bodyFont)
            LayoutHelpers.AtLeftTopIn(label, content, 25, 40 + 40 * row)
            local combo = Combo(content, 14, table.getn(choice.values), false, nil, "UI_Tab_Rollover_01", "UI_Tab_Click_01")
            LayoutHelpers.SetWidth(combo, 200)
            LayoutHelpers.AtRightTopIn(combo, content, 25, 40 + 40 * row)
            local texts, at = {}, 1
            for i, v in choice.values do
                table.insert(texts, v.text)
                if v.key == players[slot][choice.key] then at = i end
            end
            combo:AddItems(texts, at)
            local key, values = choice.key, choice.values
            combo.OnClick = function(self, index, text)
                local playerInfo = GetGameSettings().PlayerOptions[slot]
                if OursIn(playerInfo) and values[index] then
                    SetPlayerOption(slot, key, values[index].key)
                    LOG("FA Remastered lobby: slot " .. slot .. ": " .. key .. " " .. tostring(values[index].key) ..
                        ", now " .. SettingsLine(GetGameSettings().PlayerOptions[slot]))
                end
            end
            if not editable then combo:Disable() end
            dialog.combos[choice.key] = combo
        end

        local ok = UIUtil.CreateButtonWithDropshadow(content, '/BUTTON/medium/', LOC("<LOC _Close>Close"))
        LayoutHelpers.AtHorizontalCenterIn(ok, content)
        LayoutHelpers.AtBottomIn(ok, content, 10)
        ok.OnClick = function(self) dialog:Close() end
        dialog.closeButton = ok
        return dialog
    end

    -- the row's text: the name and as much of the settings as fits (measured in the list's font, a little larger than
    -- the row's, so it errs on the short side)
    local function ShownName(combo, playerInfo)
        local name = GetPlayerDisplayName(playerInfo)
        local long = RemasterAISettingsText(playerInfo, false)
        if long == "" then return name end
        local room = combo.Width() - 24
        for _, text in { name .. " (" .. long .. ")", name .. " (" .. RemasterAISettingsText(playerInfo, true) .. ")" } do
            if combo._list:GetStringAdvance(text) <= room then return text end
        end
        return name .. " (...)"
    end

    -- a slot with our AI: the settings first in its list (the host's own entries and their tooltips after it)
    function SetSlotInfo(slotNum, playerInfo)
        RemasterGameSetSlotInfo(slotNum, playerInfo)
        local GUI = LobbyLocal('GUI')
        local slot = GUI and GUI.slots and GUI.slots[slotNum]
        local combo = slot and slot.name
        if not combo or not OursIn(playerInfo) then return end
        if not combo.RemasterSettings then
            combo.RemasterSettings = true
            local gameOnClick = combo.OnClick
            combo.OnClick = function(self, index, text)
                if self.slotKeys and self.slotKeys[index] == kSettingsKey then
                    ShowRemasterAISettings(slotNum)
                else
                    gameOnClick(self, index, text)
                end
            end
        end
        local aiKeys = {}
        for _, entry in import('/lua/ui/lobby/aitypes.lua').GetAItypes() do aiKeys[entry.key] = true end
        local keys, strings, tooltips = { kSettingsKey }, { "Remastered AI Settings..." }, {
            { text = "Remastered AI Settings", body = "This AI's personality, aggression, economy and teacher mode" },
        }
        local gameKeys = combo.slotKeys or {}
        for i = 1, table.getn(gameKeys) do
            table.insert(keys, gameKeys[i])
            table.insert(strings, combo._list:GetItem(i - 1))
            table.insert(tooltips, aiKeys[gameKeys[i]] and ('aitype_' .. gameKeys[i]) or false)
        end
        combo:ClearItems()  -- (also clears the title and its colour: both set again)
        combo.slotKeys = keys
        combo:AddItems(strings)
        combo:Enable()
        combo:SetTitleText(ShownName(combo, playerInfo))
        if combo._titleColor then combo._text:SetColor(combo._titleColor) end
        import('/lua/ui/game/tooltip.lua').AddComboTooltip(combo, tooltips)
    end
end

-- [supcom-fork] The version check (SupCom 64, step 5, 2026-11-29): in a lobby with other players, each copy's
-- identity (moho64ui_GameIdentity: the program, the game's code, our own scripts, ui/user/identity.h) and its copy of
-- the map and mods set up (moho64ui_ContentId) go to the host, who compares them with its own. The host's Launch Game
-- refuses while a player's differ or haven't come, and says who and what in the chat; each player is told too when
-- its copy differs from the host's. Without it two copies that would play a different game start anyway and only the
-- desync dialog says so, once the game runs. Two messages of ours, taken by the lobby's own table of message types
-- (its local MessageHandlers): SC64Identity (both ways: the host answers with its own) and SC64Content (to the host,
-- each time the host's map or mods change). An older copy sends neither: it is refused as one without the check.
-- The lobby's locals are read as our AI settings above read theirs (through a function of the lobby that uses them);
-- a FAF update that renames one leaves the check out with a warning, never the lobby.
do
    SC64VersionCheck = { mine = nil, peers = {}, said = {} }
    local V = SC64VersionCheck

    local function Upvalue(fn, name)
        if type(fn) ~= 'function' then return nil end
        for i = 1, 300 do
            local n, v = debug.getupvalue(fn, i)
            if not n then return nil end
            if n == name then return v end
        end
    end
    local SC64GameInitLobbyComm = InitLobbyComm
    local function Comm() return Upvalue(SC64GameInitLobbyComm, 'lobbyComm') end
    local function Game() return Upvalue(EveryoneHasEstablishedConnections, 'gameInfo') end
    local function LocalID() return Upvalue(EveryoneHasEstablishedConnections, 'localPlayerID') end

    local function Say(text)
        LOG("SupCom 64 lobby: " .. text)
        table.insert(V.said, text)
        pcall(AddChatText, text)
    end

    local function Mine()
        if not V.mine and rawget(_G, 'moho64ui_GameIdentity') then V.mine = moho64ui_GameIdentity() end
        return V.mine
    end

    -- the parts of two identities that differ, in words ("the program and our scripts"), or nil
    local kParts = { { 'program', "the program" }, { 'code', "the game code" }, { 'ours', "our scripts" } }
    function V.Differs(a, b)
        if not a or not b then return nil end
        local parts = {}
        for _, p in kParts do
            if a[p[1]] ~= b[p[1]] then table.insert(parts, p[2]) end
        end
        if table.getn(parts) == 0 then return nil end
        return table.concat(parts, " and ")
    end

    -- this copy's map and mods for the game set up: { scenario, map, mods = { [uid] = id } }
    function V.ContentFor(info)
        local options = info and info.GameOptions or {}
        local scenario = options.ScenarioFile or ""
        local content = { scenario = string.lower(scenario), mods = {} }
        local folder = string.gsub(scenario, "[^/]*$", "")
        if folder ~= "" and rawget(_G, 'moho64ui_ContentId') then content.map = moho64ui_ContentId(folder) or "none" end
        local all = import('/lua/mods.lua').AllMods()
        for k, v in (info and info.GameMods) or {} do
            local uid = type(v) == 'table' and v.uid or k
            local mod = all[uid]
            content.mods[uid] = mod and mod.location and moho64ui_ContentId(mod.location .. "/") or "none"
        end
        return content
    end

    -- Our identity to a peer once it is made, however long that takes, for as long as this lobby lasts (game fix 13,
    -- 2026-11-30: a 60 s limit here lost a slow first start's, 30 s and more on a fresh install, and the host then
    -- refused the launch for good)
    local function SendMine(comm, to, reply)
        ForkThread(function()
            local clock = rawget(_G, 'moho64ui_WallSeconds') or GetSystemTimeSeconds  -- (the PC's clock, ours)
            local from = clock()
            while not Mine() and comm == Comm() do WaitSeconds(0.25) end
            if Mine() and comm == Comm() then
                local waited = clock() - from
                if waited >= 10 then LOG(string.format("SupCom 64 lobby: our version check went out after %.0f s, once it was made", waited)) end
                comm:SendData(to, { Type = 'SC64Identity', Identity = Mine(), Reply = reply })
            end
        end)
    end

    local function SendContent(comm)
        if not comm or comm:IsHost() then return end
        local hostID = V.hostID  -- (our ConnectionToHostEstablished keeps it: the game's is wrapped below)
        local info = Game()
        if not hostID or not info then return end
        local content = V.ContentFor(info)
        local key = content.scenario .. "|" .. tostring(content.map)
        for uid, id in content.mods do key = key .. "|" .. uid .. "=" .. id end
        if key == V.sentContent then return end
        V.sentContent = key
        comm:SendData(hostID, { Type = 'SC64Content', Content = content })
    end

    local function OnIdentity(data)
        local comm = Comm()
        local peer = V.peers[data.SenderID] or {}
        V.peers[data.SenderID] = peer
        peer.name, peer.identity = data.SenderName, data.Identity
        if comm and comm:IsHost() and not data.Reply then SendMine(comm, data.SenderID, true) end
        ForkThread(function()  -- (our own may still be made: waited for while this lobby lasts, game fix 13)
            while not Mine() and comm and comm == Comm() do WaitSeconds(0.25) end
            if not Mine() then return end
            local differs = V.Differs(Mine(), data.Identity)
            if differs then
                Say(tostring(data.SenderName) .. "'s SupCom 64 differs from yours: " .. differs ..
                    ". Both players need the same version to play together.")
            else
                LOG("SupCom 64 lobby: " .. tostring(data.SenderName) .. "'s SupCom 64 is the same as ours")
            end
        end)
    end

    local function OnContent(data)
        local peer = V.peers[data.SenderID] or {}
        V.peers[data.SenderID] = peer
        peer.name, peer.content = data.SenderName, data.Content
    end

    -- what stops the host's launch now: a list of sentences, empty when nothing does; and how many other players
    -- (and observers) it checked
    function V.LaunchProblems()
        local info, me = Game(), LocalID()
        local problems = {}
        if not info then return problems end
        local others, names = {}, {}
        local function add(p)
            if p.OwnerID and p.OwnerID ~= me and not names[p.OwnerID] then
                names[p.OwnerID] = p.PlayerName or tostring(p.OwnerID)
                table.insert(others, p.OwnerID)
            end
        end
        for _, p in info.PlayerOptions:pairs() do if p.Human then add(p) end end
        for _, p in info.Observers:pairs() do add(p) end  -- (observers play the game too)
        if table.getn(others) == 0 then return problems, 0 end
        if not Mine() then
            table.insert(problems, "This PC's version check is still being made: try again in a moment.")
            return problems, table.getn(others)
        end
        local mine = V.ContentFor(info)
        local all = import('/lua/mods.lua').AllMods()
        for _, id in others do
            local name, peer = names[id], V.peers[id]
            local differs = peer and V.Differs(Mine(), peer.identity)
            if not peer or not peer.identity then
                table.insert(problems, name .. " hasn't sent a SupCom 64 version check: wait a moment, or they may have an older version.")
            elseif differs then
                table.insert(problems, name .. "'s SupCom 64 differs from yours: " .. differs .. ".")
            elseif not peer.content or peer.content.scenario ~= mine.scenario then
                table.insert(problems, name .. " hasn't checked this map yet: try again in a moment.")
            else
                if peer.content.map ~= mine.map then
                    table.insert(problems, name .. (peer.content.map == "none" and " doesn't have this map." or "'s copy of this map differs from yours."))
                end
                for uid, mod in mine.mods do
                    if (peer.content.mods or {})[uid] ~= mod then
                        local title = all[uid] and all[uid].name or uid
                        table.insert(problems, name .. ((peer.content.mods or {})[uid] == "none" and " doesn't have the mod " or "'s copy of the mod ") ..
                            title .. ((peer.content.mods or {})[uid] == "none" and "." or " differs from yours."))
                    end
                end
            end
        end
        return problems, table.getn(others)
    end

    local function Attach()
        local comm = Comm()
        local handlers = comm and Upvalue(comm.DataReceived, 'MessageHandlers')
        if not handlers or not Game() or not Upvalue(AddChatText, 'GUI') then
            WARN("SupCom 64: the lobby's locals aren't where our version check reads them: the check is left out")
            return
        end
        V.peers, V.sentContent, V.hostID = {}, nil, nil
        Mine()  -- (the first ask starts it, on a thread of its own)
        handlers.SC64Identity = { Accept = function(data) return type(data.Identity) == 'table' end, Handle = OnIdentity }
        handlers.SC64Content = { Accept = function(data) return type(data.Content) == 'table' end, Handle = OnContent }
        -- a joiner: its identity to the host once it is in; its map and mods each time the host's change
        local established = comm.ConnectionToHostEstablished
        comm.ConnectionToHostEstablished = function(self, myID, myName, theHostID)
            V.hostID = theHostID
            established(self, myID, myName, theHostID)
            SendMine(self, theHostID, false)
            ForkThread(function() WaitSeconds(0.5) SendContent(Comm()) end)
        end
        for _, kind in { 'GameInfo', 'GameOptions', 'ModsChanged' } do
            local entry = handlers[kind]
            if entry and entry.Handle and not entry.SC64Wrapped then  -- (the table outlives a lobby: wrapped once)
                entry.SC64Wrapped = true
                local handle = entry.Handle
                entry.Handle = function(data)
                    handle(data)
                    local ok, why = pcall(SendContent, Comm())
                    if not ok then WARN("SupCom 64: the version check's map and mods: " .. tostring(why)) end
                end
            end
        end
        local disconnected = comm.PeerDisconnected
        comm.PeerDisconnected = function(self, peerName, peerID)
            V.peers[peerID] = nil
            disconnected(self, peerName, peerID)
        end
    end

    function InitLobbyComm(protocol, localPort, desiredPlayerName, localPlayerUID, natTraversalProvider)
        SC64GameInitLobbyComm(protocol, localPort, desiredPlayerName, localPlayerUID, natTraversalProvider)
        local ok, why = pcall(Attach)
        if not ok then WARN("SupCom 64: the version check is left out: " .. tostring(why)) end
    end

    -- the host's Launch Game: refused while LaunchProblems has something to say (each said in the chat)
    local SC64GameCreateUI = CreateUI
    function CreateUI(maxPlayers)
        SC64GameCreateUI(maxPlayers)
        local GUI = Upvalue(AddChatText, 'GUI')
        local button = GUI and GUI.launchGameButton
        if not button or button.SC64Checked then return end
        button.SC64Checked = true
        local click = button.OnClick
        button.OnClick = function(self, modifiers)
            local ok, problems = pcall(V.LaunchProblems)
            if ok and table.getn(problems) > 0 then
                for _, p in problems do Say(p) end
                return
            end
            if not ok then WARN("SupCom 64: the version check failed, the launch goes on: " .. tostring(problems)) end
            click(self, modifiers)
        end
    end
end
-- [flowfield rel51] (the merge onto the live build ui-51, 2026-12-09; requested: "Skirmish only") The Pathfinding option
-- (lobbyOptions.lua's ReforgedPathingOption, "Classic" by default or "Flow Fields (experimental)") is in the lobby's game
-- options only while this lobby is hosted as a single-player game: the main menu's Skirmish, HostGame(..., true). Any
-- other lobby (LAN, a launcher's online lobby, a joined one) has it taken out of globalOpts before the host sets the
-- options' defaults, so it is neither shown, nor set, nor launched there. The engine also plays any game whose setup has
-- more than one human player with classic pathfinding (src/sim/sim.cpp), whatever a lobby sends. globalOpts is one
-- table for the session, shared by this lobby and its options dialog (lua/ui/dialogs/mapselect.lua), so the option is
-- put in or taken out each time a lobby is hosted or joined.
-- The option has a pref (Lobby_Reforged_Pathing): the options dialog writes every changed option's choice into the
-- profile under its pref, and stops with "table index is nil" (lua/user/prefs.lua) on an option that has none, before
-- the option is set. The lobby reads that choice back as the next lobby's default, so each new single-player lobby
-- clears it here first: every Skirmish starts at Classic.
do
    function ReforgedOfferPathing(on)
        local options = import('/lua/ui/lobby/lobbyOptions.lua')
        local list, option = rawget(options, 'globalOpts'), rawget(options, 'ReforgedPathingOption')
        if type(list) ~= 'table' then return end
        for i = table.getn(list), 1, -1 do
            if type(list[i]) == 'table' and list[i].key == 'ReforgedPathing' then table.remove(list, i) end
        end
        if on and type(option) == 'table' then
            table.insert(list, option)
            if option.pref then
                local Prefs = import('/lua/user/prefs.lua')
                if Prefs.GetFromCurrentProfile(option.pref) ~= nil then Prefs.SetToCurrentProfile(option.pref, nil) end
            end
        end
    end
    local function Offer(on)
        local ok, why = pcall(ReforgedOfferPathing, on)
        if not ok then WARN("Reforged: the lobby's Pathfinding option: " .. tostring(why)) end
    end
    local ReforgedGameHostGame = HostGame
    function HostGame(desiredGameName, scenarioFileName, inSinglePlayer, friendsOnly)
        Offer(inSinglePlayer and true or false)
        return ReforgedGameHostGame(desiredGameName, scenarioFileName, inSinglePlayer, friendsOnly)
    end
    local ReforgedGameJoinGame = JoinGame
    function JoinGame(address, asObserver, playerName, uid)
        Offer(false)
        return ReforgedGameJoinGame(address, asObserver, playerName, uid)
    end
end
