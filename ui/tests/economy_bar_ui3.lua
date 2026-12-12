-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-061) The economy bar in a Reforged game: the reclaim column (a second's worth
-- of the last beat's reclaim, and all reclaimed this game), income with reclaim left out, income and spending always
-- shown, mass waste warned of, the rate flashing while mass is full and rising. Our hook of /lua/ui/game/economy.lua.
-- Run by work/ui3/checks/run_test_ui3.ps1 -Test economy_bar_ui3.lua -Callbacks: Seton's Clutch, the player and an
-- easy AI; cheats on; the test callback TestSpawn makes wrecks (tanks killed at once), the commander reclaims them
-- (our area reclaim). With -Options 'ReforgedMode=vanilla': the original's bar, no reclaim column.
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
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
    WaitSeconds(4)
    local econ = import('/lua/ui/game/economy.lua')
    local mass = econ.GUI.mass
    local options = (SessionGetScenarioInfo() or {}).Options or {}
    if options.ReforgedMode == 'vanilla' then
        check("Vanilla: no reclaim column", mass.sc64Reclaim, nil)
        check("Vanilla: the original's figures", econ.SC64Economy.rate.MASS, nil)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("the reclaim column is made", mass.sc64Reclaim ~= nil and mass.sc64ReclaimTotal ~= nil, true)
    local r = econ.SC64Economy.rate.MASS
    check("the bar's mass figures kept", r ~= nil, true)
    if not r then LOG("TEST done: " .. failed .. " failed") return end
    check("nothing reclaimed yet", mass.sc64ReclaimTotal:GetText(), '0')
    check("income shown is the figure without reclaim", mass.income:GetText(), string.format('+%d', math.ceil(r.income)))
    check("income and spending shown", not mass.income:IsHidden() and not mass.expense:IsHidden(), true)

    -- a click on the income does not hide it any more (a beat later)
    mass.hideTarget.HandleEvent(mass.hideTarget, { Type = 'ButtonPress', Modifiers = { Left = true } })
    WaitSeconds(0.3)
    check("after a click income and spending still shown", not mass.income:IsHidden() and not mass.expense:IsHidden(), true)
    mass.hideTarget.HandleEvent(mass.hideTarget, { Type = 'ButtonPress', Modifiers = { Left = true } })

    -- the start: storage full, income over spending: the waste warning (with Economy Warnings on, the original's default)
    local Prefs = import('/lua/user/prefs.lua')
    LOG("TEST note: econ_warnings " .. tostring(Prefs.GetOption('econ_warnings')) .. ", mass stored " .. tostring(GetEconomyTotals().stored.MASS) .. " of " .. tostring(GetEconomyTotals().maxStorage.MASS))
    local e0 = GetEconomyTotals()
    local fill = e0.maxStorage.MASS > 0 and e0.stored.MASS / e0.maxStorage.MASS or 0
    local r0 = econ.SC64Economy.rate.MASS
    if Prefs.GetOption('econ_warnings') and fill > 0.8 and r0.spent < r0.income + r0.reclaim then
        check("mass storage over 4/5 full and income over spending: warned", econ.SC64Economy.warning.MASS ~= 'hide', true)
    end
    if fill >= 0.999 and r0.rate > 0 then
        check("the rate flashes while mass is full and rising", econ.SC64Economy.flash.MASS or econ.SC64Economy.flashSame.MASS > 100, true)
    end

    -- wrecks beside the commander, reclaimed by it
    local cdr = GetArmyAvatars()[1]
    local p = cdr:GetPosition()
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0303', army = 2, x = p[1] + 6, z = p[3] + 6, count = 4, kill = true } })
    WaitSeconds(2)
    SelectUnits({ cdr })
    local x0, z0, x1, z1 = p[1] - 2, p[3] - 2, p[1] + 22, p[3] + 22
    SimCallback({ Func = 'RemasterReclaimArea', Args = { Corners = { { x0, z0 }, { x1, z0 }, { x1, z1 }, { x0, z1 } }, Clear = true } }, true)
    SelectUnits(nil)
    -- spend mass meanwhile so that storage has room (an engineer's worth of building is not needed: the reclaim
    -- still counts in the column when storage is full)
    local seenRate, seenIncomeJump = 0, false
    local waited = 0
    while waited < 60 do
        WaitSeconds(0.5)
        waited = waited + 0.5
        local now = econ.SC64Economy.rate.MASS
        if now.reclaim > seenRate then seenRate = now.reclaim end
        if now.total > 300 then break end
    end
    local now = econ.SC64Economy.rate.MASS
    LOG(string.format("TEST note: after %.1f s reclaimed %.0f mass, the highest reclaim figure +%.0f, income without it %.1f", waited, now.total, seenRate, now.income))
    check("reclaim shows in its column while reclaiming", seenRate > 0, true)
    check("the total reclaimed grows", now.total > 100, true)
    local shownTotal = tonumber(mass.sc64ReclaimTotal:GetText()) or -1
    check("the column's total is the army's (within a beat's reclaim)", math.abs(shownTotal - GetEconomyTotals().reclaimed.MASS) < 40, true)
    check("income without reclaim stays the commander's own (under 20)", now.income < 20, true)
    LOG("TEST done: " .. failed .. " failed")
end)
