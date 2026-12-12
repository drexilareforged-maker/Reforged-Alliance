-- HQ and support factories (builder fact, 2026-12-11; the clean-room notes F-sim-001 to F-sim-006). The sim's checks are
-- ui/tests/reforged_factories_sim.lua (a test-only callback, TestFactories, its runner adds to a scratch copy of the
-- fixes); this script starts them and checks the interface's half at the phases the sim reaches (Sync.TestFactories):
-- the support factory's build icon (its HQ's picture, held in memory under its name), the HQ mark, the hotbuild
-- Upgrades key's choice and the unit view's note when the HQ is lost. A Vanilla game: none of it.
-- Run: work/fact/tools/fact_tests.ps1 (a game with cheats on a scratch profile).
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function own(bp)
    UISelectionByCategory("ALLUNITS", false, false, false, false)
    local found = nil
    for _, u in GetSelectedUnits() or {} do
        if u:GetBlueprint().BlueprintId == bp then found = u end
    end
    SelectUnits(nil)
    return found
end

ForkThread(function()
    WaitSeconds(5)
    local phase = nil
    local onSync = OnSync
    OnSync = function()
        onSync()
        if Sync.TestFactories then phase = Sync.TestFactories end
    end
    local function waitPhase(p, seconds)
        local waited = 0
        while phase ~= p and phase ~= 'done' and waited < seconds do
            WaitSeconds(0.1)
            waited = waited + 0.1
        end
        return phase == p
    end
    local F = import('/moho64ui/reforged/factories_ui.lua')
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    -- the cheat's free build (the console's ai_FreeBuild): every build gets all it asks for, so the costs drawn add up
    -- to the blueprint's whatever the army holds
    ConExecute('ai_FreeBuild on')
    SimCallback({ Func = 'TestFactories', Args = {} })

    if vanilla then
        check("Vanilla: no support factory in the interface's blueprints", __blueprints.ueb0211, nil)
        check("Vanilla: the T2 land factory is no HQ", F.KindOf('ueb0201'), nil)
        waitPhase('done', 120)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    check("the support factory's build icon is there (its HQ's)", DiskGetFileInfo('/textures/ui/common/icons/units/ueb0211_icon.dds') ~= false
        and DiskGetFileInfo('/textures/ui/common/icons/units/ueb0211_icon.dds') ~= nil, true)
    check("the Seraphim T3 naval support factory's too", DiskGetFileInfo('/textures/ui/common/icons/units/xsb0313_icon.dds') ~= nil
        and DiskGetFileInfo('/textures/ui/common/icons/units/xsb0313_icon.dds') ~= false, true)
    check("the interface knows the HQ", F.KindOf('ueb0201') and F.KindOf('ueb0201').kind, 'hq')
    check("and the support factory", F.KindOf('ueb0211') and F.KindOf('ueb0211').kind, 'support')

    -- with the land HQ: the Upgrades key takes a T1 land factory to the support factory
    check("the sim reaches its land HQ", waitPhase('hq', 120), true)
    WaitSeconds(0.5)
    local f2 = own('ueb0101')
    if f2 then
        local _, _, buildable = GetUnitCommandData({ f2 })
        local can = {}
        for _, id in (buildable and EntityCategoryGetUnitList(buildable)) or {} do can[id] = true end
        check("a T1 land factory's build list offers both the HQ and the support factory", tostring(can.ueb0201) .. " " .. tostring(can.ueb0211), "true true")
        check("the Upgrades key chooses the support factory", F.UpgradeFor(f2:GetBlueprint(), 'ueb0201', can), 'ueb0211')
        can.ueb0211 = nil
        check("without it, the HQ", F.UpgradeFor(f2:GetBlueprint(), 'ueb0201', can), 'ueb0201')
    else
        check("a T1 land factory is found", f2 ~= nil, true)
    end

    check("the sim reaches its support factory", waitPhase('support', 120), true)
    WaitSeconds(0.5)
    local sup = own('ueb0211')
    check("the support factory is found", sup ~= nil, true)
    if sup then
        check("with the HQ, the unit view has no note", F.MissingHQ(sup), nil)
    end
    check("the sim's HQ dies", waitPhase('nohq', 120), true)
    WaitSeconds(0.5)
    if sup and not sup:IsDead() then
        check("without the HQ, the unit view notes it", F.MissingHQ(sup), 'needs a Tech 2 Land HQ')
        local _, _, buildable = GetUnitCommandData({ sup })
        local list = (buildable and EntityCategoryGetUnitList(buildable)) or {}
        local t2, t1 = false, false
        for _, id in list do
            if id == 'uel0202' then t2 = true end
            if id == 'uel0201' then t1 = true end
        end
        check("its build list keeps the T1 tank and drops the T2 one", tostring(t1) .. " " .. tostring(t2), "true false")
    end
    waitPhase('done', 240)
    LOG("TEST done: " .. failed .. " failed")
end)
