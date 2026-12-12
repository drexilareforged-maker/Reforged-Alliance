-- [Q3-ui2] (2026-12-11) Hotbuild as the community's hotbuild has it (ui.md F-ui-017, F-ui-018, F-ui-019), keys pressed
-- as a player presses them, in the Alternative hotbuild preset (and Hotbuild's M):
--   1. the Options' rows: "Enable Cycle Preview for Hotbuild" (on) and "Cycle Reset Time (ms)" (1,100);
--   2. builders (a tech 2 engineer): X places the tech 2 extractor (the highest tier the engineer builds), X again the next (the tech 1 extractor), Alt-X
--      back to the first; the preview strip shows the family's choices with the pick lit and fades; after the reset time X starts at the extractor again; the placing cancelled starts
--      it again too; the preview off: no strip;
--   3. factories: one unit of the family queued at once (5 with Shift); several (a tech 2 land factory's X): the
--      choosing, its strip without fading, X and Alt-X pick, a left click on the map queues the pick at the factory, a
--      Shift click 5, a right click ends it (the strip gone);
--   4. buildings: the upgrade key on a tech 1 extractor starts its tech 2 upgrade; again, its tech 3 step is queued
--      behind it; nothing more after that.
-- Run by run_test58.ps1 -ThreeArmies -Callbacks (TestSpawn). Every check logs "TEST ok ..." or "TEST FAIL ..."; the
-- last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function press(key, mods)
    moho64ui_Key(key, mods or '')
    WaitSeconds(0.3)
end

ForkThread(function()
    WaitSeconds(5)
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local HB = import('/moho64ui/reforged/hotbuild.lua')
    local PV = import('/moho64ui/reforged/hbpreview.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local before = HK.Preset()
    local function placing()
        local m = CM.GetCommandMode()
        return m and m[1] == 'build' and m[2] and m[2].name or nil
    end

    -- 1. the Options' rows
    local rows = {}
    for _, item in import('/lua/options/options.lua').options.ui.items do
        if item.key then rows[item.key] = item end
    end
    check("Options: Enable Cycle Preview for Hotbuild, on at first", rows.reforged_hotbuild_preview and rows.reforged_hotbuild_preview.default, 1)
    check("Options: Cycle Reset Time (ms), 1100 at first", rows.reforged_hotbuild_cycle_ms and rows.reforged_hotbuild_cycle_ms.default, 1100)
    check("Options: its range 100 to 5000 by 100", rows.reforged_hotbuild_cycle_ms and (rows.reforged_hotbuild_cycle_ms.custom.min .. "-" .. rows.reforged_hotbuild_cycle_ms.custom.max .. "/" .. rows.reforged_hotbuild_cycle_ms.custom.inc), "100-5000/100")
    check("the reset time read: 1.1 s", HB.CycleSeconds(), 1.1)

    check("Alternative hotbuild chosen", HK.SetPreset('alternative'), true)
    WaitSeconds(0.3)
    local engine = import('/lua/keymap/keymapper.lua').GetKeyMappings(false)
    check("Alt-X: the family backwards (the engine's map runs the hotkeys)", engine['Alt-X'] and string.find(engine['Alt-X'].action or '', 'hotkeys.lua', 1, true) ~= nil, true)
    check("Alt-W stays Patrol", HK.Current(false).orders['Alt-W'], 'patrol')

    local cdr = GetArmyAvatars()[1]
    local home = cdr and cdr:GetPosition() or { 100, 0, 100 }
    local function spawn(bp, dx, dz)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = home[1] + dx, z = home[3] + dz, count = 1 } }, false)
    end
    spawn('uel0208', 8, 8)
    spawn('ueb0101', -20, 12)
    spawn('ueb0201', -20, -14)
    spawn('ueb1103', 18, -18)
    WaitSeconds(3)
    local function pick(bp)
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local out = {}
        for _, u in GetSelectedUnits() or {} do
            if string.lower(u:GetBlueprint().BlueprintId) == bp then table.insert(out, u) end
        end
        SelectUnits(out)
        WaitSeconds(0.3)
        return out
    end
    local function queueOf(u)
        local n, kinds = 0, {}
        for _, item in SetCurrentFactoryForQueueDisplay(u) or {} do
            n = n + (item.count or 0)
            kinds[item.id] = (kinds[item.id] or 0) + (item.count or 0)
        end
        return n, kinds
    end

    -- 2. builders
    local eng = pick('uel0208')
    check("a tech 2 engineer selected", table.getn(eng), 1)
    local choices = HB.Choices(HB.Family('reforged_ha_mass'), eng)
    LOG("TEST note: the mass family for a tech 2 engineer: " .. table.concat(choices, ','))
    local second = choices[2]
    check("the family: the highest tier extractor first, then the fabricator", choices[1] == 'ueb1202' and choices[table.getn(choices)] == 'ueb1104', true)
    press('x')
    check("X: an extractor", placing(), 'ueb1202')
    check("the strip: the family's choices", PV.State and table.concat(PV.State.ids, ','), table.concat(choices, ','))
    check("the strip: the first lit, fading", PV.State and (PV.State.index .. tostring(PV.State.fading)), '1true')
    press('x')
    check("X again: the next", placing(), second)
    check("the strip: the second lit", PV.State and PV.State.index, 2)
    press('x', 'Alt')
    check("Alt-X: back to the extractor", placing(), 'ueb1202')
    WaitSeconds(1.3)
    check("the strip gone after the reset time", PV.Shown(), false)
    press('x')
    check("X after the reset time: the extractor again", placing(), 'ueb1202')
    press('x')
    check("X: the next", placing(), second)
    CM.EndCommandMode(true)
    WaitSeconds(0.2)
    press('x')
    check("the placing cancelled: X starts at the extractor again", placing(), 'ueb1202')
    CM.EndCommandMode(true)
    Prefs.SetOption('reforged_hotbuild_cycle_ms', 3000)
    check("the reset time set to 3 s", HB.CycleSeconds(), 3)
    press('x')
    WaitSeconds(1.6)
    press('x')
    check("3 s: X 1.9 s later still the next", placing(), second)
    CM.EndCommandMode(true)
    Prefs.SetOption('reforged_hotbuild_cycle_ms', 1100)
    Prefs.SetOption('reforged_hotbuild_preview', 0)
    PV.Hide()
    press('x')
    check("the preview off: no strip", PV.Shown(), false)
    check("the preview off: X still places", placing(), 'ueb1202')
    CM.EndCommandMode(true)
    Prefs.SetOption('reforged_hotbuild_preview', 1)

    -- 3. factories
    local f1 = pick('ueb0101')[1]
    check("a tech 1 land factory selected", f1 ~= nil, true)
    if f1 then
        HB.State.built, HB.State.count = nil, nil
        press('x')
        check("T1 factory, X: one tank queued at once", tostring(HB.State.built) .. " x" .. tostring(HB.State.count), 'uel0201 x1')
        check("no choosing for one unit", HB.Choose.open, false)
        press('x', 'Shift')
        check("Shift-X: five", tostring(HB.State.count), '5')
        WaitSeconds(0.5)
        check("the factory's queue: 6", (queueOf(f1)), 6)
    end
    local f2 = pick('ueb0201')[1]
    check("a tech 2 land factory selected", f2 ~= nil, true)
    if f2 then
        local n0 = queueOf(f2)
        press('x')
        check("T2 factory, X: the choosing opens", HB.Choose.open, true)
        check("nothing queued yet", (queueOf(f2)), n0)
        check("its strip: the heavy tank, then the tank", PV.State and table.concat(PV.State.ids, ','), 'uel0202,uel0201')
        check("its strip does not fade", PV.State and PV.State.fading, false)
        press('x')
        check("X again: the tank picked", HB.Choose.index, 2)
        press('x', 'Alt')
        check("Alt-X: the heavy tank picked", HB.Choose.index, 1)
        WaitSeconds(1.5)
        check("the choosing stays past the reset time", HB.Choose.open and PV.Shown(), true)
        local view = import('/lua/ui/game/worldview.lua').viewLeft
        local x, y = (view.Left() + view.Right()) / 2, view.Top() + (view.Bottom() - view.Top()) * 0.3
        moho64ui_MouseMove(x, y)
        WaitSeconds(0.2)
        moho64ui_MouseButton("Left", true, x, y)
        moho64ui_MouseButton("Left", false, x, y)
        WaitSeconds(0.6)
        local n1, kinds = queueOf(f2)
        check("a left click on the map: one heavy tank queued", (kinds['uel0202'] or 0), 1)
        check("the choosing still open", HB.Choose.open, true)
        moho64ui_MouseButton("Left", true, x, y, "Shift")
        moho64ui_MouseButton("Left", false, x, y, "Shift")
        WaitSeconds(0.6)
        n1, kinds = queueOf(f2)
        check("a Shift click: five more", (kinds['uel0202'] or 0), 6)
        check("the factory still the selection (the clicks selected nothing else)", table.getn(GetSelectedUnits() or {}) == 1 and GetSelectedUnits()[1] == f2, true)
        moho64ui_MouseButton("Right", true, x, y)
        moho64ui_MouseButton("Right", false, x, y)
        WaitSeconds(0.4)
        check("a right click ends the choosing", HB.Choose.open, false)
        check("the strip with it", PV.Shown(), false)
        n1, kinds = queueOf(f2)
        check("the right click queued nothing", (kinds['uel0202'] or 0), 6)
    end

    -- 4. the upgrade chain (the Hotbuild preset's M; the Alternative's G does the same)
    HK.SetPreset('hotbuild')
    WaitSeconds(0.3)
    local mex = pick('ueb1103')[1]
    check("a tech 1 extractor selected", mex ~= nil, true)
    if mex then
        press('m')
        check("M: its tech 2 upgrade", HB.State.upgrade and HB.State.built, 'ueb1202')
        WaitSeconds(1.5)
        press('m')
        check("M again: its tech 3 step queued behind", HB.State.upgrade and HB.State.built, 'ueb1302')
        WaitSeconds(0.5)
        local q = mex:IsDead() and -1 or table.getn(mex:GetCommandQueue() or {})
        check("its orders: the two upgrades", q, 2)
        HB.State.built = nil
        press('m')
        check("M a third time: nothing more to queue (refused)", HK.Last.did ~= 'build' or HB.State.built == nil, true)
        SelectUnits(nil)
    end

    HK.SetPreset(before)
    LOG("TEST done: " .. failed .. " failed")
end)
