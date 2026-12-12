-- [U8] (bugs1, 2026-12-11) The connectivity window's timing and the automatic eject (ui/data/stock/hook/lua/ui/dialogs/
-- disconnect.lua, ui.md F-ui-156). Run it in any launched game (cheats off, a few armies; the options DisconnectionDelay
-- and ReforgedMode as the run sets them): the program's clients are replaced by a list of three made here (State.clients,
-- State.eject), whose quiet times the test moves, and the window is read through State.rows. Checked: the window opens when
-- a client has been quiet for 5 seconds, not before; the Eject button unlocks 5, 25 or 85 seconds later by the delay
-- (Tournament, Quick, Regular) and its label counts down; a click on it votes (EjectSessionClient); the game ejects a
-- player by itself after max(2 x that, 85) seconds, once, again after the player has answered and gone quiet anew; an
-- observer's game ejects as soon as ejecting unlocks; the local client and a client that is gone get no button and are never
-- ejected; the lobby's option is read. A Vanilla game: the window is the original's (nothing of ours).
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
ForkThread(function()
    WaitSeconds(8)
    local vanilla = (SessionGetScenarioInfo().Options or {}).ReforgedMode == 'vanilla'
    local dis = import('/lua/ui/dialogs/disconnect.lua')
    local ejected = {}
    local clients = {
        { name = 'Me', connected = true, ['local'] = true, ping = 20, quiet = 0, ejectedBy = {} },
        { name = 'Bee', connected = true, ['local'] = false, ping = 40, quiet = 0, ejectedBy = {} },
        { name = 'Cee', connected = true, ['local'] = false, ping = 60, quiet = 0, ejectedBy = {} },
    }
    dis.State.clients = function() return clients end
    dis.State.eject = function(i) table.insert(ejected, i) end
    if vanilla then
        clients[3].quiet = 200000
        dis.Update()
        WaitSeconds(0.5)
        check("Vanilla: the original's window knows nothing of the fake clients", dis.State.panel, false)
        check("Vanilla: nobody is ejected", table.getn(ejected), 0)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local function quiet(i, ms) clients[i].quiet = ms; dis.Update(); WaitSeconds(0.2) end
    local function panelUp() return dis.State.panel and not IsDestroyed(dis.State.panel) and true or false end
    local function label(i) return dis.State.rows[i].label:GetText() end

    check("the lobby's option is read (regular when none is set)", dis.Delay(), ({ tournament = 10, quick = 30, regular = 90 })[(SessionGetScenarioInfo().Options or {}).DisconnectionDelay or 'regular'])
    -- Regular, the delay of the game's own default
    dis.State.delay = 90
    quiet(1, 0)
    check("everybody answers: no window", panelUp(), false)
    quiet(3, 4900)
    check("4.9 seconds quiet: no window yet", panelUp(), false)
    quiet(3, 6000)
    check("6 seconds quiet: the window is up", panelUp(), true)
    check("with a row for each client", table.getn(dis.State.rows), 3)
    check("the quiet client's row says it is quiet", string.find(dis.State.rows[3].quiet:GetText(), '0:06', 1, true) ~= nil, true)
    check("the Eject button counts down (84 s)", label(3), "Eject in 84 s")
    check("and does nothing yet", dis.State.rows[3].enabled, false)
    dis.State.rows[3].button:HandleEvent({ Type = 'ButtonPress' })
    check("a click on it before then votes for nothing", table.getn(ejected), 0)
    check("the local client has no Eject button", dis.State.rows[1].button:IsHidden(), true)
    quiet(3, 89900)
    check("89.9 seconds quiet (84.9 after the window): still locked", dis.State.rows[3].enabled, false)
    quiet(3, 90000)
    check("90 seconds quiet (85 after the window): the button unlocks", dis.State.rows[3].enabled, true)
    check("and says so", label(3), LOC("<LOC UI_Disco0005>Eject From Game"))
    check("the other connected client's button unlocks too", dis.State.rows[2].enabled, true)
    check("the local client's does not exist still", dis.State.rows[1].button:IsHidden(), true)
    check("the game has not ejected yet", table.getn(ejected), 0)
    dis.State.rows[3].button:HandleEvent({ Type = 'ButtonPress' })
    check("a click on it votes to eject that client", ejected[1], 3)
    ejected = {}
    dis.State.ejected = {}
    quiet(3, 174900)
    check("174.9 seconds quiet: not yet ejected by the game", table.getn(ejected), 0)
    quiet(3, 175000)
    check("175 seconds quiet (170 after the window): the game votes to eject", ejected[1], 3)
    check("only that client", table.getn(ejected), 1)
    quiet(3, 200000)
    check("and only once", table.getn(ejected), 1)
    -- it answers again, the window goes; it goes quiet anew: ejected again
    quiet(3, 0)
    check("it answers: the window is gone", panelUp(), false)
    quiet(3, 175000)
    check("quiet anew: voted again", table.getn(ejected), 2)
    quiet(3, 0)
    ejected = {}
    -- Tournament
    dis.State.delay = 10
    quiet(3, 10000)
    check("Tournament: 10 seconds quiet (5 after the window) the button unlocks", dis.State.rows[3].enabled, true)
    quiet(3, 9900)
    check("Tournament: 9.9 seconds quiet: locked", dis.State.rows[3].enabled, false)
    quiet(3, 89900)
    check("Tournament: not ejected by the game before 90 s quiet", table.getn(ejected), 0)
    quiet(3, 90000)
    check("Tournament: ejected by the game at 90 s quiet (85 after the window)", ejected[1], 3)
    quiet(3, 0)
    ejected = {}
    -- Quick
    dis.State.delay = 30
    quiet(3, 29900)
    check("Quick: 29.9 seconds quiet: locked", dis.State.rows[3].enabled, false)
    quiet(3, 30000)
    check("Quick: 30 seconds quiet (25 after the window): unlocked", dis.State.rows[3].enabled, true)
    quiet(3, 89900)
    check("Quick: not ejected by the game before 90 s quiet", table.getn(ejected), 0)
    quiet(3, 90000)
    check("Quick: ejected by the game at 90 s quiet", ejected[1], 3)
    quiet(3, 0)
    ejected = {}
    -- an observer's game
    dis.State.observer = true
    quiet(3, 29900)
    check("Observer (Quick): 29.9 seconds quiet: not ejected", table.getn(ejected), 0)
    quiet(3, 30000)
    check("Observer (Quick): ejects as soon as ejecting is allowed (30 s quiet)", ejected[1], 3)
    dis.State.observer = nil
    quiet(3, 0)
    ejected = {}
    -- a client that is gone: no button, never ejected; the local client never ejected even when "quiet"
    dis.State.delay = 10
    clients[2].connected = false
    clients[2].quiet = 500000
    clients[2].ejectedBy = { 'Cee' }
    clients[1].quiet = 500000
    quiet(3, 0)
    check("a gone client or a quiet local one does not open the window by itself", panelUp(), true)
    check("a client that is gone has no button", dis.State.rows[2].button:IsHidden(), true)
    check("nobody is ejected: not the local client, not the one that is gone", table.getn(ejected), 0)
    check("who ejected the gone client is shown", string.find(dis.State.rows[2].ejectedBy:GetText(), 'Cee', 1, true) ~= nil, true)
    dis.State.clients, dis.State.eject, dis.State.delay = nil, nil, nil
    dis.DestroyDialog()
    check("the window is closed on request", panelUp(), false)
    LOG("TEST done: " .. failed .. " failed")
end)
