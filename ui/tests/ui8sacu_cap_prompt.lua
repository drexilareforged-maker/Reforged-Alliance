-- ui8sacu (2026-12-19, PR-71): storages offered after an assisted extractor upgrade (/moho64ui/reforged/capprompt.lua). Reforged:
-- two tech 3 engineers are told (a real right click) to assist a tech 1 extractor that is upgrading; they are remembered; when the
-- upgrade is finished and they stand idle a button offers storages; the click puts four storage builds in their queues, the
-- player's own selection comes back, and the storages are built; the Options row exists; with the option off nothing is
-- remembered. A Vanilla game: nothing remembered, no button, no row. Run as tools/reforged_tests.ps1's game (three armies, cheats
-- on, TestSpawn) with ui/tests/ui8sacu_cap_sim.lua as the sim test file (SacuExtractor), once as it is and once with
-- ReforgedMode = 'vanilla'; "-Window" for the picture of the button (game options SHOut = a folder, SHTag = a name, SHLang = ru for
-- the Russian words; all optional). Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function ours(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end
local function ofKind(bp)
    local found = {}
    for _, u in ours('ALLUNITS') do
        if string.lower(u:GetBlueprint().BlueprintId) == bp then table.insert(found, u) end
    end
    return found
end
local function countIn(u, kind)
    local n = 0
    for _, c in u:GetCommandQueue() or {} do if c.type == kind then n = n + 1 end end
    return n
end

ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local P = import('/moho64ui/reforged/capprompt.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cam = GetCamera('WorldCamera')
    local info = SessionGetScenarioInfo()
    local o = (info and info.Options) or {}
    local ru = o.SHLang == 'ru'
    if ru then
        local L = import('/moho64ui/reforged/locru.lua')
        L.Config.language = 'ru'
        L.Install({ valueTags = true })
    end

    local rows = 0
    for _, item in import('/lua/options/options.lua').options.gameplay.items do
        if item.key == 'reforged_storage_offer' then rows = rows + 1 end
    end
    check("the Options row", rows, vanilla and 0 or 1)

    SimCallback({ Func = 'TestResources', Args = { army = 1, seconds = 300, mass = 400, energy = 8000 } }, false)
    SimCallback({ Func = 'TestSpawn', Args = { bp = 'uel0309', army = 1, x = home[1] + 10, z = home[3] - 14, count = 2, dx = 3 } }, false)
    local ex, ez = home[1] + 26, home[3] + 12
    SimCallback({ Func = 'SacuExtractor', Args = { army = 1, x = ex, z = ez } }, false)
    WaitSeconds(3)
    local engineers = ofKind('uel0309')
    local mex = ofKind('ueb1103')[1]
    check("two tech 3 engineers", table.getn(engineers), 2)
    check("a tech 1 extractor", mex ~= nil, true)
    if not mex or table.getn(engineers) < 2 then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local mexId = mex:GetEntityId()
    local focus = mex:GetFocus()
    check("the extractor is upgrading", focus ~= nil, true)
    local newId = focus and focus:GetEntityId()

    -- a real right click on it with the engineers selected
    SelectUnits(engineers)
    cam:SnapTo(mex:GetPosition(), nil, 60)
    WaitSeconds(0.7)
    local s = view:Project(mex:GetPosition())
    moho64ui_MouseMove(s.x, s.y)
    WaitSeconds(0.3)
    moho64ui_MouseButton('Right', true, s.x, s.y)
    moho64ui_MouseButton('Right', false, s.x, s.y)
    WaitSeconds(0.5)
    check("the engineers guard the extractor", countIn(engineers[1], 'Guard'), 1)
    local w = P.Watching[mexId]
    if vanilla then
        check("Vanilla: nothing remembered", w, nil)
        WaitSeconds(2)
        check("Vanilla: no button", P.Button(), nil)
        SelectUnits(nil)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("the assist is remembered", w ~= nil, true)
    check("with both engineers", w and table.getn(w.engineers), 2)
    check("and the unit being built", w and w.focus, newId)
    check("no offer yet", table.getn(P.Offers), 0)

    -- the engineers selected stay selected; wait for the upgrade to finish and the offer to come
    local waited = 0
    while waited < 240 and not P.Offers[1] do
        WaitSeconds(1)
        waited = waited + 1
    end
    LOG("TEST note: the offer after " .. waited .. " s")
    check("the offer comes when the upgrade is done and the engineers idle", P.Offers[1] ~= nil, true)
    if not P.Offers[1] then
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local target = GetUnitById(P.Offers[1].target)
    check("the offer is for the new extractor", target ~= nil and string.lower(target:GetBlueprint().BlueprintId), 'ueb1202')
    check("it is complete", moho64ui_UnitBuilt(target:GetEntityId()).fraction, 1)
    check("both engineers in the offer", table.getn(P.Offers[1].engineers), 2)
    check("the extractor's watch is gone", P.Watching[mexId], nil)
    WaitSeconds(1)
    local b = P.Button()
    check("the button exists and is shown", b ~= nil and not b:IsHidden(), true)
    check("its words", b and b.label:GetText(),
        ru and 'Построить хранилища у улучшенного экстрактора' or 'Build storages round the upgraded extractor')
    if o.SHOut then
        cam:SnapTo(target:GetPosition(), nil, 50)
        WaitSeconds(1)
        moho64ui_CaptureForTests(o.SHOut .. '/' .. (o.SHTag or 'x') .. '-offer.png')
        WaitSeconds(0.5)
    end

    -- the click: the storages are ordered for the engineers, the selection is back
    SelectUnits({ cdr })
    WaitSeconds(0.3)
    b.HandleEvent(b, { Type = 'ButtonPress' })
    WaitSeconds(0.5)
    check("the click ordered for one extractor and two engineers", P.Last and (P.Last.offers .. ' ' .. P.Last.engineers), '1 2')
    local sel = GetSelectedUnits() or {}
    check("the player's own selection is back (the commander)", table.getn(sel) == 1 and sel[1] == cdr, true)
    check("the offer is gone", table.getn(P.Offers), 0)
    check("the button is hidden", b:IsHidden(), true)
    check("the engineers hold four storage builds", countIn(engineers[1], 'BuildMobile'), 4)
    waited = 0
    local function storages()
        local n = 0
        for _, u in ofKind('ueb1106') do
            local p, t = u:GetPosition(), target:GetPosition()
            if math.abs(p[1] - t[1]) <= 3 and math.abs(p[3] - t[3]) <= 3 then n = n + 1 end
        end
        return n
    end
    while waited < 90 and storages() < 4 do
        WaitSeconds(1)
        waited = waited + 1
    end
    check("four storages stand round the new extractor", storages(), 4)

    -- the option off: an assist is not remembered
    Prefs.SetOption('reforged_storage_offer', 0)
    check("the option off", P.On(), false)
    SimCallback({ Func = 'SacuExtractor', Args = { army = 1, x = ex + 20, z = ez } }, false)
    WaitSeconds(3)
    local mex2 = nil
    for _, u in ofKind('ueb1103') do mex2 = u end
    check("a second extractor upgrading", mex2 ~= nil and mex2:GetFocus() ~= nil, true)
    if mex2 then
        SelectUnits(engineers)
        cam:SnapTo(mex2:GetPosition(), nil, 60)
        WaitSeconds(0.7)
        s = view:Project(mex2:GetPosition())
        moho64ui_MouseMove(s.x, s.y)
        WaitSeconds(0.3)
        moho64ui_MouseButton('Right', true, s.x, s.y)
        moho64ui_MouseButton('Right', false, s.x, s.y)
        WaitSeconds(0.5)
        check("option off: the assist is not remembered", P.Watching[mex2:GetEntityId()], nil)
    end
    Prefs.SetOption('reforged_storage_offer', 1)
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
end)
