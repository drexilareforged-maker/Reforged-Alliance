-- (TODO 351, a player's wish of 2027-01-01) A right click on the economy panel's Upgrade T1 / Upgrade T2: the extractors of that tier upgrade by themselves, nearest first, while
-- the economy carries it, until the next right click. Run like extractor_upgrade.lua (-Callbacks; the player against the easy AI on Seton's Clutch), in a Reforged and a Vanilla game.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function ours(category)
    local before = GetSelectedUnits()
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(before)
    return list
end
local function spawn(bp, x, z) SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = x, z = z, count = 1 } }, false) end
local function economy(massIncome, energyIncome, massStored, energyStored)
    return function()
        return { income = { MASS = massIncome / 10, ENERGY = energyIncome / 10 }, lastUseRequested = { MASS = 0, ENERGY = 0 }, lastUseActual = { MASS = 0, ENERGY = 0 },
            stored = { MASS = massStored or 0, ENERGY = energyStored or 0 }, maxStorage = { MASS = 1000, ENERGY = 5000 } }
    end
end
local function busy(list) local n = 0 for _, u in list do if not u:IsDead() and not u:IsIdle() then n = n + 1 end end return n end
ForkThread(function()
    WaitSeconds(5)
    local hud = import('/moho64ui/reforged/hud.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local cdr = GetArmyAvatars()[1]
    local up1, up2 = hud.EconomyButtons()
    local p = cdr:GetPosition()
    for _, d in { { 40, 10 }, { -16, 0 }, { 0, -36 }, { 20, 0 }, { -28, 0 } } do spawn('ueb1103', p[1] + d[1], p[3] + d[2]) end
    spawn('ueb1202', p[1] - 12, p[3] + 20)
    local Real = _G.GetEconomyTotals
    _G.GetEconomyTotals = economy(0, 0)
    WaitSeconds(4)
    local t1 = hud.ExtractorOrder(ours('MASSEXTRACTION STRUCTURE TECH1'))
    local t2 = ours('MASSEXTRACTION STRUCTURE TECH2')
    check("five tech 1 extractors and a tech 2 one", table.getn(t1) * 10 + table.getn(t2), 51)
    local function press(b, which)
        local x, y = (b.Left() + b.Right()) / 2, (b.Top() + b.Bottom()) / 2
        moho64ui_MouseMove(x, y); WaitSeconds(0.1)
        moho64ui_MouseButton(which, true, x, y); WaitSeconds(0.05)
        moho64ui_MouseButton(which, false, x, y); WaitSeconds(0.1)
    end
    if vanilla then
        LOG("TEST note: the panel " .. tostring(hud.EconomyPanel()) .. ", its button " .. tostring(up1) .. ", gone " .. tostring(up1 and IsDestroyed(up1)))
        if not up1 or IsDestroyed(up1) then  -- (a Vanilla game has no such panel)
            hud.SetAutoUpgrades(1, true)
            check("Vanilla: no panel, and none upgrades by itself", hud.AutoUpgrades(1), false)
            LOG("TEST done: " .. failed .. " failed")
            ExitApplication()
            return
        end
        _G.GetEconomyTotals = economy(1000, 10000)
        press(up1, 'Right')
        check("Vanilla: a right click is a click, as before", hud.AutoUpgrades(1), false)
        WaitSeconds(7)
        check("Vanilla: one upgrades and no more", busy(t1), 1)
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end
    local before = up1.label:GetText()
    press(up1, 'Right')
    check("a right click: on", hud.AutoUpgrades(1), true)
    check("the button says so", up1.label:GetText() ~= before, true)
    LOG("TEST note: " .. before .. " > " .. up1.label:GetText() .. " | " .. hud.State.notices[table.getn(hud.State.notices)])
    press(up2, 'Right')
    WaitSeconds(5)
    check("nothing to spare: none starts", busy(t1) + busy(t2), 0)
    _G.GetEconomyTotals = economy(0, 10000, 1000)   -- (1,000 stored less a fifth of the storage: 8.9 a second over 90 s, one takes 10)
    WaitSeconds(5)
    check("a fifth of the storage stays", busy(t1) + busy(t2), 0)
    -- the player aims a building all the while, with the commander selected
    SelectUnits({ cdr })
    WaitSeconds(0.5)
    import('/lua/ui/game/commandmode.lua').StartCommandMode('build', { name = 'ueb0101' })
    WaitSeconds(0.5)
    local aimed = import('/lua/ui/game/commandmode.lua').GetCommandMode()
    check("a building is aimed", aimed[2] and aimed[2].name, 'ueb0101')
    _G.GetEconomyTotals = economy(1000, 10000)
    WaitSeconds(3)
    check("the nearest starts first", busy({ t1[1] }) * 10 + busy({ t1[5] }), 10)
    check("the tech 2 one waits while tech 1 ones do", busy(t2), 0)
    WaitSeconds(12)
    check("one after the other, all five", busy(t1), 5)
    check("then the tech 2 one", busy(t2), 1)
    check("what was selected still is", table.getn(GetSelectedUnits() or {}) == 1 and GetSelectedUnits()[1] == cdr, true)
    local mode = import('/lua/ui/game/commandmode.lua').GetCommandMode()
    check("and the building is still aimed", mode[2] and mode[2].name, 'ueb0101')
    import('/lua/ui/game/commandmode.lua').EndCommandMode(true)
    -- the player stops one
    SelectUnits({ t1[2] })
    IssueCommand("UNITCOMMAND_Stop")
    SelectUnits({ cdr })
    WaitSeconds(9)
    check("one the player stopped is not started again", t1[2]:IsIdle(), true)
    press(up1, 'Right')
    check("a right click again: off", hud.AutoUpgrades(1), false)
    check("the button as before", up1.label:GetText(), before)
    press(up1, 'Right')
    WaitSeconds(5)
    check("on once more: that one goes too", t1[2]:IsIdle(), false)
    press(up1, 'Right')
    spawn('ueb1103', p[1] + 30, p[3] + 30)
    WaitSeconds(6)
    check("off: a new one stays idle", busy(ours('MASSEXTRACTION STRUCTURE TECH1')), 5)
    _G.GetEconomyTotals = Real
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
