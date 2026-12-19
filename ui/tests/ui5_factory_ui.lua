-- ui5 (2026-12-19, PR-131) a factory's build menu: the tab that opens and the place of the upgrade buttons. Run as the game of
-- tools/reforged_tests.ps1 (cheats on, TestSpawn). Reforged: the units come first, the factory upgrades after them (after a gap), and a
-- T1 factory with a T2 factory present opens on the T1 tab, not on the T2 tab that holds only the support factory's upgrade.
-- Vanilla: the original's order (the upgrade first) and its tabs.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(4)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local C = import('/lua/ui/game/construction.lua')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local function pick(id)
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local found
        for _, u in GetSelectedUnits() or {} do
            if u:GetBlueprint().BlueprintId == id and not found then found = u end
        end
        SelectUnits(nil)
        return found
    end
    local function grid()
        local out = {}
        for _, it in (C.controls.choices and C.controls.choices.Items) or {} do
            local d = it.Data
            if d and it:IsHidden() == false then table.insert(out, d.type == 'spacer' and '|' or tostring(d.id)) end
        end
        return table.concat(out, ' ')
    end
    local function look(u, label)
        SelectUnits({ u })
        WaitSeconds(1.5)
        local id, list = C.ReforgedShownTab()
        local g = grid()
        LOG('TEST note: ' .. label .. ': tab ' .. tostring(id) .. ', grid ' .. g)
        return id, g
    end
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb0101', army = 1, x = home[1] + 14, z = home[3] + 14, count = 1 } }, false)
    WaitSeconds(3)
    local f1 = pick('ueb0101')
    check('the T1 land factory exists', f1 ~= nil, true)
    if not f1 then LOG("TEST done: " .. failed .. " failed") ExitApplication() return end
    local id, g = look(f1, 'T1 factory alone')
    check('alone: opens on the T1 tab', id, 't1')
    local first = string.sub(g, 1, 7)
    if vanilla then
        check('Vanilla: the upgrade (ueb0201) is first, as the original lists it', first, 'ueb0201')
    else
        check('Reforged: the upgrade (ueb0201) is after the units, not first', first ~= 'ueb0201' and string.find(g, '| ueb0201$') ~= nil, true)
    end
    -- a T2 factory present
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb0201', army = 1, x = home[1] + 26, z = home[3] + 14, count = 1 } }, false)
    WaitSeconds(3)
    SelectUnits(nil)
    WaitSeconds(0.5)
    f1 = pick('ueb0101')
    id, g = look(f1, 'T1 factory, T2 factory present')
    check('T2 present: opens on the T1 tab', id, 't1')
    if not vanilla then
        check('Reforged: the support factory upgrade (ueb0211) is listed on the T2 tab', C.ReforgedBuildMenuIds()['ueb0211'], true)
        check('Reforged: the units come before the upgrade on the T1 tab', string.find(g, '| ueb0201$') ~= nil, true)
        -- the player's own tab choice is kept
        for _, tab in C.controls.tabs do
            if tab.ID == 't2' and not tab:IsDisabled() then tab:SetCheck(true) end
        end
        WaitSeconds(0.5)
        local shown, list = C.ReforgedShownTab()
        check('Reforged: the T2 tab can still be opened by hand', shown, 't2')
        check('Reforged: the T2 tab holds the support factory', list[1], 'ueb0211')
    end
    -- the T2 factory: its T2 units come before its upgrade, the tab is T2
    SelectUnits(nil)
    WaitSeconds(0.5)
    local f2 = pick('ueb0201')
    id, g = look(f2, 'T2 factory')
    check('the T2 factory opens on the T2 tab', id, 't2')
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
