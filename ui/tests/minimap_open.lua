-- [minimap] (2026-12-09, a player: "opening the mini map causes the game to crash") The minimap opened in a running
-- game, the ways a player opens it on the original game's own scripts (/lua/ui/game/minimap.lua, unchanged): its
-- switch (minimap.ToggleMinimap: the multifunction panel's map options "Enabled", the window's close button's
-- OnClose), the HUD hidden and shown again (gamemain's Contract / Expand), opened and closed over and over, moved and
-- resized while open, the main camera moved by a press on it; then its ground drawn anew with the commander's name
-- gone and a control group in its place, and with neither. Every step is drawn by the frames between: run in a live
-- window (run_test.ps1 -Window, the window kept hidden by MOHO64UI_HIDDEN_WINDOW=1), where the crash was: the minimap's
-- ground drawn anew inside the window's frame that the custom names' anchors began (WorldPicture::DrawMinimap). Without
-- --window only the --screenshot at the end draws, and nothing here can crash. A note goes to the log before each step,
-- so a crash's log says where it was; a crash leaves no "TEST done" line.
-- Run by work/minimap/run_test.ps1 (a launched game, the stock scripts):
--   -- /mmopen first|shown   first: the minimap hidden at the start (the profile's stratview nil, a new player's);
--                            shown: the profile says it is open (the game starts with it shown)
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local case = (GetCommandLineArg("/mmopen", 1) or {})[1] or "first"
local function note(what) LOG("TEST note: " .. what) end
-- (-- /replay <a copy>: run as --lua too, the front end's part launches that replay and the game's part below runs in
--  it; as ui/tests/layout_replay.lua does)
local replay = (GetCommandLineArg("/replay", 1) or {})[1]
if replay and not (rawget(_G, "SessionIsActive") and SessionIsActive()) then
    ForkThread(function()
        WaitSeconds(3)
        if not LaunchReplaySession(replay) then
            LOG("TEST FAIL the replay does not start: " .. replay)
            LOG("TEST done: 1 failed")
            ExitApplication()
        end
    end)
    return
end

ForkThread(function()
    local gamemain = import("/lua/ui/game/gamemain.lua")
    local minimap = import("/lua/ui/game/minimap.lua")
    -- (the original's ToggleMinimap does nothing while the HUD is hidden, as it is until the game's opening is over)
    local waited = 0
    while (gamemain.gameUIHidden or not minimap.controls.displayGroup) and waited < 60 do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    WaitSeconds(1)
    local group = minimap.controls.displayGroup
    if not group then
        check("the game's minimap window was made", false, true)
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end
    local Prefs = import('/lua/user/prefs.lua')
    local avatars = GetArmyAvatars() or {}
    local acu = avatars[1]
    note("at the start (" .. waited .. " s for the HUD): the profile's stratview " .. tostring(Prefs.GetFromCurrentProfile('stratview')) ..
         ", the window hidden " .. tostring(group:IsHidden()) .. ", the commander's custom name " ..
         tostring(acu and acu:GetCustomName() or nil))
    check("the minimap at the start (" .. case .. ")", not group:IsHidden(), case == "shown")
    if SessionIsReplay() then
        note("a replay (focus army " .. tostring(GetFocusArmy()) .. ")")
    else
        check("the commander is named after its player (the custom names draw: their anchors begin the window's frame)",
              acu ~= nil and (acu:GetCustomName() or "") ~= "", true)
    end
    note("scale " .. tostring(rawget(_G, 'moho64ui_InterfaceScale') and moho64ui_InterfaceScale() or 1) ..
         ", frame " .. GetFrame(0).Width() .. "x" .. GetFrame(0).Height())
    -- shown or hidden by its switch (the switch flips the script's own state: flipped until the window is as wanted)
    local function setShown(want, what)
        local tries = 0
        while (not group:IsHidden()) ~= want and tries < 3 do
            minimap.ToggleMinimap()
            tries = tries + 1
        end
        if tries ~= 1 then note(what .. ": the switch pressed " .. tries .. " times") end
    end

    -- 1. opened mid-game (closed first when the game started with it open)
    if not group:IsHidden() then
        note("1. closing the minimap shown since the start")
        setShown(false, "1. closed")
        WaitSeconds(1)
    end
    note("1. opening the minimap (ToggleMinimap) at game time " .. string.format("%.1f", GetGameTimeSeconds()))
    setShown(true, "1. opened")
    WaitSeconds(2)
    check("1. opened mid-game, the game goes on drawing it", not group:IsHidden(), true)
    local mini = minimap.controls.miniMap
    note("1. its view " .. mini.Left() .. "," .. mini.Top() .. " - " .. mini.Right() .. "," .. mini.Bottom())

    -- 2. closed and opened again, quickly and slowly
    for i = 1, 6 do
        local pause = math.mod(i, 2) == 0 and 0.5 or 0.05  -- (Lua 5.0: no % operator)
        note("2. close " .. i)
        setShown(false, "2. close " .. i)
        WaitSeconds(pause)
        note("2. open " .. i)
        setShown(true, "2. open " .. i)
        WaitSeconds(pause)
    end
    WaitSeconds(0.5)
    check("2. closed and opened 6 times", not group:IsHidden(), true)

    -- 3. the window's close button's way (OnClose: ToggleMinimap and the multifunction panel told), then the panel's way
    note("3. OnClose (the close button)")
    group:OnClose()
    WaitSeconds(0.5)
    check("3. closed by its close button", group:IsHidden(), true)
    note("3. opened again")
    setShown(true, "3. opened again")
    import('/lua/ui/game/multifunction.lua').UpdateMinimapState()
    WaitSeconds(1)
    check("3. opened again", not group:IsHidden(), true)

    -- 4. the HUD hidden and back (gamemain's Contract / Expand, as the panels' collapse does)
    note("4. Contract")
    minimap.Contract()
    WaitSeconds(0.5)
    note("4. Expand")
    minimap.Expand()
    WaitSeconds(1)
    check("4. back after the HUD came back", not group:IsHidden(), true)

    -- 5. moved and resized while open (as its window's edges dragged do: window.lua sets the edges), bigger and smaller;
    --    each new size draws its ground anew
    local sizes = { { 10, 157, 600, 500 }, { 300, 200, 1100, 900 }, { 40, 120, 200, 280 }, { 10, 157, 237, 367 } }
    for i, s in ipairs(sizes) do
        note(string.format("5. resized to %d,%d - %d,%d", s[1], s[2], s[3], s[4]))
        group.Left:Set(s[1]); group.Top:Set(s[2]); group.Right:Set(s[3]); group.Bottom:Set(s[4])
        WaitSeconds(0.5)
    end
    -- (and dragged bigger a few pixels a frame, as a player's drag of its corner: a new ground for each)
    note("5. dragged bigger, a new size every few frames")
    for i = 1, 30 do
        group.Right:Set(237 + i * 4); group.Bottom:Set(367 + i * 3)
        WaitSeconds(0.02)
    end
    WaitSeconds(0.5)
    check("5. moved and resized while open", not group:IsHidden(), true)

    -- 6. a left press on it (the main camera goes there) and a drag
    mini = minimap.controls.miniMap
    local x, y = (mini.Left() + mini.Right()) / 2, (mini.Top() + mini.Bottom()) / 2
    note("6. a press on the minimap at " .. x .. "," .. y)
    moho64ui_MouseMove(x, y)
    moho64ui_MouseButton("Left", true, x, y)
    WaitSeconds(0.2)
    moho64ui_MouseMove(x + 20, y + 10)
    WaitSeconds(0.2)
    moho64ui_MouseButton("Left", false, x + 20, y + 10)
    WaitSeconds(0.5)
    check("6. pressed and dragged on", not group:IsHidden(), true)

    -- 7. the commander's name gone, a control group in its place (the control groups' numbers ask for the same anchors),
    --    and its ground drawn anew (a new size)
    if acu and not SessionIsReplay() then
        note("7. the custom name taken off, the commander in control group 1, the minimap resized")
        acu:SetCustomName("")
        acu:AddSelectionSet("1")
        group.Right:Set(300); group.Bottom:Set(420)
        WaitSeconds(1)
        check("7. drawn anew with a control group", not group:IsHidden(), true)
        -- 8. neither: no anchors asked, the ground drawn between frames as it always could be
        note("8. no custom name, no control group, the minimap resized")
        acu:RemoveSelectionSet("1")
        group.Right:Set(260); group.Bottom:Set(390)
        WaitSeconds(1)
        check("8. drawn anew with neither", not group:IsHidden(), true)
    end

    -- 9. last: closed, then opened for the end (a --screenshot draws it)
    note("9. closed, then opened for the end")
    setShown(false, "9. closed")
    WaitSeconds(0.5)
    setShown(true, "9. opened")
    WaitSeconds(1)
    check("9. open at the end", not group:IsHidden(), true)
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(0.5)
    ExitApplication()  -- (the run ends here, not at its last frame; a --screenshot is still drawn)
end)
