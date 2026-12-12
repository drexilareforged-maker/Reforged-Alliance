-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-062) The mass fabricator panel (/moho64ui/reforged/fabpanel.lua, figures from our fixes'
-- simInit.lua). Run by work/ui3/checks/run_ui3_test.sh with the sim helper fab_panel_sim.lua (Seton's Clutch, three armies:
-- the player, an ally, an enemy): no panel before a fabricator; three tech 2 fabricators of the player's: the panel shows 3 on,
-- 0 off, the energy they would all draw and mass made; two switched off: 1 on, 2 off, the need unchanged; the arrow slides
-- it away and back; a drag moves it and the profile keeps the place; the Options row and the key action turn it off and on;
-- the figures carry the player's and the ally's army but not the enemy's; the last fabricator killed: no panel. With
-- ReforgedMode = 'vanilla': no panel, no figures, no key action.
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
local function done()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end
local function has(list, x)
    for _, v in list or {} do if v == x then return true end end
    return false
end

ForkThread(function()
    WaitSeconds(5)
    local Prefs = import('/lua/user/prefs.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local cdr = GetArmyAvatars()[1]
    if not cdr then
        check("a commander", false, true)
        done()
        return
    end
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local p = cdr:GetPosition()
    local army = GetFocusArmy()
    local f = import('/moho64ui/reforged/fabpanel.lua')
    local KA = import('/lua/keymap/keymapper.lua').GetKeyActions()
    local RAW = import('/lua/keymap/keyactions.lua').keyActions
    if vanilla then
        SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb1104', army = army, x = p[1] + 20, z = p[3] + 10, count = 2 } }, false)
        WaitSeconds(3)
        check("Vanilla: no figures received", f.State.received, 0)
        check("Vanilla: no panel", f.State.created, false)
        check("Vanilla: no key action", KA['reforged_fabricator_panel'], nil)
        done()
        return
    end
    check("the key action is registered", KA['reforged_fabricator_panel'] ~= nil, true)
    check("the key action is Reforged only", RAW['reforged_fabricator_panel'] and RAW['reforged_fabricator_panel'].reforgedOnly, true)
    check("the key action has a description", import('/lua/keymap/keydescriptions.lua').keyDescriptions['reforged_fabricator_panel'] ~= nil, true)
    check("no panel before a fabricator", f.State.shown, false)
    SimCallback({ Func = 'UI3Fab', Args = { army = army, op = 'rich' } }, false)
    local def = __blueprints['ueb1104'].Economy.MaintenanceConsumptionPerSecondEnergy
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb1104', army = army, x = p[1] + 20, z = p[3] + 10, count = 3 } }, false)
    -- the enemy's too: its figures must not come
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'ueb1104', army = 3, x = p[1] + 60, z = p[3] + 10, count = 2 } }, false)
    WaitSeconds(4)
    local c = f.State.figures or {}
    check("3 fabricators: panel shown", f.State.shown, true)
    check("3 fabricators: 3 on", c.on, 3)
    check("3 fabricators: 0 off", c.off, 0)
    check("the energy they would all draw is their blueprints'", c.need, 3 * def)
    check("what they draw now is no more than that", (c.use or 0) <= (c.need or 0) + 0.01, true)
    check("the mass made is not negative", (c.mass or -1) >= 0, true)
    LOG("TEST note: figures on " .. tostring(c.on) .. " off " .. tostring(c.off) .. " need " .. tostring(c.need) .. " use " .. tostring(c.use) .. " mass " .. tostring(c.mass))
    check("the text says so", string.find(f.State.text, '3 on', 1, true) ~= nil and string.find(f.State.text, '0 off', 1, true) ~= nil, true)
    check("the panel's control is shown", f.Panel() ~= nil and not f.Panel():IsHidden(), true)
    check("the figures carry the player's army", has(f.State.armies, army), true)
    check("the figures carry the ally's army", has(f.State.armies, 2), true)
    check("the figures do not carry the enemy's army", has(f.State.armies, 3), false)
    -- two switched off
    SimCallback({ Func = 'UI3Fab', Args = { army = army, op = 'off', n = 2 } }, false)
    WaitSeconds(3)
    c = f.State.figures or {}
    check("two off: 1 on", c.on, 1)
    check("two off: 2 off", c.off, 2)
    check("two off: the need is unchanged", c.need, 3 * def)
    check("two off: the text says so", string.find(f.State.text, '1 on', 1, true) ~= nil and string.find(f.State.text, '2 off', 1, true) ~= nil, true)
    -- the economy rule's pause: the toggle left on, ReforgedFabState 'off'
    SimCallback({ Func = 'UI3Fab', Args = { army = army, op = 'on', n = 3 } }, false)
    WaitSeconds(2)
    SimCallback({ Func = 'UI3Fab', Args = { army = army, op = 'fstate', state = 'off', n = 2 } }, false)
    WaitSeconds(3)
    c = f.State.figures or {}
    check("paused by the economy rule: 1 on", c.on, 1)
    check("paused by the economy rule: 2 off", c.off, 2)
    SimCallback({ Func = 'UI3Fab', Args = { army = army, op = 'fstate', state = 'on', n = 3 } }, false)
    WaitSeconds(3)
    check("all back on: 3 on", (f.State.figures or {}).on, 3)
    -- the arrow
    local panel = f.Panel()
    local top0 = panel.Top()
    f.ToggleCollapsed()
    WaitSeconds(1.5)
    check("the arrow slides the panel away", panel.Top() < top0, true)
    check("collapsed is kept in the profile", (Prefs.GetFromCurrentProfile('ReforgedFabPanel') or {}).collapsed, true)
    f.ToggleCollapsed()
    WaitSeconds(1.5)
    check("the arrow brings it back", panel.Top(), top0)
    -- a drag
    local left0 = f.State.left
    f.MoveBy(100)
    f.Keep()
    check("a drag moves it", panel.Left(), left0 + 100)
    check("the place is kept in the profile", (Prefs.GetFromCurrentProfile('ReforgedFabPanel') or {}).left, left0 + 100)
    f.MoveBy(-100000)
    check("it stays inside the screen (left edge)", panel.Left(), 0)
    f.MoveBy(100000)
    check("it stays inside the screen (right edge)", panel.Left() + panel.Width() <= GetFrame(0).Width(), true)
    f.MoveBy(left0 - panel.Left())
    -- the option and the key action
    Prefs.SetOption('reforged_fabricator_panel', 0)
    WaitSeconds(2)
    check("option off: no panel", f.State.shown, false)
    check("option off: the control is hidden", panel:IsHidden(), true)
    f.Toggle()
    WaitSeconds(0.5)
    check("the key action turns it on", f.State.shown, true)
    f.Toggle()
    check("the key action turns it off", f.State.shown, false)
    Prefs.SetOption('reforged_fabricator_panel', 1)
    WaitSeconds(2)
    check("option on: the panel is back", f.State.shown, true)
    -- the last fabricator gone
    SimCallback({ Func = 'UI3Fab', Args = { army = army, op = 'kill', n = 3 } }, false)
    WaitSeconds(4)
    check("no fabricator: no panel", f.State.shown, false)
    done()
end)
