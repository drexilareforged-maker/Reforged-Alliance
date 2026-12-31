-- [cheats] TODO 300: the cheats of an online battle, used by both players (ONLINE_EXTRA of online_direct.lua).
-- CHEATS_WANT = 'true' | 'false': what the battle's setup must say; with 'false' every cheat must do nothing.
function ONLINE_EXTRA(WaitFor, check)
    local want = rawget(_G, 'CHEATS_WANT') or 'true'
    local on = want == 'true'
    local me, host = GetFocusArmy(), ONLINE_ROLE == 'host'
    local base = host and 60 or 240
    local function At(t) check('tick ' .. t .. ' comes', WaitFor(function() return GameTick() >= t end, 120), true) end
    local function Own(cat) UISelectionByCategory(cat, false, false, false, false) local u = GetSelectedUnits() or {} SelectUnits(nil) return u end
    local function Count(cat, bp) local n = 0 for _, u in Own(cat) do if u:GetBlueprint().BlueprintId == bp then n = n + 1 end end return n end
    check('the battle\'s setup says cheats', tostring(SessionGetScenarioInfo().Options.CheatsEnabled), want)
    At(base)
    local acu = Own('COMMAND')[1]
    if not acu then check('a commander', false, true) return end
    local p = acu:GetPosition()
    p = { p[1], p[2], p[3] }
    -- the resources (Ctrl-Alt-B)
    local function Mass() return GetEconomyTotals().stored.MASS end
    local m0 = Mass()
    ConExecute('DoSimCommand BlingBling')
    local rich = WaitFor(function() return Mass() > m0 + 300 end, 6) and true or false
    LOG('TEST note: mass ' .. m0 .. ' -> ' .. Mass())
    -- the create-unit command, as the window of Alt-F2 sends it: for the own army and for the other player's
    local other = host and 2 or 1
    for i, a in GetArmiesTable().armiesTable do if a.human and i ~= me then other = i end end
    GetCamera('WorldCamera'):SnapTo(p, { 0, 1.2, 0 }, 120)
    WaitFrames(5)
    local f = GetFrame(0)
    local x, y = f:Width() / 2 + 60, f:Height() / 2 + 60
    LOG('TEST note: army ' .. me .. ', the other ' .. other .. ', the window ' .. f:Width() .. ' x ' .. f:Height())
    local mine = host and 'uel0201' or 'url0107'
    ConExecute(string.format('CreateUnit %s %d %d %d', mine, me - 1, x, y))
    ConExecute(string.format('CreateUnit %s %d %d %d', mine, other - 1, x + 40, y))
    local got = WaitFor(function() return Count('MOBILE', mine) >= 1 end, 6) and true or false
    check('a unit made for the own army', got, on)
    check('the resources', rich, on)
    -- the other player's army, as the original allows it: seen from there (the window's own SetFocusArmy), then its unit ordered. At
    -- once: it stands beside this army's commander, an enemy, who shoots it
    if on then
        SetFocusArmy(other)
        WaitFor(function() return GetFocusArmy() == other end, 3)
        local u
        WaitFor(function() for _, v in Own('MOBILE') do if v:GetBlueprint().BlueprintId == mine then u = v end end return u end, 4)
        check('a unit made for the other player\'s army', u ~= nil, true)
        if u then
            local a = u:GetPosition() a = { a[1], a[2], a[3] }
            SelectUnits({ u })
            moho64ui_MouseMove(f:Width() / 2 + 250, f:Height() / 2 - 200)
            WaitFrames(5)
            ConExecute('TeleportSelectedUnits')
            check('the other player\'s unit takes this player\'s order', WaitFor(function() if u:IsDead() then return false end local q = u:GetPosition() return math.abs(a[1] - q[1]) + math.abs(a[3] - q[3]) > 8 end, 1.5) and true or false, true)
            SelectUnits(nil)
        end
        SetFocusArmy(me)
        WaitFor(function() return GetFocusArmy() == me end, 3)
    end
    -- teleport (Alt-T)
    if got then
        for _, u in Own('MOBILE') do if u:GetBlueprint().BlueprintId == mine then
            local a = u:GetPosition() a = { a[1], a[2], a[3] }
            SelectUnits({ u })
            moho64ui_MouseMove(f:Width() / 2 - 200, f:Height() / 2 - 150)
            WaitFrames(5)
            ConExecute('TeleportSelectedUnits')
            local far = WaitFor(function() local b = u:GetPosition() return math.abs(a[1] - b[1]) + math.abs(a[3] - b[3]) > 8 end, 1.5) and true or false
            SelectUnits(nil)
            check('teleported at once', far, true)
        end end
    end
    -- instant build: a factory made, its first unit there within two seconds of the game (a scout takes several)
    if on and host then ConExecute('DoSimCommand ai_InstaBuild') end
    At(base + 100)
    if on then
        ConExecute(string.format('CreateUnit %s %d %d %d', 'ueb0101', me - 1, f:Width() / 2 - 160, f:Height() / 2 + 200))
        WaitFor(function() return Count('FACTORY', 'ueb0101') >= 1 end, 6)
        local fac = Own('FACTORY')[1]
        check('a factory made', fac ~= nil, true)
        if fac then
            SelectUnits({ fac })
            local t0 = GameTick()
            IssueBlueprintCommand('UNITCOMMAND_BuildFactory', 'uel0101', 1)
            SelectUnits(nil)
            local ok = WaitFor(function() return Count('MOBILE', 'uel0101') >= 1 end, 8) and true or false
            LOG('TEST note: the factory\'s scout after ' .. (GameTick() - t0) .. ' ticks')
            check('built instantly', ok and GameTick() - t0 < 30, true)
        end
    end
    At(580)
end
