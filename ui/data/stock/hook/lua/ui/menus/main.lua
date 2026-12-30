-- FA Remastered: one line on the main menu when something failed or fell back (the pick of 2026-11-09: "when a
-- game, a map or a replay fails, the menu says so in a line"). This program's own, not the original's, whose menu
-- says nothing (this file is a hook: the program reads it after the game's /lua/ui/menus/main.lua, which stays as it
-- is). The host keeps the sentences (moho64ui_Notices: a game that did not load, the preferences restored from their
-- backup, no sound device, the world's picture not opened ...) and the log's name; the menu shows up to three of them
-- in its top left corner with the log's name under them, until the player clicks the box or leaves the menu. Then
-- they are gone (moho64ui_NoticesSeen) and the next menu shows only what happened since.
local RemasterMenuLayout = import("/lua/maui/layouthelpers.lua")
local RemasterMenuBitmap = import("/lua/maui/bitmap.lua").Bitmap
local RemasterMenuUIUtil = import("/lua/ui/uiutil.lua")

-- [supcom-fork] (the original game's own layout helpers have no ScaleNumber, FAF's interface scaling: sizes are
-- pixels as they are. SupCom 64 step 7, 2026-11-30.)
local function RemasterMenuScale(n)
    local scale = rawget(RemasterMenuLayout, 'ScaleNumber')
    return scale and scale(n) or n
end

-- What is shown, for the tests: box (the control, false when none), texts (its lines as shown, wrapped).
RemasterMenuNotice = { box = false, texts = {}, count = 0 }

local remasterNoticeWidth = 620  -- (pixels at scale 1: the logo begins right of it at 1920 wide)

function RemasterShowNotices(parent)
    local notices = rawget(_G, 'moho64ui_Notices') and moho64ui_Notices()
    if not notices or not parent then return false end
    if RemasterMenuNotice.box and not IsDestroyed(RemasterMenuNotice.box) then RemasterMenuNotice.box:Destroy() end
    local box = RemasterMenuBitmap(parent)
    box:SetSolidColor('D8101418')
    box.Depth:Set(function() return parent.Depth() + 500 end)
    RemasterMenuLayout.AtLeftTopIn(box, parent, 12, 10)
    -- each sentence wrapped to the box's width; a sentence's first line amber, the log's name grey
    local probe = RemasterMenuUIUtil.CreateText(box, "", 14, RemasterMenuUIUtil.bodyFont)
    probe:Hide()
    local wrap = import("/lua/maui/text.lua").WrapText
    local width = RemasterMenuScale(remasterNoticeWidth)
    local rows = {}
    local function add(text, colour)
        for _, line in wrap(text, width, function(t) return probe:GetStringAdvance(t) end) do
            table.insert(rows, { text = line, colour = colour })
        end
    end
    local count = table.getn(notices)
    RemasterMenuNotice.count = count  -- (how many sentences the box was made from: the menu's watcher shows more)
    for i = 1, math.min(count, 3) do add(notices[i], 'FFE8C048') end
    if count > 3 then add("And " .. (count - 3) .. " more: see the log.", 'FFE8C048') end
    add(notices.log and "Details are in the log (click here to hide this):" or "(click here to hide this)", 'FFA0A8B0')
    if notices.log then add(notices.log, 'FFA0A8B0') end
    local widest, above = 0, false
    RemasterMenuNotice.texts = {}
    for _, row in rows do
        local line = RemasterMenuUIUtil.CreateText(box, row.text, 14, RemasterMenuUIUtil.bodyFont)
        line:SetColor(row.colour)
        line:DisableHitTest()
        if above then RemasterMenuLayout.Below(line, above, 2) else RemasterMenuLayout.AtLeftTopIn(line, box, 8, 6) end
        above = line
        widest = math.max(widest, line.Width())
        table.insert(RemasterMenuNotice.texts, row.text)
    end
    box.Width:Set(function() return widest + RemasterMenuScale(16) end)
    box.Height:Set(function() return above.Bottom() - box.Top() + RemasterMenuScale(6) end)
    box.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' then
            self:Destroy()
            return true
        end
        return false
    end
    -- (the class's own OnDestroy too: an instance's OnDestroy hides it, and a Bitmap's lets go of its texture there)
    box.OnDestroy = function(self)
        if RemasterMenuNotice.box == self then RemasterMenuNotice.box = false end
        if rawget(_G, 'moho64ui_NoticesSeen') then moho64ui_NoticesSeen() end
        RemasterMenuBitmap.OnDestroy(self)
    end
    RemasterMenuNotice.box = box
    return true
end

-- The automatic crash report (ours; ui/user/report.cpp AutoCrashReport; the debugger, 2026-11-15 and 2026-11-18):
-- when the menu is made, the host is asked once to write the report of a crash the time before, unless the profile's
-- option Crash Reports (Options > Interface) is off. The host says it on the notice line below.
-- What the menu's asking did, for the tests: asked (the host was asked), file (the zip written, or false), why (why none).
RemasterAutoCrash = { asked = false, file = false, why = "the menu was not made yet" }

function RemasterAutoCrashReport()
    if not rawget(_G, 'moho64ui_AutoCrashReport') then
        RemasterAutoCrash = { asked = false, file = false, why = "no host function" }
        return nil, RemasterAutoCrash.why
    end
    local options = import('/lua/user/prefs.lua').GetFromCurrentProfile('options') or {}
    if options.remaster_crash_reports == 0 then
        RemasterAutoCrash = { asked = false, file = false, why = "the option Crash Reports is off" }
        return nil, RemasterAutoCrash.why
    end
    local file, why = moho64ui_AutoCrashReport()
    -- (the menu is made again when the player comes back from a game: the first asking's answer is kept)
    if not RemasterAutoCrash.asked then RemasterAutoCrash = { asked = true, file = file or false, why = why or "" } end
    return file, why
end

-- "Report a Problem" on the main menu (the debugger, 2026-11-20: the report by hand, /moho64ui/lua/report.lua): a
-- small line in the menu's bottom left corner, above the bar of the legal text, with the key it is bound to. Grey,
-- white under the mouse; a click asks for one line of what happened and writes the report's zip onto the Desktop.
-- What is shown, for the tests: link (the control, false when none), text (as shown).
RemasterMenuReport = { link = false, text = "" }

function RemasterShowReportLink(parent)
    if not rawget(_G, 'moho64ui_Report') or not parent then return false end
    if RemasterMenuReport.link and not IsDestroyed(RemasterMenuReport.link) then RemasterMenuReport.link:Destroy() end
    local Report = import("/moho64ui/lua/report.lua")
    local ok, key = pcall(Report.KeyText)
    local text = "Report a Problem" .. ((ok and key) and ("  (" .. key .. ")") or "")
    local link = RemasterMenuUIUtil.CreateText(parent, text, 14, RemasterMenuUIUtil.bodyFont)
    link:SetColor('FFA0A8B0')
    link:SetDropShadow(true)
    link.Depth:Set(function() return parent.Depth() + 400 end)
    RemasterMenuLayout.AtLeftIn(link, parent, 20)
    RemasterMenuLayout.AtBottomIn(link, parent, 44)
    link:EnableHitTest()
    link.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            self:SetColor('FFFFFFFF')
        elseif event.Type == 'MouseExit' then
            self:SetColor('FFA0A8B0')
        elseif event.Type == 'ButtonPress' then
            Report.Ask()
            return true
        end
        return false
    end
    RemasterMenuReport.link, RemasterMenuReport.text = link, text
    return true
end

-- "Preparing graphics" on the main menu (ui/REQUESTS.md 58, 2026-11-20): while the renderer compiles shaders (a first
-- start after an install or a new build: the menu's live background comes late and the picture may stand), a line
-- above "Report a Problem" says so with the count so far; it goes four seconds after the last shader.
-- What is shown, for the tests: line (the control, false when none), text (as shown, "" when hidden).
RemasterMenuShaders = { line = false, text = "", last = 0, quiet = 0 }

function RemasterShowShaderWork(parent)
    local work = rawget(_G, 'moho64ui_ShaderWork') and moho64ui_ShaderWork()
    if not work or not parent then return false end
    local m = RemasterMenuShaders
    local busy = work.compiling > 0 or work.compiled ~= m.last
    m.last = work.compiled
    if busy then m.quiet = 0 else m.quiet = m.quiet + 1 end
    if m.quiet >= 2 then  -- (two looks of two seconds without a shader: done)
        if m.line and not IsDestroyed(m.line) then m.line:Hide() end
        m.text = ""
        return false
    end
    if work.compiled == 0 and work.compiling == 0 then return false end
    if not m.line or IsDestroyed(m.line) then
        m.line = RemasterMenuUIUtil.CreateText(parent, "", 14, RemasterMenuUIUtil.bodyFont)
        m.line:SetColor('FFE8C048')
        m.line:SetDropShadow(true)
        m.line:DisableHitTest()
        m.line.Depth:Set(function() return parent.Depth() + 400 end)
        RemasterMenuLayout.AtLeftIn(m.line, parent, 20)
        RemasterMenuLayout.AtBottomIn(m.line, parent, 66)
    end
    m.text = "Preparing graphics (once after an install or a new build): " .. work.compiled .. " shaders so far"
    m.line:SetText(m.text)
    m.line:Show()
    return true
end

-- [supcom-fork] Online games (SupCom 64 step 6, 2026-11-30): the launcher's GPGNet link (ui/net/gpgnet.h; the game
-- started with --gpgnet 127.0.0.1:<port>). The launcher found the lobby on our server; this takes its commands, as the
-- original's GPGNet client did for FAF's lobby.lua, which already knows them:
--   CreateLobby [init mode, port, player name, player id, nat]   the menu goes; FAF's lobby is made (UDP, that port)
--   HostGame [map folder or scenario file, game name]            this player hosts it
--   JoinGame [127.0.0.1:port, host name, host id]                this player joins the host, at a local port of the
--                                                                launcher's relay link
--   ConnectToPeer [127.0.0.1:port, name, id], DisconnectFromPeer [id]   the other players (the lobby's NewPeer is not
--                                                                acted on in an online lobby: lobby_core.h)
--   Exit                                                         (ours) the server's lobby is gone: this game closes
-- It tells the launcher GameState Idle (ready), then Lobby (the lobby is made); FAF's lobby sends the rest itself
-- (Launching, GameOption, Chat, ...). A command for the lobby waits until it is made. SC64GpgNet holds what it did,
-- for the tests.
-- The launcher's own lobby (step 6 task E, 2026-11-30): CreateLobby with init mode 1 (FAF's automatch kind) makes no
-- lobby screen. The launcher's lobby has set the battle up; /moho64ui/lua/sc64_direct.lua connects the games and
-- starts it, the host's with its launcher's setup:
--   SC64Setup [the setup: Skirmish's --session text]             (ours) the host's, before its HostGame
SC64GpgNet = { started = false, state = 'idle', lobby = nil, done = {} }

local function SC64Scenario(map)
    map = tostring(map or '')
    if string.find(map, '/') then return map end
    return '/maps/' .. map .. '/' .. map .. '_scenario.lua'
end

-- (TODO 284) The way back into a battle could not even begin (the game's port is taken, the replay can't be read): the
-- launcher counts a rejoining game as in the battle and passes over its SC64Problem, so the player saw an empty menu for
-- good. Said here, and the game closes, as when a rejoining game gives up later (gamemain.lua SC64RejoinNote).
function SC64RejoinFailed(why)
    local ok, err = pcall(function()
        why = string.sub(tostring(why), 1, 140)  -- (the box is narrow: lanscreen.lua's Short)
        local text = import('/moho64ui/reforged/playerlines.lua').Tr("This game could not come back into the battle: %s.\n\nIt closes in 20 s; you can try again from the launcher.")
        text = string.gsub(text, "%%s", function() return why end, 1)
        SC64GpgNet.rejoinFailed = import('/moho64ui/lua/lanscreen.lua').Box(GetFrame(0), text, function() ExitApplication() end)
    end)
    if not ok then WARN("SupCom 64: the failed rejoin could not be shown: " .. tostring(err)) end
    ForkThread(function()
        WaitSeconds(20)
        LOG("SupCom 64: the rejoin failed: this game closes")
        ExitApplication()
    end)
end

function SC64GpgNetRun()
    local G = SC64GpgNet
    LOG("SupCom 64: the launcher's link is up: an online game")
    GpgNetSend('GameState', 'Idle')
    rawset(_G, 'SC64BattleLaunched', nil)
    local pending = {}
    while true do
        -- (2026-12-05: once the battle is launched (moho64ui/lua/sc64_direct.lua's GameLaunched), this loop stops reading
        -- the launcher's link. The battle has a script state of its own, and a message this one took while the battle
        -- loaded, a server notice in app_test, was lost with this state; the battle's display, moho64ui/reforged/hud.lua,
        -- reads the link from then on)
        if rawget(_G, 'SC64BattleLaunched') then
            LOG("SupCom 64: the battle is launched: its own display reads the launcher's link now")
            return
        end
        local m = moho64ui_GpgNetPoll()
        while m do
            table.insert(pending, m)
            m = moho64ui_GpgNetPoll()
        end
        while table.getn(pending) > 0 do
            local m = pending[1]
            local cmd = m[1]
            if cmd == 'Exit' then
                -- (ours: the lobby on the server is gone before the game started, as when its host closed it)
                LOG("SupCom 64: the launcher asks this game to close (the lobby is gone)")
                ExitApplication()
                return
            elseif cmd == 'ReforgedRejoin' then
                -- (ours, 2026-12-02: back into a battle under way. [the game's replay so far (the launcher adds to it),
                -- this player's id, the UDP port of the relay link, then each player still in it: 127.0.0.1:port, id])
                table.remove(pending, 1)
                if G.state == 'idle' then
                    G.state = 'rejoining'
                    local peers = {}
                    local i = 5
                    while m[i] and m[i + 1] do
                        table.insert(peers, { tostring(m[i]), tonumber(m[i + 1]) })
                        i = i + 2
                    end
                    LOG("SupCom 64: rejoining the battle: " .. table.getn(peers) .. " player(s) still in it")
                    local function rejoin()
                        local ok, why = moho64ui_Rejoin({ File = tostring(m[2]), Uid = tostring(m[3]), Port = tostring(m[4]), Peers = peers })
                        if ok then
                            table.insert(G.done, 'ReforgedRejoin')
                            GpgNetSend('GameState', 'Launching')
                        else
                            GpgNetSend('SC64Problem', 'rejoining failed: ' .. tostring(why))
                            SC64RejoinFailed(why)
                        end
                    end
                    if MenuHide then MenuHide(rejoin) else rejoin() end
                end
                return
            elseif cmd == 'CreateLobby' then
                table.remove(pending, 1)
                if G.state == 'idle' then
                    G.state = 'creating'
                    local direct, port, name, uid = (tonumber(m[2]) == 1), m[3], m[4], tostring(m[5])
                    local function create()
                        local lobby
                        if direct then
                            lobby = import('/moho64ui/lua/sc64_direct.lua')
                            lobby.CreateLobby('UDP', port, name, uid)
                        else
                            lobby = import('/lua/ui/lobby/lobby.lua')
                            lobby.CreateLobby('UDP', port, name, uid, nil, GetFrame(0), ExitApplication, true)
                        end
                        G.lobby, G.state, G.direct = lobby, 'lobby', direct
                        table.insert(G.done, 'CreateLobby')
                        LOG("SupCom 64: the online " .. (direct and "battle's connection (the launcher's lobby)" or "lobby") .. " is made, port " .. tostring(port) .. ", " .. tostring(name) .. " (" .. uid .. ")")
                        GpgNetSend('GameState', 'Lobby')
                    end
                    if MenuHide then MenuHide(create) else create() end
                end
            elseif not G.lobby then
                break  -- (the lobby is being made)
            else
                table.remove(pending, 1)
                local ok, why = pcall(function()
                    if cmd == 'SC64Setup' and G.direct then
                        G.lobby.SetSetup(m[2])
                    elseif cmd == 'SC64ResumeFile' and G.direct then
                        G.lobby.SetResumeFile(m[2], m[3])
                    elseif cmd == 'HostGame' then
                        G.lobby.HostGame(m[3] or 'Online game', SC64Scenario(m[2]), false)
                    elseif cmd == 'JoinGame' then
                        G.lobby.JoinGame(m[2], false, m[3], tostring(m[4]))
                    elseif cmd == 'ConnectToPeer' then
                        G.lobby.ConnectToPeer(m[2], m[3], tostring(m[4]))
                    elseif cmd == 'DisconnectFromPeer' then
                        G.lobby.DisconnectFromPeer(tostring(m[2]))
                    elseif type(cmd) == 'string' and string.sub(cmd, 1, 8) == 'Reforged' then
                        -- (2026-12-05: a message for the battle's own display, moho64ui/reforged/hud.lua, that came while this
                        -- loop still read the link: kept for it, not dropped)
                        local keep = rawget(_G, 'SC64LauncherForHud') or {}
                        table.insert(keep, m)
                        rawset(_G, 'SC64LauncherForHud', keep)
                        return
                    else
                        WARN("SupCom 64: the launcher's link: " .. tostring(cmd) .. " is not known here")
                        return
                    end
                    table.insert(G.done, cmd)
                end)
                if not ok then WARN("SupCom 64: the launcher's " .. tostring(cmd) .. ": " .. tostring(why)) end
            end
        end
        WaitSeconds(0.05)
    end
end

-- [lan] (2026-12-10, game ui-54; a player's report: hosting a LAN game from the launcher showed the main menu for a
-- second, then only the menu's background) The LAN screen's button, the menu's own (Multiplayer > LAN) and the
-- launcher's start (--open lan, --join) alike. The original's ButtonLAN hides the menu first and loads the LAN screen
-- (/lua/ui/lobby/gameselect.lua) after, in MenuHide's callback: a screen whose scripts did not load (one unreadable
-- map in the player's maps folder was enough, before our maputil.lua hook) left the player before the background
-- alone. Here the LAN screen's scripts are loaded first, while the menu is still up: when they do not load, the menu
-- stays and a box says why (/moho64ui/lua/lanscreen.lua). The game's CreateUI defines ButtonLAN each time it makes
-- the menu, so it is guarded each time (SC64GuardLAN, from our CreateUI below).
-- SC64Lan: start (the launcher's start, once asked; false when none or done), guarded (the guard of the menu now).
SC64Lan = { asked = false, start = false, guarded = false }
local SC64MenuEnv = getfenv(1)

function SC64GuardLAN()
    local real = rawget(SC64MenuEnv, 'ButtonLAN')
    if type(real) ~= 'function' or real == SC64Lan.guarded then return end
    local function guarded()
        -- (the reason import gives is "Error importing ..."; the script's own error is the first warning it writes
        -- before, our own lines aside, as a map left out by the maputil.lua hook)
        local said
        local warn = WARN
        rawset(_G, 'WARN', function(...)
            local first = tostring(arg[1] or "")
            if not said and string.sub(first, 1, 11) ~= "SupCom 64: " then said = first end
            return warn(unpack(arg))
        end)
        local ok, why = pcall(import, '/lua/ui/lobby/gameselect.lua')
        rawset(_G, 'WARN', warn)
        if not ok then
            import('/moho64ui/lua/lanscreen.lua').Failed(said or why)
            return
        end
        return real()
    end
    SC64Lan.guarded = guarded
    rawset(SC64MenuEnv, 'ButtonLAN', guarded)
end

-- [lan] The menu's Matchmaking (the original's matchmaking through Steam) did nothing here but write an error: this
-- game has no Steam sign-in (IsSignedInToSteam is missing). It says where online games are instead. The game's CreateUI
-- defines ButtonMatchmaking each time it makes the menu, so it is set each time (from our CreateUI below).
function SC64Matchmaking()
    LOG("SupCom 64: the menu's Matchmaking: not in this game, said so")
    import('/moho64ui/lua/lanscreen.lua').Box(GetFrame(0), "Matchmaking isn't available in this game.\n\n" ..
        "Play online from the launcher's Multiplayer page, or on your own network with Multiplayer LAN.")
end
function SC64GuardMatchmaking()
    if rawget(_G, 'IsSignedInToSteam') or type(rawget(SC64MenuEnv, 'ButtonMatchmaking')) ~= 'function' then return end
    rawset(SC64MenuEnv, 'ButtonMatchmaking', SC64Matchmaking)
end

-- [PR-46] (2026-12-19; players: on an online start the main menu opens, closes, and only then loading begins.) An online
-- game (the launcher's link, --gpgnet) never wants the menu: the launcher answers the game's GameState Idle with
-- CreateLobby at once, and the game's own MenuHide that CreateLobby calls first fades the buttons out (1.5 s) and slides
-- the brackets shut, after the menu had begun to fade in. Here the menu is made as before, and in the same frame, before
-- anything is drawn, the game's own MenuHide is run with its animation done at once (MenuAnimation answers its callback
-- straight away): the menu's group and logo are hidden, the movie stopped, the background dimmed, as MenuHide leaves
-- them, with no menu ever shown. The menu's own animation thread (0.2 s later) finds the same stub, so nothing
-- fades in or plays its sound; MenuHide is a stub too, so CreateLobby's call goes straight on to the lobby. Should the
-- launcher not send CreateLobby or ReforgedRejoin within SC64OnlineMenu.wait seconds, the real functions are put back and
-- the menu shown (a player is never left with an empty screen). A game that is not an online game is not touched. The
-- game's CreateUI defines the animation functions each time it makes the menu, so a menu made again is the real one.
SC64OnlineMenu = { hidden = false, wait = 20 }

local function SC64HideMenuAtOnce()
    local env = SC64MenuEnv
    local animate, hide, show = rawget(env, 'MenuAnimation'), rawget(env, 'MenuHide'), rawget(env, 'MenuShow')
    if type(animate) ~= 'function' or type(hide) ~= 'function' then return false end
    local instant = function(fadeIn, callback) if callback then callback() end end
    rawset(env, 'MenuAnimation', instant)
    hide()
    rawset(env, 'MenuHide', function(callback) if callback then callback() end end)
    SC64OnlineMenu.hidden = true
    LOG("SupCom 64: an online start: the main menu is hidden at once, not shown")
    ForkThread(function()
        local waited = 0
        while SC64GpgNet.state == 'idle' and waited < SC64OnlineMenu.wait do
            WaitSeconds(0.5)
            waited = waited + 0.5
        end
        if SC64GpgNet.state ~= 'idle' or rawget(env, 'MenuAnimation') ~= instant then return end
        LOG("SupCom 64: the launcher sent no CreateLobby in " .. SC64OnlineMenu.wait .. " s: the main menu is shown")
        rawset(env, 'MenuAnimation', animate)
        rawset(env, 'MenuHide', hide)
        SC64OnlineMenu.hidden = false
        if type(show) == 'function' then pcall(show) end
    end)
    return true
end

-- The menu's own screen group is a local of the game's CreateUI: it is caught as CreateUI makes it, so the box is
-- the menu's child and goes with it.
local RemasterMenuCreateUI = CreateUI
function CreateUI(...)
    local real, group = RemasterMenuUIUtil.CreateScreenGroup, nil
    RemasterMenuUIUtil.CreateScreenGroup = function(root, name)
        local made = real(root, name)
        if name == "Main Menu ScreenGroup" then group = made end
        return made
    end
    local ok, result = pcall(RemasterMenuCreateUI, unpack(arg))
    RemasterMenuUIUtil.CreateScreenGroup = real
    if not ok then error(result, 0) end
    local asked, file, whyNot = pcall(RemasterAutoCrashReport)
    LOG("FA Remastered: the automatic crash report: " .. (asked and (file and "written" or tostring(whyNot)) or ("failed: " .. tostring(file))))
    -- (another main menu script may name its group otherwise: the box is then the head's own child)
    local shown, why = pcall(RemasterShowNotices, group or GetFrame(0))
    if not shown then WARN("FA Remastered: the menu's notice line: " .. tostring(why)) end
    -- (only as the menu's own child, so that it goes with the menu)
    local linked, whyNoLink = pcall(RemasterShowReportLink, group)
    if not linked then WARN("FA Remastered: the menu's Report a Problem line: " .. tostring(whyNoLink)) end
    -- [lan] the LAN screen's button guarded (above)
    local guarded, whyNotGuarded = pcall(SC64GuardLAN)
    if not guarded then WARN("SupCom 64: the LAN screen's button: " .. tostring(whyNotGuarded)) end
    local matchmaking, whyNotMatchmaking = pcall(SC64GuardMatchmaking)
    if not matchmaking then WARN("SupCom 64: the menu's Matchmaking: " .. tostring(whyNotMatchmaking)) end
    -- [supcom-fork] the launcher's start, asked once: --open lan opens the LAN/IP Connect screen; --join address:port
    -- the same screen with them filled in (its own last_dc_ipaddress / last_dc_port, as it keeps them after a Connect)
    -- [lan] kept until a menu is made: a player without a profile gets the original's Profile Manager from CreateUI
    -- and no menu (no ButtonLAN; the start was lost with an error, 2026-12-10), and the menu once the profile is made
    -- (the Profile Manager calls CreateUI again)
    if not SC64Lan.asked then
        SC64Lan.asked = true
        SC64Lan.start = rawget(_G, 'moho64ui_MenuStart') and moho64ui_MenuStart() or false
    end
    local start = SC64Lan.start
    if start and not rawget(SC64MenuEnv, 'ButtonLAN') then
        LOG("SupCom 64: the launcher's start waits for the main menu (no profile yet: the Profile Manager first)")
        start = false
    end
    if start then
        SC64Lan.start = false
        ForkThread(function()
            WaitSeconds(0.2)  -- (the menu shown first, so that ButtonLAN's MenuHide has something to hide)
            if start.join then
                local at = string.find(start.join, ":%d+$")
                if at then
                    local Prefs = import('/lua/user/prefs.lua')
                    Prefs.SetToCurrentProfile('last_dc_ipaddress', string.sub(start.join, 1, at - 1))
                    Prefs.SetToCurrentProfile('last_dc_port', string.sub(start.join, at + 1))
                end
            end
            local opened, whyNot = pcall(function() return ButtonLAN() end)
            LOG("SupCom 64: the launcher's start: " .. (start.join and ("join " .. start.join) or tostring(start.screen))
                .. (opened and ", the LAN screen opened" or (", failed: " .. tostring(whyNot))))
        end)
    end
    -- [supcom-fork] an online game (step 6): the launcher's link (--gpgnet) drives FAF's own lobby
    if rawget(_G, 'GpgNetActive') and GpgNetActive() and not SC64GpgNet.started then
        SC64GpgNet.started = true
        ForkThread(SC64GpgNetRun)
        -- [PR-46] no menu on an online start (above)
        local hid, whyNotHid = pcall(SC64HideMenuAtOnce)
        if not hid then WARN("SupCom 64: hiding the main menu for an online start: " .. tostring(whyNotHid)) end
    end
    -- [keypage] the launcher's Hotkeys page (/moho64ui/reforged/keyfile.lua)
    if group then
        local okPage, whyPage = pcall(function() import('/moho64ui/reforged/keyfile.lua').Start() end)
        if not okPage then WARN("Reforged hotkeys: the launcher's page: " .. tostring(whyPage)) end
    end
    -- (a notice that comes while the menu is up, as when the graphics device was lost and the background could not
    -- be restored, is shown within two seconds too, with those already there)
    if group then
        ForkThread(function()
            while not IsDestroyed(group) do
                WaitSeconds(2)
                if IsDestroyed(group) then break end
                local now = rawget(_G, 'moho64ui_Notices') and moho64ui_Notices()
                local count = now and table.getn(now) or 0
                local box = RemasterMenuNotice.box
                if count > 0 and (not box or IsDestroyed(box) or count ~= RemasterMenuNotice.count) then
                    pcall(RemasterShowNotices, group)
                end
                pcall(RemasterShowShaderWork, group)
            end
        end)
    end
    return result
end
