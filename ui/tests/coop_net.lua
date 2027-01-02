-- [coop] (TODO 265) Two (or more) games of one network battle in a mission of the campaign, played together. In front of this
-- file: ONLINE_ROLE host | join | rejoin, ONLINE_RUN_TO, COOP_WAY 'shared' | 'on', COOP_STEPS '<tick>:<what>,...' ; joined after it: online_direct.lua's
-- front end. What both see is written as "EV <tick> ..." and compared by the runner.
-- (TODO 340) COOP_WAY 'on', an army for each: COOP_FACTIONS = {1, 2, 3} the players' factions in the lobby's order; the steps limit, count,
-- give, kill, lost (coop_net_sim.lua has the simulation's side of them).
if rawget(_G, 'COOP_FACTIONS') and ONLINE_ROLE == 'host' and not (GetArmiesTable and GetArmiesTable()) then
    local Setup = import('/moho64ui/reforged/coop_setup.lua')
    local before = Setup.MissionSetup
    Setup.MissionSetup = function(config)
        local slots = {}
        for slot, p in config.PlayerOptions do if p.Human then table.insert(slots, slot) end end
        table.sort(slots)
        for i, slot in slots do config.PlayerOptions[slot].Faction = COOP_FACTIONS[i] end
        return before(config)
    end
end
if GetArmiesTable and GetArmiesTable() then
    local ROLE, RUN_TO = ONLINE_ROLE, ONLINE_RUN_TO
    local WAY = rawget(_G, 'COOP_WAY') or 'shared'
    local FACTION = rawget(_G, 'COOP_FACTION') or 'uef'
    local failed = 0
    local function check(what, got, want)
        if got == want then LOG('TEST ok   ' .. ROLE .. ': ' .. what)
        else failed = failed + 1 LOG('TEST FAIL ' .. ROLE .. ': ' .. what .. ': got ' .. tostring(got) .. ', want ' .. tostring(want)) end
    end
    local function Wall() return moho64ui_WallSeconds() end
    local function WaitFor(cond, seconds)
        local stop = Wall() + seconds
        while not cond() and Wall() < stop do WaitFrames(1) end
        return cond() and true or false
    end
    local function Done()
        LOG('TEST done: ' .. failed .. ' failed (' .. ROLE .. ' at tick ' .. GameTick() .. ')')
        ExitApplication()
    end
    ForkThread(function()
        WaitFor(function() return false end, rawget(_G, 'ONLINE_HANG_SECONDS') or 600)
        LOG('TEST FAIL the run took too long')
        Done()
    end)
    local UIUtil = import('/lua/ui/uiutil.lua')
    local makeButton, factionButton = UIUtil.CreateButton, nil
    UIUtil.CreateButton = function(parent, up, a, b, c, d, e, f)
        local button = makeButton(parent, up, a, b, c, d, e, f)
        if type(up) == 'string' and string.find(up, 'logo-' .. FACTION .. '_btn_up', 1, true) then factionButton = button end
        return button
    end
    local dialog = nil
    local showInfo = UIUtil.ShowInfoDialog
    UIUtil.ShowInfoDialog = function(parent, text, button, call, x)
        LOG('TEST note: ' .. ROLE .. ' a window: ' .. tostring(LOC(text)))
        dialog = call
        return showInfo(parent, text, button, call, x)
    end
    -- what the mission tells the interface
    local nis, opOver, ends = nil, nil, 0
    do
        local before = OnSync
        function OnSync()
            local S, t = Sync, GameTick()
            if S.PlayMFDMovie then LOG('EV ' .. t .. ' dialogue ' .. tostring(S.PlayMFDMovie[1])) end
            if S.NISMode then nis = S.NISMode LOG('EV ' .. t .. ' cinematic ' .. tostring(S.NISMode)) end
            for _, r in S.CameraRequests or {} do LOG('EV ' .. t .. ' camera ' .. tostring(r.Type or r.Exec) .. ' ' .. tostring(r.Time)) end
            for k, o in S.ObjectivesTable or {} do LOG('EV ' .. t .. ' objective ' .. tostring(k) .. ' ' .. tostring(LOC(o.title))) end
            for _, u in S.ObjectivesUpdateTable or {} do
                if type(u) == 'table' and u.updateField then LOG('EV ' .. t .. ' objective ' .. tostring(u.tag) .. ' ' .. tostring(u.updateField) .. ' ' .. tostring(type(u.updateData) == 'table' and 'table' or u.updateData)) end
            end
            if S.PlayableRect then LOG('EV ' .. t .. ' map area') end
            if S.RequestPlayerFaction then LOG('EV ' .. t .. ' faction asked') end
            if S.ReforgedCoopLeader then LOG('EV ' .. t .. ' leader ' .. S.ReforgedCoopLeader) end
            if S.OperationComplete then ends = ends + 1 opOver = S.OperationComplete LOG('EV ' .. t .. ' operation ends ' .. tostring(S.OperationComplete.success)) end
            before()
        end
    end
    -- (where this player's camera stands while a cinematic plays)
    ForkThread(function()
        local last = 0
        while true do
            if nis == 'on' and GameTick() >= last + 40 then
                last = GameTick()
                local s = GetCamera('WorldCamera'):SaveSettings()
                LOG(string.format('CAM %s tick %d at %.0f, %.0f zoom %.0f', ROLE, last, s.Focus[1], s.Focus[3], s.Zoom))
            end
            WaitFrames(1)
        end
    end)
    local function Units(cat) UISelectionByCategory(cat, false, false, false, false) WaitFrames(2) local u = GetSelectedUnits() or {} return u end
    -- (COOP_SKIP = 'all': Esc in every cinematic, by everybody or by 'host' / 'join' alone)
    if rawget(_G, 'COOP_SKIP') then ForkThread(function()
        while true do
            if nis == 'on' and not opOver and (COOP_SKIP == 'all' or COOP_SKIP == ROLE) and not import('/moho64ui/reforged/skipnis.lua').IsSkipping() then
                moho64ui_Key(27, '', 'down') moho64ui_Key(27, '', 'up')
            end
            WaitFor(function() return false end, rawget(_G, 'COOP_SKIP_EVERY') or 2)
        end
    end) end
    -- a move by the interface's own order, seen in the unit's way
    local function Go(what, cat, pick, dx, dz)
        local u = Units(cat)[pick]
        check('has ' .. what .. ' to command', u ~= nil, true)
        if not u then return end
        SelectUnits({u})
        WaitFrames(2)
        SimCallback({Func = 'CoopWho', Args = {id = u:GetEntityId()}})
        local p = u:GetPosition()
        p = {p[1], p[2], p[3]}
        SimCallback({Func = 'ReforgedAttackMove', Args = {Location = {p[1] + dx, p[2], p[3] + dz}, Clear = true}}, true)
        local far, told = 0, 0
        WaitFor(function()
            if u:IsDead() then return true end
            local q = u:GetPosition()
            -- (as far as it went in the direction asked for: the other player may have sent it another way before)
            far = ((q[1] - p[1]) * dx + (q[3] - p[3]) * dz) / math.sqrt(dx * dx + dz * dz)
            if GameTick() >= told + 10 then
                told = GameTick()
                LOG(string.format('WAY %s tick %d at %.1f, %.1f far %.1f idle %s', ROLE, told, q[1], q[3], far, tostring(u:IsIdle())))
            end
            return far > 4
        end, 90)  -- (an attack move stops to fight on its way: mission 2 took 20 to 40 seconds)
        check(what .. ' goes where this player sends it', far > 4, true)
        SelectUnits(nil)
    end
    local steps = {
        look = function(tag) if ROLE == 'host' then SimCallback({Func = 'CoopLook', Args = {tag = tag}}) end end,
        protect = function() if ROLE == 'host' then SimCallback({Func = 'CoopProtect', Args = {}}) end end,
        fulfil = function() if ROLE == 'host' then SimCallback({Func = 'CoopFulfil', Args = {}}) end end,
        expect = function() if ROLE == 'host' then SimCallback({Func = 'CoopExpect', Args = {}}) end end,
        win = function() if ROLE == 'host' then SimCallback({Func = 'CoopEnd', Args = {success = true}}) end end,
        host = function() if ROLE == 'host' then Go("the commander", 'COMMAND', 1, 14, 0) end end,
        join = function() if ROLE == 'join' or ROLE == 'rejoin' then
            if WAY == 'shared' then Go("the same commander", 'COMMAND', 1, -14, 0) else Go("their own commander", 'COMMAND', 1, 14, 0) end end end,
        other = function() if ROLE ~= 'host' then Go("another unit", 'MOBILE * LAND', 2, 10, 6) end end,
        pause = function()
            if ROLE ~= 'host' then SessionRequestPause()
                check('the game stands', WaitFor(function() return SessionIsPaused() end, 10), true)
            else
                check('the game stands for the other too', WaitFor(function() return SessionIsPaused() end, 20), true)
                WaitFor(function() return false end, 11)  -- (who did not pause may end it after ten seconds: pauserules.lua)
                SessionResume()
                check('and goes on when the other asks', WaitFor(function() return not SessionIsPaused() end, 10), true)
            end
        end,
        save = function() if ROLE == 'host' then
            local file = GetSpecialFilePath(import('/lua/user/prefs.lua').GetCurrentProfile().Name, 'coop test', 'SaveGame')
            local saved, why = nil, nil
            InternalSaveGame(file, 'coop test', function(worked, err) saved, why = worked, err end)
            check('the mission is saved', WaitFor(function() return saved ~= nil end, 15) and saved, true)
            LOG('TEST note: saved as ' .. tostring(file) .. ' ' .. tostring(why))
        end end,
        leave = function() if ROLE == (rawget(_G, 'COOP_LEAVER') or 'join') then
            LOG('TEST note: ' .. ROLE .. ' leaves at tick ' .. GameTick())
            LOG('TEST done: ' .. failed .. ' failed (left)')
            SessionEndGame() WaitFor(function() return false end, 0.2) ExitApplication()
        end end,
        -- (the partner's order given by the leading player instead: the same way, for comparison)
        back = function() if ROLE == 'host' then Go("the same commander again", 'COMMAND', 1, -14, 0) end end,
        third = function() if ROLE == 'join3' then Go("the same commander", 'COMMAND', 1, 14, 0) end end,
        fourth = function() if ROLE == 'join4' then Go("the same commander", 'COMMAND', 1, 0, -14) end end,
        shot = function(tag) moho64ui_CaptureForTests('D:/sc64-build/r110/list/coop/pics/' .. tag .. '-' .. ROLE .. '.png') end,
        status = function() LOG('TEST note: ' .. ROLE .. ' reads: ' .. tostring(import('/moho64ui/reforged/coop_ui.lua').StatusText())) end,
        -- the mission played to its end by the simulation's side (coop_net_sim.lua CoopAuto)
        auto = function()
            if ROLE == 'host' then SimCallback({Func = 'CoopAuto', Args = {}}) end
            local stop = Wall() + (rawget(_G, 'COOP_AUTO_SECONDS') or 1500)
            while not opOver and Wall() < stop do
                if ROLE == 'host' and nis ~= 'on' and GetGameSpeed() < 10 then SetGameSpeed(10) end
                if dialog then local d = dialog dialog = nil pcall(d) end
                WaitFor(function() return opOver end, 1)
            end
            check('the operation comes to its end', opOver and true or false, true)
            LOG('TEST note: ' .. ROLE .. ' the end: success ' .. tostring(opOver and opOver.success) .. ' at tick ' .. GameTick())
            WaitFor(function() return false end, 5)
        end,
        -- (TODO 340) every player's army has the unit limit COOP_UNITS
        limit = function() if ROLE == 'host' then SimCallback({Func = 'CoopLimit', Args = {units = rawget(_G, 'COOP_UNITS') or 500}}) end end,
        -- what the operation counts of the player it counts of all
        count = function() if ROLE == 'host' then SimCallback({Func = 'CoopCount', Args = {}}) end end,
        -- the host hands a unit to the partner by the interface's own gift
        give = function()
            if ROLE == 'host' then
                SimCallback({Func = 'CoopGift', Args = {}})
                WaitFor(function() return Units('TECH1 * LAND * MOBILE')[1] end, 20)
                local u = Units('TECH1 * LAND * MOBILE')[1]
                check('the host has a unit to give', u ~= nil, true)
                if not u then return end
                SelectUnits({u})
                WaitFrames(2)
                local to = nil
                for i, a in GetArmiesTable().armiesTable do if a.human and i ~= GetFocusArmy() and not to then to = i end end
                check('there is a partner to give it to', to ~= nil, true)
                SimCallback({Func = 'GiveUnitsToPlayer', Args = {From = GetFocusArmy(), To = to}}, true)
                SelectUnits(nil)
            elseif ROLE == 'join' then
                check('the partner has the unit given', WaitFor(function() return Units('TECH1 * LAND * MOBILE')[1] end, 40), true)
                SelectUnits(nil)
            end
        end,
        -- the partner's commander dies by damage; the operation is lost for everybody, once
        kill = function() if ROLE == 'host' then SimCallback({Func = 'CoopKill', Args = {}}) end end,
        lost = function()
            check('the operation ends', WaitFor(function() return opOver end, 120), true)
            check('and is lost', opOver and opOver.success, false)
            WaitFor(function() return false end, 8)
            check('once', ends, 1)
        end,
        fast = function() if ROLE == 'host' then SetGameSpeed(8) end end,
        slow = function() if ROLE == 'host' then SetGameSpeed(0) end end,
    }
    ForkThread(function()
        local ui = import('/moho64ui/reforged/coop_ui.lua')
        LOG('TEST note: ' .. ROLE .. ' in the mission: army ' .. tostring(GetFocusArmy()) .. ', source ' .. tostring(SessionGetLocalCommandSource()) .. ', players '
            .. table.getn(GetSessionClients() or {}) .. ', way ' .. WAY .. ', mods ' .. table.getn(SessionGetScenarioInfo() and __active_mods or {}))
        check('the army this player looks through', GetFocusArmy() == 1, WAY == 'shared' or ROLE == 'host')
        -- the first mission asks for the faction
        ForkThread(function()
            if WaitFor(function() return factionButton or ui.waiting end, 300) then
                if ui.waiting then
                    LOG('TEST ok   ' .. ROLE .. ' is told, not asked: ' .. tostring(ui.waiting:GetText()))
                    WaitFor(function() return factionButton end, 200)
                end
                if factionButton then
                    LOG('TEST note: ' .. ROLE .. ' is asked for the faction at tick ' .. GameTick())
                    WaitFor(function() return false end, 2)
                    if rawget(_G, 'COOP_NO_CHOICE') and ROLE == 'host' then return end
                    factionButton.OnClick(factionButton)
                end
            end
        end)
        for tick, what in string.gfind(rawget(_G, 'COOP_STEPS') or '', '(%d+):(%a+)') do
            tick = tonumber(tick)
            if not (ROLE == 'rejoin' and tick < (rawget(_G, 'COOP_FROM') or 0)) then
                check('tick ' .. tick .. ' comes for ' .. what, WaitFor(function() return GameTick() >= tick or opOver end, 900), true)
                steps[what](what .. tick)
            end
        end
        check('tick ' .. RUN_TO .. ' comes', WaitFor(function() return GameTick() >= RUN_TO or opOver end, 400), true)
        if rawget(_G, 'COOP_ENDSCREEN') then
            local score = import('/lua/ui/dialogs/score.lua')
            WaitFor(function() if dialog then local d = dialog dialog = nil d() end return score.scoreScreenActive end, 30)
            WaitFor(function() return false end, 2)
            local restart, cont = false, nil
            if score.dialog then score.dialog:ApplyFunction(function(c) if c.restartBtn then restart = true end if c.continueBtn then cont = c.continueBtn.label:GetText() end end) end
            check('the end screen has Continue and no Restart', score.dialog and cont ~= nil and not restart or false, true)
            local camp = import('/lua/user/prefs.lua').GetFromCurrentProfile('campaign')
            LOG('TEST note: ' .. ROLE .. "'s own campaign list: " .. repr(camp))
            -- (COOP_CONTINUE: the end screen's own button; the program should close, back to the launcher)
            if rawget(_G, 'COOP_CONTINUE') and score.dialog then
                local button = nil
                score.dialog:ApplyFunction(function(c) if c.continueBtn then button = c.continueBtn end end)
                LOG('TEST done: ' .. failed .. ' failed (' .. ROLE .. ' presses Continue)')
                button.OnClick(button)
                WaitFor(function() return false end, 60)
                LOG('TEST FAIL still in the game a minute after Continue')
            end
        end
        WaitFor(function() return false end, 1)
        Done()
    end)
    return
end
