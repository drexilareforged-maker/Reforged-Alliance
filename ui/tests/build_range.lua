-- [supcom-fork] The build range ring of a selected commander on the original game's scripts (our hook
-- ui/data/stock/hook/lua/ui/game/rangeoverlayparams.lua, 2026-12-01): selected, the commander has a ring of the
-- Miscellaneous overlay at its build radius (MaxBuildDistance + footprint + 1: 12 for the UEF commander), centred on it.
-- Run it as the game test (tools/reforged_tests.ps1 -Test build_range.lua).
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
    WaitSeconds(6)
    local params = import("/lua/ui/game/rangeoverlayparams.lua")
    LOG("TEST note: build radii given to " .. tostring(params.BuildRangeSet) .. " blueprints")
    check("the hook gave builders a build radius", (params.BuildRangeSet or 0) > 10, true)
    local acu = GetArmyAvatars()[1]
    local bp = acu:GetBlueprint()
    local want = bp.Economy.MaxBuildDistance + 1 + 1
    LOG(string.format("TEST note: the commander %s builds within %s; its interface radius %s", bp.BlueprintId,
        tostring(bp.Economy.MaxBuildDistance), tostring(bp.AI and bp.AI.StagingPlatformScanRadius)))
    SelectUnits({ acu })
    ConExecute("range_RenderSelected true")
    WaitSeconds(1)
    local p = acu:GetPosition()
    local found = nil
    local rings = moho64ui_RangeRings() or {}
    for _, r in rings do
        LOG(string.format("TEST note: ring %s %s radius %.2f at %.1f,%.1f", tostring(r.pass), tostring(r.filter), r.radius, r.x, r.z))
        if r.filter == "Miscellaneous" and r.pass == "selected" then found = r end
    end
    check("the selected commander has a build range ring", found ~= nil, true)
    if found then
        check("its radius is the build radius", math.abs(found.radius - want) < 0.01, true)
        check("it is centred on the commander", math.abs(found.x - p[1]) < 1 and math.abs(found.z - p[3]) < 1, true)
    end
    SelectUnits(nil)
    WaitSeconds(0.5)
    local none = true
    for _, r in moho64ui_RangeRings() or {} do
        if r.filter == "Miscellaneous" and r.pass == "selected" then none = false end
    end
    check("unselected, the ring is gone", none, true)
    LOG("TEST done: " .. failed .. " failed")
end)
