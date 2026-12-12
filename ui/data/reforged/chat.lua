-- Reforged's in-game chat rules (ours, 2026-12-01; the QoL list's "Taunt and chat spam cooldown" and "mute and ban from
-- the in-game chat"). Our hooks of /lua/ui/game/taunt.lua (what the player types) and /lua/ui/game/gamemain.lua (what
-- comes in) call this file.
--
-- Typed in the chat (the game's own taunts, "/" and a number, are left as they are):
--   /mute Name, /unmute Name, /muted       hide (or show again) a player's chat and taunts; kept in the profile
--   /notify on | off                       allies' commander upgrades as notices (the Options' Notify)
--   /notify labels on | off                the labels over allied commanders while they upgrade (Notify Labels)
--   /notify screen                         the Notify Management window (Ctrl-Alt-F1 as well)
--   /report Name what happened             a report to the server's admins (online games: the launcher sends it)
--   /ban Name days reason                  admins only: a ban on the server (online games; the server checks)
--   /recall                                yes to the team's recall vote, or ask for one ([U5] 2026-12-11:
--                                          /moho64ui/reforged/recall.lua; Reforged games only)
--   /all, /allies (/team)                  who the next lines go to ([U7] 2026-12-11: the window's hook of
--                                          /lua/ui/game/chat.lua does it; a watcher's lines always go to the watchers)
--   /w Name text (/whisper, /pm)           a private line to one player; without the text, the next lines are private
--   /clear                                 the lines on screen gone
--   /help                                  these
-- The cooldown: a player may post at most 5 lines in 10 seconds and one taunt in 15 seconds; more waits (a note says
-- how long). Lines that come in faster than that from one player, or from a muted one, are not shown. The launcher's
-- own muted players (its Settings) come with the launch: /reforgedmuted name,name among the game's arguments.
local Prefs = import('/lua/user/prefs.lua')

MaxLines, LineSeconds = 5, 10
TauntSeconds = 15

-- for the tests
State = { sent = {}, taunts = {}, heard = {}, dropped = 0, answers = {} }

-- [ui3] (2026-12-11, F-ui-144) The chat options window's settings, kept in the profile's "chatoptions" (the game's own
-- table, with the keys below added): the colour list (the game's seven and an eighth, for the notices), the defaults, and
-- what the profile holds now. The window itself is the hook of /lua/ui/game/chat.lua.
Colors = { 'ffffffff', 'ffff4242', 'ffefff42', 'ff4fff42', 'ff42fff8', 'ff424fff', 'ffff42eb', 'ffff9b2e' }
Defaults = { all_color = 1, allies_color = 2, priv_color = 3, link_color = 4, notify_color = 8, font_size = 14,
             fade_time = 15, win_alpha = 1, feed_bar = false, enter_allies = false, links = true,
             hide_units_given = false, hide_resources_given = false }

function Option(key)
    local v
    local ok = pcall(function()
        local saved = Prefs.GetFromCurrentProfile('chatoptions')
        if type(saved) == 'table' then v = saved[key] end
    end)
    if v == nil then v = Defaults[key] end
    return v
end

-- [ui3] (2026-12-11, F-ui-091) The Options' "Show Player Names": 'on', or 'allies' (every enemy player is "Player <n>" in our
-- score board and in the chat lines). `army` is the army's number; the name given back is the one to show.
function NamesMode()
    local ok, v = pcall(function() return Prefs.GetOption('reforged_show_names') end)
    if ok and v == 2 then return 'allies' end
    return 'on'
end

function ShownName(army, nickname)
    if type(army) == 'number' and NamesMode() == 'allies' then
        local focus = GetFocusArmy()
        if focus ~= -1 and army ~= focus and not IsAlly(focus, army) then return 'Player ' .. tostring(army) end
    end
    return nickname
end

-- the colour of the notices (the lines this file and the commands put on screen)
function NoticeColor()
    return Colors[tonumber(Option('notify_color')) or 8] or Colors[8]
end

local function Note(text, color)
    table.insert(State.answers, text)
    local ok = pcall(function() import('/moho64ui/reforged/hud.lua').Notice(text, color or NoticeColor(), 6) end)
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
    Note("Chat commands: /mute Name, /unmute Name, /muted, /notify on|off, /notify labels on|off, /notify screen, /report Name what happened, /ban Name days reason (admins), /recall, /all, /allies, /w Name text, /clear, /gift [Name], /giveres percent mass|energy [Name], /engineers, /taunt N")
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
    local _, _, first, second = string.find(Key(rest), '^(%S*)%s*(%S*)')
    -- ([ui3] 2026-12-11: /notify labels on|off, the labels over allied commanders while they upgrade)
    if first == 'labels' then
        local on = second ~= 'off'
        Prefs.SetOption('reforged_notify_overlay', on and 1 or 0)
        SavePreferences()
        return Note("Notify labels are " .. (on and "on: over an allied commander while it upgrades" or "off"))
    end
    -- ([ui3] 2026-12-11: /notify screen opens the Notify Management window)
    if first == 'screen' or first == 'settings' then
        return import('/moho64ui/reforged/notifyscreen.lua').Open()
    end
    local on = first ~= 'off'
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

Commands.recall = function()
    if import('/moho64ui/reforged/mode.lua').Vanilla() then return Note("There is no recall in a Vanilla game") end
    import('/moho64ui/reforged/recall.lua').Command()
end

-- ([U7] 2026-12-11: the chat window's own commands; the window's hook, /lua/ui/game/chat.lua, does them)
local function Window(name, ...)
    if import('/moho64ui/reforged/mode.lua').Vanilla() then
        Note("This command is Reforged's: a Vanilla game keeps the game's own chat")
        return false
    end
    local chat = import('/lua/ui/game/chat.lua')
    local f = chat[name]
    if type(f) ~= 'function' then return Note("The chat window is not open yet") end
    return f(unpack(arg))
end

Commands.all = function() Window('ReforgedSetRecipient', 'all') end
Commands.allies = function() Window('ReforgedSetRecipient', 'allies') end
Commands.team = Commands.allies
Commands.clear = function() Window('ReforgedClear') end

Commands.whisper = function(rest)
    local _, _, name, text = string.find(rest, '^(%S+)%s*(.*)$')
    if not name then return Note("/w Name text: a private line to one player (without the text: the next lines are private)") end
    Window('ReforgedWhisper', Player(name) or name, text)
end
Commands.w = Commands.whisper
Commands.pm = Commands.whisper

-- ---- [ui3] (2026-12-11, F-ui-145) more commands: /gift, /giveres, /engineers, and /? for /help

local function ReforgedOnly()
    if import('/moho64ui/reforged/mode.lua').Vanilla() then
        Note("This command is Reforged's: a Vanilla game keeps the game's own chat")
        return false
    end
    return true
end

-- an army (its number) of this game by a player's name or army number: only a human or AI player's, not the player's own
local function ArmyByName(name)
    local n = tonumber(name)
    local armies = GetArmiesTable().armiesTable
    if n and armies[n] then return n end
    for i, a in armies do
        if Key(a.nickname) == Key(name) then return i end
    end
end

-- the army of the unit under the mouse (the rollover's), or nil
local function ArmyUnderMouse()
    local ok, army = pcall(function()
        local info = GetRolloverInfo()
        if not info then return nil end
        local focus = GetFocusArmy()
        if info.armyIndex ~= nil then return info.armyIndex + 1 end
        local u = info.entityId and GetUnitById(info.entityId)
        return u and u:GetArmy()
    end)
    if ok then return army end
end

-- why the player cannot give now, or nil
local function CannotGive()
    if GetFocusArmy() == -1 or SessionIsReplay() then return "Watchers have nothing to give" end
    return nil
end

Commands.gift = function(rest)
    if not ReforgedOnly() then return end
    local why = CannotGive()
    if why then return Note(why) end
    local army
    if rest ~= '' then
        army = ArmyByName(rest)
        if not army then return Note("/gift Name: no player is called that") end
    else
        army = ArmyUnderMouse()
        if not army then return Note("/gift Name: whose? Say a name, or point at one of their units") end
    end
    local focus = GetFocusArmy()
    if army == focus then return Note("Those units are yours already") end
    if not IsAlly(focus, army) then return Note(GetArmiesTable().armiesTable[army].nickname .. " is not your ally") end
    local selected = GetSelectedUnits() or {}
    if not selected[1] then return Note("Select the units to give first") end
    import('/moho64ui/reforged/gift.lua').Give(army, false)
end

-- /giveres 25 mass [Name]: a share (1-100 %) of the stored mass or energy to an ally; without a name, to the player the
-- next private lines go to
Commands.giveres = function(rest)
    if not ReforgedOnly() then return end
    local why = CannotGive()
    if why then return Note(why) end
    local _, _, percent, kind, name = string.find(rest, '^(%d+)%%?%s+(%a+)%s*(.*)$')
    kind = kind and Key(kind)
    if not percent or (kind ~= 'mass' and kind ~= 'energy') then
        return Note("/giveres percent mass|energy [Name]: 1 to 100 per cent of your stored mass or energy to an ally")
    end
    percent = tonumber(percent)
    if percent < 1 or percent > 100 then return Note("The share is 1 to 100 per cent") end
    local army
    if name ~= '' then
        army = ArmyByName(name)
        if not army then return Note("No player is called " .. name) end
    else
        local to = import('/lua/ui/game/chat.lua').ReforgedState().to
        if type(to) ~= 'number' then return Note("Say a name, or choose a private recipient first (/w Name)") end
        army = to
    end
    local focus = GetFocusArmy()
    if army == focus then return Note("That is your own storage") end
    if not IsAlly(focus, army) then return Note(GetArmiesTable().armiesTable[army].nickname .. " is not your ally") end
    local share = percent / 100
    SimCallback({ Func = 'GiveResourcesToPlayer', Args = { From = focus, To = army,
        Mass = kind == 'mass' and share or 0, Energy = kind == 'energy' and share or 0 } })
    State.gaveRes = { to = army, percent = percent, kind = kind }
    if not Option('hide_resources_given') then
        Note(string.format("%d%% of your %s sent to %s", percent, kind, GetArmiesTable().armiesTable[army].nickname), 'ff8fe388')
    end
end

-- /engineers: only the engineers of the selection stay selected
Commands.engineers = function()
    if not ReforgedOnly() then return end
    local picked = {}
    for _, u in GetSelectedUnits() or {} do
        if EntityCategoryContains(categories.ENGINEER, u) then table.insert(picked, u) end
    end
    if not picked[1] then return Note("No engineers in the selection") end
    SelectUnits(picked)
    Note(string.format("%d engineer%s selected", table.getn(picked), table.getn(picked) == 1 and '' or 's'))
end

-- /taunt N: the game's own taunt N, as "/N" (the same cooldown: one taunt in 15 seconds)
Commands.taunt = function(rest)
    if not ReforgedOnly() then return end
    local _, _, n = string.find(rest or '', '^(%d+)%s*$')
    if not n then return Note("/taunt N: sends taunt number N, as /N does") end
    import('/lua/ui/game/taunt.lua').CheckForAndHandleTaunt('/' .. n)
end

-- what Tab completes, and what a command takes (for the hint)
function CommandNames()
    local out = {}
    for k in Commands do table.insert(out, k) end
    table.sort(out)
    return out
end

local Usages = { mute = 'Name', unmute = 'Name', notify = 'on | off | labels on | labels off | screen', report = 'Name what happened',
    ban = 'Name days reason', whisper = 'Name text', w = 'Name text', pm = 'Name text',
    gift = '[Name]', giveres = 'percent mass|energy [Name]', taunt = 'N' }
function Usage(word)
    local key = Key(word)
    if not Commands[key] then return '' end
    return '/' .. key .. (Usages[key] and (' ' .. Usages[key]) or '')
end

function Say(text, color) Note(text, color) end
-- What the player typed: true when it is ours (a command, or a line the cooldown holds back) and goes no further.
function Typed(text)
    if type(text) ~= 'string' then return false end
    if string.find(text, '^/%?%s*$') then
        Commands.help()
        return true
    end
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
    -- ([ui3] F-ui-144: the "sent ... units" lines, and the resources' notices, can be hidden)
    if data.ReforgedGift == 'units' and Option('hide_units_given') then return true end
    if data.ReforgedGift == 'resources' and Option('hide_resources_given') then return true end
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
