-- Reforged's in-game chat rules (ours, 2026-12-01; the QoL list's "Taunt and chat spam cooldown" and "mute and ban from
-- the in-game chat"). Our hooks of /lua/ui/game/taunt.lua (what the player types) and /lua/ui/game/gamemain.lua (what
-- comes in) call this file.
--
-- Typed in the chat (the game's own taunts, "/" and a number, are left as they are):
--   /mute Name, /unmute Name, /muted       hide (or show again) a player's chat and taunts; kept in the profile
--   /notify on | off                       allies' commander upgrades as notices (the Options' Notify)
--   /report Name what happened             a report to the server's admins (online games: the launcher sends it)
--   /ban Name days reason                  admins only: a ban on the server (online games; the server checks)
--   /help                                  these
-- The cooldown: a player may post at most 5 lines in 10 seconds and one taunt in 15 seconds; more waits (a note says
-- how long). Lines that come in faster than that from one player, or from a muted one, are not shown. The launcher's
-- own muted players (its Settings) come with the launch: /reforgedmuted name,name among the game's arguments.
local Prefs = import('/lua/user/prefs.lua')

MaxLines, LineSeconds = 5, 10
TauntSeconds = 15

-- for the tests
State = { sent = {}, taunts = {}, heard = {}, dropped = 0, answers = {} }

local function Note(text, color)
    table.insert(State.answers, text)
    local ok = pcall(function() import('/moho64ui/reforged/hud.lua').Notice(text, color or 'ffb8d8e8', 6) end)
    if not ok then LOG("Reforged chat: " .. text) end
end

local function Key(name) return string.lower(tostring(name or '')) end

-- the muted players, by lower-case name: the profile's and the launcher's
function Muted()
    local list = {}
    for _, n in Prefs.GetFromCurrentProfile('reforged_muted') or {} do list[Key(n)] = n end
    local arg = rawget(_G, 'GetCommandLineArg') and GetCommandLineArg('/reforgedmuted', 1)
    if type(arg) == 'table' and arg[1] then
        for n in string.gfind(arg[1], '[^,]+') do list[Key(n)] = n end
    end
    return list
end

local function SetMuted(name, on)
    local saved = Prefs.GetFromCurrentProfile('reforged_muted') or {}
    local out = {}
    for _, n in saved do
        if Key(n) ~= Key(name) then table.insert(out, n) end
    end
    if on then table.insert(out, name) end
    Prefs.SetToCurrentProfile('reforged_muted', out)
    SavePreferences()
end

-- a player of this game by name (any case): their nickname, or nil
local function Player(name)
    for _, a in GetArmiesTable().armiesTable do
        if a.human and Key(a.nickname) == Key(name) then return a.nickname end
    end
    for _, c in GetSessionClients() or {} do
        if Key(c.name) == Key(name) then return c.name end
    end
end

local function MyName()
    local focus = GetFocusArmy()
    local a = focus ~= -1 and GetArmiesTable().armiesTable[focus]
    if a then return a.nickname end
    for _, c in GetSessionClients() or {} do
        if c['local'] then return c.name end
    end
end

-- times kept within the last `seconds`
local function Recent(list, seconds)
    local now = CurrentTime()
    while list[1] and now - list[1] > seconds do table.remove(list, 1) end
    return list
end

local function Online()
    return rawget(_G, 'GpgNetActive') and GpgNetActive() and true or false
end

local Commands = {}

Commands.help = function()
    Note("Chat commands: /mute Name, /unmute Name, /muted, /notify on|off, /report Name what happened, /ban Name days reason (admins)")
end

Commands.mute = function(rest)
    local who = Player(rest) or (rest ~= '' and rest)
    if not who then return Note("/mute Name: whose chat to hide") end
    SetMuted(who, true)
    Note(who .. " is muted: their chat and taunts are hidden")
end

Commands.unmute = function(rest)
    if rest == '' then return Note("/unmute Name: whose chat to show again") end
    SetMuted(Player(rest) or rest, false)
    Note((Player(rest) or rest) .. " is no longer muted")
end

Commands.muted = function()
    local names = {}
    for _, n in Muted() do table.insert(names, n) end
    table.sort(names)
    Note(names[1] and ("Muted: " .. table.concat(names, ", ")) or "Nobody is muted")
end

Commands.notify = function(rest)
    local on = Key(rest) ~= 'off'
    Prefs.SetOption('reforged_notify', on and 1 or 0)
    SavePreferences()
    Note("Notify is " .. (on and "on: allies' commander upgrades show here" or "off"))
end

Commands.report = function(rest)
    local _, _, name, what = string.find(rest, '^(%S+)%s*(.*)$')
    if not name then return Note("/report Name what happened") end
    if not Online() then return Note("Reports go to the server from online games") end
    GpgNetSend('ReforgedReport', Player(name) or name, what or '')
    Note("Your report on " .. (Player(name) or name) .. " goes to the admins")
end

Commands.ban = function(rest)
    local _, _, name, days, why = string.find(rest, '^(%S+)%s+(%d+)%s*(.*)$')
    if not name then return Note("/ban Name days reason (admins only)") end
    if not Online() then return Note("Bans go to the server from online games") end
    GpgNetSend('ReforgedBan', Player(name) or name, tonumber(days), why or '')
    Note("The ban on " .. (Player(name) or name) .. " goes to the server")
end

-- What the player typed: true when it is ours (a command, or a line the cooldown holds back) and goes no further.
function Typed(text)
    if type(text) ~= 'string' then return false end
    local _, _, word, rest = string.find(text, '^/(%a+)%s*(.*)$')
    if word and Commands[Key(word)] then
        Commands[Key(word)](rest or '')
        return true
    end
    local taunt = string.find(text, '^/%d+%s*$')
    if taunt then
        local t = Recent(State.taunts, TauntSeconds)
        if t[1] then
            Note(string.format("One taunt in %d seconds: wait %d more", TauntSeconds, math.ceil(TauntSeconds - (CurrentTime() - t[1]))))
            return true
        end
        table.insert(t, CurrentTime())
        return false
    end
    local s = Recent(State.sent, LineSeconds)
    if table.getn(s) >= MaxLines then
        Note(string.format("Slow down: %d lines in %d seconds at most; wait %d s", MaxLines, LineSeconds,
            math.ceil(LineSeconds - (CurrentTime() - s[1]))), 'fff0b060')
        return true
    end
    table.insert(s, CurrentTime())
    return false
end

-- A message coming in (gamemain.ReceiveChat's sender and data): true when it is not shown.
function Hidden(sender, data)
    if type(data) ~= 'table' or not (data.Chat or data.Taunt) then return false end
    local me = MyName()
    if sender == nil or (me and Key(sender) == Key(me)) then return false end
    if Muted()[Key(sender)] then
        State.dropped = State.dropped + 1
        return true
    end
    local heard = State.heard[Key(sender)]
    if not heard then
        heard = { lines = {}, taunts = {}, told = 0 }
        State.heard[Key(sender)] = heard
    end
    local list, limit, seconds
    if data.Taunt then
        list, limit, seconds = heard.taunts, 1, TauntSeconds - 1
    else
        list, limit, seconds = heard.lines, MaxLines + 1, LineSeconds  -- (one more: a clock's few ms either way)
    end
    Recent(list, seconds)
    if table.getn(list) >= limit then
        State.dropped = State.dropped + 1
        if CurrentTime() - heard.told > 30 then
            heard.told = CurrentTime()
            Note(tostring(sender) .. " posts faster than the chat allows: some of it is hidden")
        end
        return true
    end
    table.insert(list, CurrentTime())
    return false
end
