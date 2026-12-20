-- PR-46: on an online start (the launcher's link, --gpgnet) the main menu is not shown at all, and the game goes on to its
-- lobby at once; a game on its own has its main menu as always. (Front end, hidden or in a window; with a link made by a
-- stand-in for the launcher: work/leftover3/tools/fake_launcher.py <port> <mode> <timeline file> <seconds> answers the game's
-- GameState Idle with CreateLobby [mode, 16099, 'Tester', 7, 1] as launcher/online/src/session.rs does; mode -1 never answers.)
--   moho64ui --init <init.lua> --prefs <scratch prefs> --stage frontend --window --size 1280x720 --no-sound
--            [--gpgnet 127.0.0.1:<port>] --lua ui/tests/online_menu_pr46.lua --frames 2000000000 --log out.log
--            (MOHO64UI_HIDDEN_WINDOW=1 for a window never shown)
-- With the link: from the first frame the menu exists, no button of it is ever drawn shown (each frame checked), the lobby
-- connection is made within one second of the link coming up (before the fix: after the menu's 1.5 s of fading and its
-- brackets, 2.2 s); with no CreateLobby for 20 s (mode -1) the menu comes back. Without it: the menu's buttons are shown,
-- the hide is not made. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local kButtons = { 'Campaign', 'Skirmish', 'Multiplayer LAN', 'Exit' }
-- (how many of the menu's four buttons' labels are drawn: shown themselves and in every parent)
local function buttonsShown()
    local n = 0
    GetFrame(0):ApplyFunction(function(control)
        if control.GetText and not IsDestroyed(control) then
            local text = control:GetText()
            for _, k in kButtons do
                if text == k then
                    local c, shown = control, true
                    while c and shown do
                        if c:IsHidden() then shown = false end
                        c = c.GetParent and c:GetParent() or nil
                    end
                    if shown then n = n + 1 end
                end
            end
        end
    end)
    return n
end
local function waitFor(seconds, done)
    local untilAt = moho64ui_WallSeconds() + seconds
    while moho64ui_WallSeconds() < untilAt do
        if done() then return true end
        WaitFrames(1)
    end
    return done()
end
local online = rawget(_G, 'GpgNetActive') and GpgNetActive() and true or false
local M = import("/lua/ui/menus/main.lua")
local OM = rawget(M, 'SC64OnlineMenu') or { hidden = false }  -- (the fix is not there: no hide)
local mode = (GetCommandLineArg("/menumode", 1) or {})[1] or "answered"
ForkThread(function()
    local t0 = moho64ui_WallSeconds()
    LOG("TEST note: online link " .. tostring(online) .. ", launcher " .. mode)
    -- every frame from the start: the largest number of the menu's buttons drawn at once, and when the first came
    local most, firstShown = 0, nil
    local lobbyAt = nil
    local frames = 0
    local untilAt = t0 + (online and mode == "silent" and 26 or 5)
    while moho64ui_WallSeconds() < untilAt do
        local n = buttonsShown()
        if n > most then most = n end
        if n > 0 and not firstShown then firstShown = moho64ui_WallSeconds() - t0 end
        local G = rawget(M, 'SC64GpgNet')
        if G and G.state == 'lobby' and not lobbyAt then lobbyAt = moho64ui_WallSeconds() - t0 end
        if online and mode == "silent" and firstShown and moho64ui_WallSeconds() - t0 > 19 then
            -- (the fallback: after SC64OnlineMenu.wait the menu is shown again)
        end
        frames = frames + 1
        WaitFrames(1)
    end
    local G = rawget(M, 'SC64GpgNet')
    LOG(string.format("TEST note: %d frames; most buttons drawn %d; first drawn at %s s; lobby made at %s s; state %s", frames, most,
        tostring(firstShown and string.format("%.2f", firstShown)), tostring(lobbyAt and string.format("%.2f", lobbyAt)), tostring(G and G.state)))
    if online and mode ~= "silent" then
        check("an online start: the main menu's hide was made at once", OM.hidden, true)
        check("no button of the main menu was ever drawn", most, 0)
        check("the online connection is made", G.state, 'lobby')
        check("and made within a second of the start (it was 2.2 s after the link came up before)", lobbyAt ~= nil and lobbyAt < 1.5, true)
    elseif online then
        check("the launcher sent nothing: the menu is shown again after SC64OnlineMenu.wait", most > 0, true)
        check("and its hide is undone", OM.hidden, false)
        check("it was not drawn before that (first drawn after 19 s)", firstShown ~= nil and firstShown > 19, true)
    else
        check("a game on its own: the hide is not made", OM.hidden, false)
        check("the main menu's buttons are drawn", most, 4)
        check("its first button within 3 s", firstShown ~= nil and firstShown < 3, true)
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
