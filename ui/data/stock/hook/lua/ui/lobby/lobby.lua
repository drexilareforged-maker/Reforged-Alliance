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
    -- for a later look (the second test, 2026-11-04: of four slots set, two reached the launch, not reproduced by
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
-- the map and mods set up (moho64ui_ContentId) go to the host, who compares them with its own. The host's Launch
-- refuses while a player's differ or haven't come, and says who and what in the chat; each player is told too when
-- its copy differs from the host's. Without it two copies that would play a different game start anyway and only the
-- desync dialog says so, once the game runs. Two messages of ours: SC64Identity (both ways: the host answers with its
-- own) and SC64Content (to the host, each time the host's map or mods change). An older copy sends neither: it is
-- refused as one without the check.
-- [lan] (2026-12-10, game ui-54) On the original game's own lobby, which every LAN game has had since ui-29. The check
-- was written for FAF's lobby and never ran on the original's: it looked for a table of message types (the original's
-- DataReceived is one if/elseif) and left itself out with a warning, and at Launch it called FAF's :pairs() on the
-- lobby's plain tables, an error after which the launch went on. Two copies of different versions could start a LAN
-- game together. Now, on the original's lobby:
--   our two messages are taken by a wrapper of the lobby's DataReceived (the original ignores types it doesn't know);
--   the check sits in the lobby's own TryLaunch (a local of its module, replaced where every function of the module
--   finds it): the Launch button, its click after a cancelled count-down and the observers question all pass through
--   it, where a wrapper of the button's OnClick was lost at the first cancel (the original sets OnClick anew);
--   a player who comes during the launch count-down cancels it, so that the check sees him before any launch;
--   a joiner refuses a launch from a host that sent no version (an older copy hosting) or another one: it closes its
--   connection and says why in a box, whose OK goes back to the main menu; a joiner whose host's version differs is
--   told in a box as soon as it knows.
-- The lobby's locals are read through functions of the lobby that use them; a lobby where one isn't leaves the check
-- out with a warning, never the lobby. Player ids are compared as text (the host's id and a sender's come by two ways).
do
    SC64VersionCheck = { mine = nil, peers = {}, sentTo = {}, said = {}, refused = false, launchChecked = false }
    local V = SC64VersionCheck

    local function Upvalue(fn, name)
        if type(fn) ~= 'function' then return nil end
        for i = 1, 300 do
            local n, v = debug.getupvalue(fn, i)
            if not n then return nil end
            if n == name then return v end
        end
    end
    -- (a local of the lobby's module, set for every function of the module: they share it)
    local function SetUpvalue(fn, name, value)
        if type(fn) ~= 'function' then return false end
        for i = 1, 300 do
            local n = debug.getupvalue(fn, i)
            if not n then return false end
            if n == name then
                debug.setupvalue(fn, i, value)
                return true
            end
        end
        return false
    end
    local SC64GameInitLobbyComm = InitLobbyComm
    local function Comm() return Upvalue(SC64GameInitLobbyComm, 'lobbyComm') end
    local function Game() return Upvalue(EveryoneHasEstablishedConnections, 'gameInfo') end
    local function LocalID() return Upvalue(EveryoneHasEstablishedConnections, 'localPlayerID') end

    local function OneLine(text)
        local line = string.gsub(tostring(text), "\n+", " ")
        return line
    end
    local function Say(text)
        LOG("SupCom 64 lobby: " .. text)
        table.insert(V.said, text)
        pcall(AddChatText, text)
    end
    -- (over the lobby, its own child, as the original's dialogs are; onOk, as the original's Ejected box has
    -- ReturnToMenu; /moho64ui/lua/lanscreen.lua's Box: the game's dialog over its dark cover)
    local function Box(text, onOk)
        LOG("SupCom 64 lobby (a box): " .. OneLine(text))
        table.insert(V.said, OneLine(text))
        local parent = Upvalue(AddChatText, 'GUI') or GetFrame(0)
        local ok, why = pcall(import('/moho64ui/lua/lanscreen.lua').Box, parent, text, onOk)
        if not ok then WARN("SupCom 64: the version check's box: " .. tostring(why)) end
    end

    local function Mine()
        if not V.mine and rawget(_G, 'moho64ui_GameIdentity') then
            V.mine = moho64ui_GameIdentity()
            if V.mine then  -- [editions375] (identity_diff.lua)
                local ok, limits = pcall(function() return import('/moho64ui/lua/identity_diff.lua').Limits() end)
                V.mine.limits = ok and limits or nil
            end
        end
        return V.mine
    end

    -- the parts of two identities that differ, in words ("the game program and Reforged's scripts"), or nil
    local kParts = { { 'program', "the game program" }, { 'code', "the game's files" }, { 'ours', "Reforged's scripts" }, { 'limits', "the list of unit restrictions" } }
    function V.Differs(a, b)
        if not a or not b then return nil end
        local parts = {}
        local limited = import('/moho64ui/lua/identity_diff.lua').Limited((Game() or {}).GameOptions)  -- [editions375]
        for _, p in kParts do
            if a[p[1]] ~= b[p[1]] and (p[1] ~= 'limits' or limited) then
                local text = p[2]
                if p[1] == 'code' then  -- (PR-81: which archive differs, when both identities list their sources)
                    local ok, detail = pcall(function() return import('/moho64ui/lua/identity_diff.lua').Detail(a, b) end)
                    if ok and detail then text = text .. " [" .. detail .. "]" end
                end
                table.insert(parts, text)
            end
        end
        if table.getn(parts) == 0 then return nil end
        return table.concat(parts, " and ")
    end

    -- (PR-152) what to do about a difference in the game's archives (an extra or changed one in gamedata), in English then
    -- Russian, or nil: identity_diff.lua's Hint, long form (the chat has room)
    function V.Hint(a, b)
        if not a or not b then return nil end
        if a.code == b.code then return import('/moho64ui/lua/identity_diff.lua').LimitsHint(a, b, (Game() or {}).GameOptions) end  -- [editions375]
        local ok, hint = pcall(function() return import('/moho64ui/lua/identity_diff.lua').Hint(a, b, 'long') end)
        if ok then return hint end
        return nil
    end
    -- one line for each other player whose game differs that way
    function V.LaunchHints()
        local out = {}
        if not Mine() then return out end
        for _, peer in pairs(V.peers) do
            local hint = peer.identity and V.Hint(Mine(), peer.identity)
            if hint then table.insert(out, tostring(peer.name) .. ": " .. hint) end
        end
        return out
    end

    -- this copy's map and mods for the game set up: { scenario, map, mods = { [uid] = id } }
    function V.ContentFor(info)
        local options = info and info.GameOptions or {}
        local scenario = options.ScenarioFile or ""
        local content = { scenario = string.lower(scenario), mods = {} }
        local folder = string.gsub(scenario, "[^/]*$", "")
        if folder ~= "" and rawget(_G, 'moho64ui_ContentId') then content.map = moho64ui_ContentId(folder) or "none" end
        local all = import('/lua/mods.lua').AllMods()
        for k, v in pairs((info and info.GameMods) or {}) do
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
                V.sentTo[tostring(to)] = true
                comm:SendData(to, { Type = 'SC64Identity', Identity = Mine(), Reply = reply })
            end
        end)
    end

    local function SendContent(comm)
        if not comm or comm:IsHost() then return end
        local hostID = V.hostRaw  -- (our ConnectionToHostEstablished keeps it: the game's is wrapped below)
        local info = Game()
        if not hostID or not info then return end
        local content = V.ContentFor(info)
        local key = content.scenario .. "|" .. tostring(content.map)
        for uid, id in pairs(content.mods) do key = key .. "|" .. uid .. "=" .. id end
        if key == V.sentContent then return end
        V.sentContent = key
        comm:SendData(hostID, { Type = 'SC64Content', Content = content })
    end

    local function OnIdentity(data)
        local comm = Comm()
        local sender = tostring(data.SenderID)
        local peer = V.peers[sender] or {}
        V.peers[sender] = peer
        peer.name, peer.identity, peer.raw = data.SenderName, data.Identity, data.SenderID
        if comm and comm:IsHost() and not data.Reply then SendMine(comm, data.SenderID, true) end
        ForkThread(function()  -- (our own may still be made: waited for while this lobby lasts, game fix 13)
            while not Mine() and comm and comm == Comm() do WaitSeconds(0.25) end
            if not Mine() then return end
            local name = tostring(data.SenderName)
            local differs = V.Differs(Mine(), data.Identity)
            if not differs then
                LOG("SupCom 64 lobby: " .. name .. "'s game is the same version as ours")
                return
            end
            local hint = V.Hint(Mine(), data.Identity)
            Say(name .. " has a different version of the game (" .. differs .. " differ). You can't play together until both have the same version.")
            if hint then Say(hint) end
            if comm and not comm:IsHost() and sender == V.hostID then
                Box("The host, " .. name .. ", has a different version of the game (" .. differs .. " differ).\n\n" ..
                    "You can't play together until you both have the same version." .. (hint and ("\n\n" .. hint) or ""))
            end
        end)
    end

    local function OnContent(data)
        local sender = tostring(data.SenderID)
        local peer = V.peers[sender] or {}
        V.peers[sender] = peer
        peer.name, peer.content = data.SenderName, data.Content
    end

    -- what stops the host's launch now: a list of sentences, empty when nothing does; and how many other players
    -- (and observers) it checked. (The original lobby's lists are plain tables, a slot or an observer by its number.)
    function V.LaunchProblems()
        local info, me = Game(), tostring(LocalID())
        local problems = {}
        if not info then return problems, 0 end
        local others, names = {}, {}
        local function add(p)
            local id = p.OwnerID and tostring(p.OwnerID)
            if id and id ~= me and not names[id] then
                names[id] = p.PlayerName or id
                table.insert(others, id)
            end
        end
        for _, p in pairs(info.PlayerOptions or {}) do
            if type(p) == 'table' and p.Human then add(p) end
        end
        for _, p in pairs(info.Observers or {}) do  -- (observers play the game too)
            if type(p) == 'table' then add(p) end
        end
        if table.getn(others) == 0 then return problems, 0 end
        if not Mine() then
            table.insert(problems, "This PC's version check is still being made: try again in a moment.")
            return problems, table.getn(others)
        end
        local mine = V.ContentFor(info)
        local all = import('/lua/mods.lua').AllMods()
        for _, id in ipairs(others) do
            local name, peer = names[id], V.peers[id]
            local differs = peer and V.Differs(Mine(), peer.identity)
            if not peer or not peer.identity then
                table.insert(problems, name .. " hasn't sent the game's version yet: wait a moment. If this stays, " .. name .. " has an older version of the game.")
            elseif differs then
                table.insert(problems, name .. " has a different version of the game (" .. differs .. " differ): the game can't start until both have the same version.")
            elseif not peer.content or peer.content.scenario ~= mine.scenario then
                table.insert(problems, name .. " hasn't checked this map yet: try again in a moment.")
            else
                if peer.content.map ~= mine.map then
                    table.insert(problems, name .. (peer.content.map == "none" and " doesn't have this map." or "'s copy of this map differs from yours."))
                end
                local theirs = peer.content.mods or {}
                for uid, mod in pairs(mine.mods) do
                    if theirs[uid] ~= mod then
                        local title = all[uid] and all[uid].name or uid
                        table.insert(problems, name .. (theirs[uid] == "none" and " doesn't have the mod " or "'s copy of the mod ") ..
                            title .. (theirs[uid] == "none" and "." or " differs from yours."))
                    end
                end
            end
        end
        return problems, table.getn(others)
    end

    -- a joiner, when its host launches: why it doesn't go along, or nil when it does
    function V.LaunchRefusal()
        local host = V.hostID and V.peers[V.hostID]
        if not host or not host.identity then
            return "The host started the game, but the host's game sent no version: it is an older version than yours.\n\n" ..
                "You can't play together until you both have the same version."
        end
        local differs = Mine() and V.Differs(Mine(), host.identity)  -- (not made here: the host's check had ours, so it was)
        if differs then
            local hint = V.Hint(Mine(), host.identity)
            return "The host started the game with a different version (" .. differs .. " differ), so this PC didn't join it.\n\n" ..
                "You can't play together until you both have the same version." .. (hint and ("\n\n" .. hint) or "")
        end
        return nil
    end

    local function RefuseLaunch(why)
        V.refused = OneLine(why)
        LOG("SupCom 64 lobby: the host's launch is refused here: " .. V.refused)
        -- (as the original's Ejected: the connection closed at once, so that the host's game finds this player gone
        -- and no "Connection to host timed out" follows; the box over the lobby; its OK back to the main menu)
        ForkThread(function()
            local comm = Comm()
            if comm then
                local closed, whyNot = pcall(function() comm:Destroy() end)
                if not closed then WARN("SupCom 64: closing the connection after a refused launch: " .. tostring(whyNot)) end
                SetUpvalue(SC64GameInitLobbyComm, 'lobbyComm', false)
            end
            Box(why, function()
                local left, whyNot = pcall(ReturnToMenu)
                if not left then WARN("SupCom 64: leaving the lobby after a refused launch: " .. tostring(whyNot)) end
            end)
        end)
    end

    local function Attach()
        local comm = Comm()
        if not comm or type(comm.DataReceived) ~= 'function' or not Game() or not Upvalue(AddChatText, 'GUI') then
            WARN("SupCom 64: the lobby's locals aren't where our version check reads them: the check is left out")
            return
        end
        V.peers, V.sentTo, V.sentContent, V.hostID, V.hostRaw, V.refused = {}, {}, nil, nil, nil, false
        Mine()  -- (the first ask starts it, on a thread of its own)
        local received = comm.DataReceived
        comm.DataReceived = function(self, data)
            local kind = type(data) == 'table' and data.Type
            if kind == 'SC64Identity' then
                if type(data.Identity) == 'table' then OnIdentity(data) end
                return
            elseif kind == 'SC64Content' then
                if type(data.Content) == 'table' then OnContent(data) end
                return
            elseif kind == 'Launch' and not self:IsHost() then
                local ok, why = pcall(V.LaunchRefusal)
                if not ok then WARN("SupCom 64: the version check at the host's launch failed, the launch goes on: " .. tostring(why))
                elseif why then return RefuseLaunch(why) end
            end
            received(self, data)
            -- a joiner: its map and mods to the host each time the host's change
            if kind == 'GameInfo' or kind == 'GameOption' or kind == 'ModsChanged' then
                local ok, why = pcall(SendContent, Comm())
                if not ok then WARN("SupCom 64: the version check's map and mods: " .. tostring(why)) end
            end
        end
        -- a joiner: its identity to the host once it is in
        local established = comm.ConnectionToHostEstablished
        comm.ConnectionToHostEstablished = function(self, myID, myName, theHostID, useSteam)
            V.hostID, V.hostRaw = tostring(theHostID), theHostID
            established(self, myID, myName, theHostID, useSteam)
            SendMine(self, theHostID, false)
            ForkThread(function() WaitSeconds(0.5) SendContent(Comm()) end)
        end
        local disconnected = comm.PeerDisconnected
        comm.PeerDisconnected = function(self, peerName, peerID)
            V.peers[tostring(peerID)] = nil
            disconnected(self, peerName, peerID)
        end
    end

    function InitLobbyComm(protocol, localPort, desiredPlayerName, localPlayerUID, natTraversalProvider, useSteam)
        SC64GameInitLobbyComm(protocol, localPort, desiredPlayerName, localPlayerUID, natTraversalProvider, useSteam)
        local ok, why = pcall(Attach)
        if not ok then WARN("SupCom 64: the version check is left out: " .. tostring(why)) end
    end

    -- [wishes2, PR-61] (Reforged only; the players' wish, "a skirmish without any AI", for testing a build or a map alone)
    -- The original lobby refuses a game with one army unless the Victory Condition is Sandbox ("There must be more than one
    -- player or team or the Victory Condition must be set to Sandbox"), and the simulation's own victory check would end a
    -- lone army's game 15 seconds after it began (the one army left is "the winner"). So in a Reforged game that has one
    -- human in one slot and nothing else, the host's Launch sets Victory to Sandbox first (the lobby's own SetGameOption,
    -- so that the other players, if any come as observers, and the game's setup have it too) and says so in the chat.
    -- A Vanilla game keeps the original's refusal. Two or more armies: nothing changes.
    function V.SoloLaunch()
        local info = Game()
        local options = info and info.GameOptions
        if type(options) ~= 'table' or options.ReforgedMode == 'vanilla' or options.Victory == 'sandbox' then return false end
        local armies, humans = 0, 0
        for _, p in pairs(info.PlayerOptions or {}) do
            if type(p) == 'table' then
                armies = armies + 1
                if p.Human then humans = humans + 1 end
            end
        end
        if armies ~= 1 or humans ~= 1 then return false end
        if type(SetGameOption) ~= 'function' then return false end
        SetGameOption('Victory', 'sandbox')
        Say("No opponent is in this game, so its Victory Condition is set to Sandbox: nothing ends it. Add an AI or a player to play for a win.")
        return true
    end

    -- the host's launch: refused while LaunchProblems has something to say (each said in the chat)
    local SC64GameTryLaunch = Upvalue(CancelLaunch, 'TryLaunch')
    local function CheckedTryLaunch(skipNoObserversCheck)
        local solo, soloWhy = pcall(V.SoloLaunch)
        if not solo then WARN("SupCom 64: the lone army's launch: " .. tostring(soloWhy)) end
        local ok, problems = pcall(V.LaunchProblems)
        if ok and table.getn(problems) > 0 then
            for _, p in ipairs(problems) do Say(p) end
            for _, h in ipairs(V.LaunchHints()) do Say(h) end
            return
        end
        if not ok then WARN("SupCom 64: the version check failed, the launch goes on: " .. tostring(problems)) end
        -- (our answer to each player who sent his: sent now if its thread hasn't yet, so that it is there before the
        -- launch, which each joiner checks)
        local comm = Comm()
        for id, peer in pairs(V.peers) do
            if comm and Mine() and peer.identity and peer.raw ~= nil and not V.sentTo[id] then
                V.sentTo[id] = true
                comm:SendData(peer.raw, { Type = 'SC64Identity', Identity = Mine(), Reply = true })
            end
        end
        return SC64GameTryLaunch(skipNoObserversCheck)
    end
    if type(SC64GameTryLaunch) == 'function' and SetUpvalue(CancelLaunch, 'TryLaunch', CheckedTryLaunch) then
        V.launchChecked = true
    else
        WARN("SupCom 64: the lobby's TryLaunch isn't where our version check finds it: the host's launch isn't checked")
    end

    -- a player (or an observer) who comes during the launch count-down cancels it, as the host's Cancel does: the check
    -- (and the lobby's own Ready) see him before any launch
    local function NewcomerStopsCountdown(senderID, human)
        if not human or tostring(senderID) == tostring(LocalID()) then return end
        if Upvalue(CancelLaunch, 'launchThread') then
            LOG("SupCom 64 lobby: a player came during the launch count-down: it is cancelled")
            CancelLaunch()
        end
    end
    local SC64GameHostTryAddPlayer = HostTryAddPlayer
    function HostTryAddPlayer(senderID, slot, requestedPlayerName, human, aiPersonality, requestedColor, requestedFaction, requestedTeam)
        local ok, why = pcall(NewcomerStopsCountdown, senderID, human)
        if not ok then WARN("SupCom 64: a newcomer during the count-down: " .. tostring(why)) end
        return SC64GameHostTryAddPlayer(senderID, slot, requestedPlayerName, human, aiPersonality, requestedColor, requestedFaction, requestedTeam)
    end
    local SC64GameHostTryAddObserver = HostTryAddObserver
    function HostTryAddObserver(senderID, requestedObserverName)
        local ok, why = pcall(NewcomerStopsCountdown, senderID, true)
        if not ok then WARN("SupCom 64: a newcomer during the count-down: " .. tostring(why)) end
        return SC64GameHostTryAddObserver(senderID, requestedObserverName)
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
    -- [survival] (2026-12-19) A new lobby starts with Survival off: the profile's last choice of it is cleared, as the
    -- Pathfinding option's is (the other Survival options keep what the player chose).
    local function ReforgedSurvivalOff()
        local Prefs = import('/lua/user/prefs.lua')
        if Prefs.GetFromCurrentProfile('Lobby_Reforged_Survival') ~= nil then Prefs.SetToCurrentProfile('Lobby_Reforged_Survival', nil) end
        if Prefs.GetFromCurrentProfile('Lobby_Reforged_RSurvival') ~= nil then Prefs.SetToCurrentProfile('Lobby_Reforged_RSurvival', nil) end   -- [rsurv1] (Reforged Survival too)
    end
    local function Offer(on)
        local ok, why = pcall(ReforgedOfferPathing, on)
        if not ok then WARN("Reforged: the lobby's Pathfinding option: " .. tostring(why)) end
        ok, why = pcall(ReforgedSurvivalOff)
        if not ok then WARN("Reforged: the lobby's Survival option: " .. tostring(why)) end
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

-- [mapgen] (ours, 2026-12-11) A map that hides its preview (its scenario's hidePreviewMarkers = true: the map
-- generator's blind and unexplored maps): the lobby's map shows neither its picture nor its start spots, as in the
-- launcher. The picture: our hook of /lua/ui/controls/mappreview.lua (SC64Hide: cleared, "Hidden until the battle").
-- The spots: the game's ShowMapPositions is given a scenario without them, which takes away the ones shown before.
if rawget(getfenv(1), 'ShowMapPositions') then
    local SC64GameShowMapPositions = ShowMapPositions
    function ShowMapPositions(mapCtrl, scenario, numPlayers)
        if mapCtrl and type(scenario) == 'table' and scenario.hidePreviewMarkers == true then
            if mapCtrl.SC64Hide then mapCtrl:SC64Hide() else mapCtrl:ClearTexture() end
            return SC64GameShowMapPositions(mapCtrl, { starts = false }, numPlayers)
        end
        return SC64GameShowMapPositions(mapCtrl, scenario, numPlayers)
    end
end
