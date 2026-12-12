-- [bugs1] (ours, 2026-12-11; ui.md F-ui-156, U8) This file is a hook: the program reads it after the original game's
-- /lua/ui/dialogs/disconnect.lua, which stays as it is, as one chunk with it. The original's connectivity window opens when
-- a player has been quiet for 5 seconds, lists every client with its ping or the time it has been quiet, and offers an Eject
-- button per client that unlocks 15 seconds after the window opened; nothing is ejected unless a player clicks. In a
-- Reforged game the window is ours instead (a Vanilla game: the original's, as it is):
--   - the lobby's Disconnection Delay (the game option DisconnectionDelay: tournament 10 s, quick 30 s, regular 90 s,
--     regular when none) says when ejecting unlocks: delay less 5 seconds after the window opened, that is 5, 25 or 85;
--   - a player who has been quiet for max(2 x that, 85) seconds after the window opened (170 s at most, 85 s for Tournament
--     and Quick) is ejected automatically: this player's vote to eject is cast by the game itself;
--   - an observer's game votes to eject a quiet player as soon as ejecting is allowed;
--   - the window is as the original's (a client's number, name, ping or "quiet m:ss", who ejected it, the Eject button),
--     the button saying when it unlocks.
-- The window's age is the longest quiet time of the connected clients less the 5 seconds before it opens, so everything is a
-- function of what the program tells about the clients (GetSessionClients). Nothing here changes what the simulation does:
-- an eject is the player's vote (EjectSessionClient), as a click on the button casts it.
-- For the tests: State.clients and State.eject replace GetSessionClients and EjectSessionClient, State.delay the lobby's
-- delay in seconds, State.observer whether this is an observer's game; State.rows tells what is shown.
do
    local SC64OriginalUpdate, SC64OriginalDestroyDialog = Update, DestroyDialog

    State = { rows = {}, ejected = {}, panel = false }
    DelaySeconds = { tournament = 10, quick = 30, regular = 90 }
    QuietBeforeWindow = 5      -- seconds quiet before the window opens
    MinAuto = 85               -- the least a quiet player is waited for before the game ejects them

    local function SC64Vanilla()
        local ok, v = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
        return ok and v
    end

    -- the lobby's delay, in seconds
    function Delay()
        if State.delay then return State.delay end
        local options = (SessionGetScenarioInfo() or {}).Options or {}
        return DelaySeconds[options.DisconnectionDelay or 'regular'] or DelaySeconds.regular
    end

    -- the longest quiet time of the connected clients that is past the window's opening, in seconds (0 when none)
    function WindowAge(clients)
        local age = 0
        for _, c in clients do
            if c.connected and c.quiet and c.quiet > QuietBeforeWindow * 1000 then
                age = math.max(age, c.quiet / 1000 - QuietBeforeWindow)
            end
        end
        return age
    end

    -- what each client's row allows: { unlocked, auto, wait }: the button works; the game ejects it now; seconds to the button
    function Decide(clients, delay, observer)
        local unlockAfter = delay - QuietBeforeWindow
        local autoAfter = math.max(2 * unlockAfter, MinAuto)
        local age = WindowAge(clients)
        local out = {}
        for i, c in clients do
            local row = { unlocked = false, auto = false, wait = 0 }
            if c.connected and not c['local'] then
                row.unlocked = age >= unlockAfter
                row.wait = math.max(0, math.ceil(unlockAfter - age))
                if c.quiet and c.quiet > QuietBeforeWindow * 1000 then
                    local lag = c.quiet / 1000 - QuietBeforeWindow
                    row.auto = lag >= (observer and unlockAfter or autoAfter)
                end
            end
            out[i] = row
        end
        return out
    end

    local function Clients()
        if State.clients then return State.clients() end
        return GetSessionClients()
    end
    local function Eject(index)
        table.insert(State.ejected, index)
        if State.eject then State.eject(index) else EjectSessionClient(index) end
    end

    function DestroyDialog()
        SC64OriginalDestroyDialog()
        if State.panel and not IsDestroyed(State.panel) then State.panel:Destroy() end
        State.panel, State.rows = false, {}
    end

    local function Panel(clients)
        import('/lua/ui/game/worldview.lua').UnlockInput()
        import('/lua/ui/game/gamemain.lua').KillWaitingDialog()
        GetCursor():Show()
        DestroyDialog()
        local count = table.getn(clients)
        local parent = Group(GetFrame(0))
        parent.Depth:Set(GetFrame(0):GetTopmostDepth() + 10)
        LayoutHelpers.AtCenterIn(parent, GetFrame(0))
        parent.Width:Set(LayoutHelpers.ScaleNumber(500))
        parent.Height:Set(LayoutHelpers.ScaleNumber(36 + 54 * count))
        local back = Bitmap(parent)
        back:SetSolidColor('f00e141b')
        LayoutHelpers.FillParent(back, parent)
        local title = UIUtil.CreateText(parent, LOC("<LOC UI_Disco0000>Connectivity"), 18, UIUtil.titleFont)
        title:SetColor('ffe8eef2')
        title:DisableHitTest()
        LayoutHelpers.AtLeftTopIn(title, parent, 14, 8)
        State.rows = {}
        for i, c in clients do
            local row = Bitmap(parent)
            row:SetSolidColor('ff18222c')
            LayoutHelpers.AtLeftTopIn(row, parent, 6, 36 + 54 * (i - 1))
            row.Width:Set(LayoutHelpers.ScaleNumber(488))
            row.Height:Set(LayoutHelpers.ScaleNumber(50))
            local function Text(label, size, x, y, color)
                local t = UIUtil.CreateText(row, label, size, UIUtil.fixedFont)
                t:SetColor(color or 'ffbadbdb')
                t:DisableHitTest()
                LayoutHelpers.AtLeftTopIn(t, row, x, y)
                return t
            end
            local r = { index = i }
            r.id = Text(tostring(i), 20, 6, 3, 'ffffffff')
            r.name = Text(c.name or '', 16, 30, 5)
            r.ping = Text('', 14, 8, 30)
            r.quiet = Text('', 14, 140, 30)
            r.ejectedBy = Text('', 14, 250, 5)
            local button = Bitmap(row)
            button:SetSolidColor('ff2c3a48')
            LayoutHelpers.AtLeftTopIn(button, row, 340, 24)
            button.Width:Set(LayoutHelpers.ScaleNumber(140))
            button.Height:Set(LayoutHelpers.ScaleNumber(22))
            r.label = UIUtil.CreateText(button, '', 13, UIUtil.bodyFont)
            r.label:SetColor('ffe8eef2')
            r.label:DisableHitTest()
            LayoutHelpers.AtCenterIn(r.label, button)
            r.button = button
            r.enabled = false
            button.HandleEvent = function(self, event)
                if event.Type == 'ButtonPress' and r.enabled then Eject(r.index) end
                return true
            end
            State.rows[i] = r
        end
        State.panel = parent
        return parent
    end

    local function Fill(clients, decisions)
        for i, c in clients do
            local r = State.rows[i]
            if r then
                if c.connected then
                    if c.quiet < 5000 then
                        r.ping:SetText(LOCF("%s: %d", "<LOC UI_Disco0003>Ping (ms)", c.ping))
                        r.quiet:SetText('')
                        r.ping:SetColor('FFbadbdb')
                    else
                        r.ping:SetText(LOCF("%s: ---", "<LOC UI_Disco0003>Ping (ms)"))
                        r.ping:SetColor('FFe24f2d')
                        r.quiet:SetColor('FFe24f2d')
                        r.quiet:SetText(LOCF("%s: %d:%02d", "<LOC UI_Disco0004>Quiet (m:s)", c.quiet / 60000, math.mod(c.quiet / 1000, 60)))
                    end
                else
                    r.ping:SetText('')
                    r.quiet:SetText('')
                end
                local ejectedBy = ''
                for _, v in c.ejectedBy or {} do
                    if ejectedBy ~= '' then ejectedBy = ejectedBy .. ', ' .. tostring(v)
                    else ejectedBy = LOC('<LOC UI_Disco0006>Ejected by') .. ': ' .. tostring(v) end
                end
                r.ejectedBy:SetText(ejectedBy)
                local d = decisions[i]
                if c.connected and not c['local'] then
                    r.button:Show()
                    r.enabled = d.unlocked
                    r.button:SetSolidColor(d.unlocked and 'ff6a3a30' or 'ff2c3a48')
                    r.label:SetText(d.unlocked and LOC("<LOC UI_Disco0005>Eject From Game") or ("Eject in " .. d.wait .. " s"))
                else
                    r.button:Hide()
                    r.enabled = false
                end
            end
        end
    end

    function Update()
        if SC64Vanilla() then return SC64OriginalUpdate() end
        local clients = Clients()
        local needDialog = false
        local stillin = {}
        for index, client in clients do
            if client.connected then table.insert(stillin, index) end
        end
        for index, client in clients do
            if client.quiet > 5000 then needDialog = true end
            if client.connected then
                if not table.equal(client.ejectedBy, {}) then needDialog = true end
            else
                if not table.equal(table.sorted(client.ejectedBy), stillin) then needDialog = true end
            end
        end
        -- (the automatic ejects: a client that answers again is forgotten, to be voted for anew should it go quiet again)
        local observer = State.observer
        if observer == nil then observer = IsObserver() end
        local decisions = Decide(clients, Delay(), observer)
        for i, c in clients do
            if not c.connected or c.quiet <= QuietBeforeWindow * 1000 then State.voted = State.voted or {}; State.voted[i] = nil end
        end
        State.voted = State.voted or {}
        for i, d in decisions do
            if d.auto and not State.voted[i] then
                State.voted[i] = true
                Eject(i)
                LOG("Reforged connectivity: this game votes to eject " .. tostring(clients[i].name) .. ", quiet for " .. math.floor(clients[i].quiet / 1000) .. " s")
            end
        end
        if needDialog then
            if not State.panel or IsDestroyed(State.panel) or State.rowCount ~= table.getn(clients) then
                Panel(clients)
                State.rowCount = table.getn(clients)
            end
            Fill(clients, decisions)
        elseif State.panel then
            DestroyDialog()
            State.rowCount = nil
        end
    end
end
