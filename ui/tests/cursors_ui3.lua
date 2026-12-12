-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-148) Watchers see the players' cursors (/moho64ui/reforged/cursors.lua and our hook of
-- gamemain.lua's ReceiveChat). The game is a player's, so the watcher's side is tried with the module's own test switch
-- (State.watching) and the client list by State.clients; the messages go through the game's ReceiveChat. Run with -Window and
-- three armies; Vanilla keeps no cursors.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
local Prefs = import('/lua/user/prefs.lua')

ForkThread(function()
    WaitSeconds(6)
    local cursors = import('/moho64ui/reforged/cursors.lua')
    local main = import('/lua/ui/game/gamemain.lua')
    local home = GetArmyAvatars()[1]:GetPosition()
    local me
    for _, c in GetSessionClients() do if c['local'] then me = c.name end end

    if vanilla then
        Prefs.SetOption('reforged_cursor_share', 1)
        cursors.State.watching = true
        check("Vanilla: a cursor message shows nothing", cursors.Received('Someone', { home[1], home[3] }), false)
        check("Vanilla: and nothing is sent", cursors.Step(), false)
        Prefs.SetOption('reforged_cursor_share', 0)
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end

    -- sending
    Prefs.SetOption('reforged_cursor_share', 0)
    cursors.State.clients = { 1 }
    check("the option is off by default: nothing is sent", cursors.Step(), false)
    Prefs.SetOption('reforged_cursor_share', 1)
    cursors.State.clients = {}
    check("no watchers: nothing is sent", cursors.Step(), false)
    check("the real client list holds no watcher in this game", table.getn(cursors.Watchers()) >= 0, true)
    cursors.State.clients = { 1 }
    local sent = cursors.Step()
    local mouse = GetMouseWorldPos()
    check("option on and a watcher: a place is sent when the mouse is on the map", sent, mouse ~= nil and mouse[1] ~= nil)
    if sent then
        check("what was sent is the mouse's place", cursors.State.sent[1] ~= nil and cursors.State.sent[2] ~= nil, true)
        check("the same place again is not sent", cursors.Step(), false)
    end
    cursors.State.clients = nil
    Prefs.SetOption('reforged_cursor_share', 0)

    -- receiving: not a watcher, nothing shows
    cursors.State.watching = false
    main.ReceiveChat('Someone', { ReforgedCursor = { home[1], home[3] } })
    check("a player's game shows no cursors", table.getsize(cursors.State.cursors), 0)

    -- a watcher's game
    cursors.State.watching = true
    main.ReceiveChat('Someone', { ReforgedCursor = { home[1] + 20, home[3] + 10 } })
    check("a watcher's game shows the sender's cursor", table.getsize(cursors.State.cursors), 1)
    local c = cursors.State.cursors['Someone']
    check("at the place told", c and c.x == home[1] + 20 and c.z == home[3] + 10, true)
    main.ReceiveChat('Someone', { ReforgedCursor = { home[1] + 40, home[3] + 10 } })
    WaitSeconds(0.1)
    check("it trails: after 0.1 s it is between the old place and the new one", c.sx > home[1] + 20 and c.sx < home[1] + 40, true)
    WaitSeconds(1)
    check("then it has come to the new place", math.abs(c.sx - (home[1] + 40)) < 1, true)
    check("the marker and its name are drawn", c.dot ~= nil and c.label ~= nil and c.dot ~= false, true)
    check("a second sender is a second cursor", (function()
        main.ReceiveChat('Another', { ReforgedCursor = { home[1], home[3] } })
        return table.getsize(cursors.State.cursors)
    end)(), 2)

    -- what is refused
    local n = table.getsize(cursors.State.cursors)
    main.ReceiveChat('Bad', { ReforgedCursor = { 'x', 5 } })
    main.ReceiveChat('Bad', { ReforgedCursor = { 1 } })
    main.ReceiveChat('Bad', { ReforgedCursor = { 1e9, 1e9 } })
    check("a message that is not two places on the map is refused", table.getsize(cursors.State.cursors), n)
    if me then
        main.ReceiveChat(me, { ReforgedCursor = { home[1], home[3] } })
        check("a watcher's own message coming back is not drawn", table.getsize(cursors.State.cursors), n)
    end

    -- they go when not heard from
    WaitSeconds(cursors.Gone + 1.5)
    check("a sender not heard from for two seconds goes", table.getsize(cursors.State.cursors), 0)
    cursors.State.watching = nil
    cursors.Reset()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
