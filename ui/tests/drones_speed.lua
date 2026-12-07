-- [supcom-fork] Engineering drones for every faction, and the game speed (2026-12-01). Run with an Aeon player and the
-- options ReforgedDrones = 'all', GameSpeed = 'adjustable':
--   tools/reforged_tests.ps1 -Test drones_speed.lua -Faction 2 -Options "ReforgedDrones=all;GameSpeed=adjustable" -Frames 9000
-- The selected Aeon commander has the Drone button; a click buys a drone (UEA0001), which comes out after the UEF
-- upgrade's build time, assists its commander and builds no UEF building; a second click a second, a third none. The
-- speed keys' console commands change the game speed.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

local function drones()
    local out = {}
    UISelectionByCategory("POD", false, false, false, false)
    for _, u in GetSelectedUnits() or {} do table.insert(out, u) end
    return out
end

ForkThread(function()
    WaitSeconds(8)
    local orders = import("/lua/ui/game/orders.lua")
    local info = SessionGetScenarioInfo()
    LOG("TEST note: options ReforgedDrones " .. tostring(info.Options.ReforgedDrones) .. ", GameSpeed " .. tostring(info.Options.GameSpeed))
    local acu = GetArmyAvatars()[1]
    LOG("TEST note: the commander " .. acu:GetBlueprint().BlueprintId)
    check("the player's commander is Aeon", acu:IsInCategory("AEON"), true)

    -- the game speed: adjustable, the speed keys' commands change it
    local before = GetGameSpeed()
    ConExecute("WLD_IncreaseSimRate")
    WaitSeconds(1)
    local up = GetGameSpeed()
    ConExecute("WLD_DecreaseSimRate")
    WaitSeconds(1)
    LOG(string.format("TEST note: game speed %s, after + %s, after - %s", tostring(before), tostring(up), tostring(GetGameSpeed())))
    check("the + key's command speeds the game up", up, before + 1)
    check("the - key's command slows it back", GetGameSpeed(), before)

    SelectUnits({ acu })
    WaitSeconds(1)
    local button = orders.ReforgedDroneButton and orders.ReforgedDroneButton()
    check("the selected Aeon commander has the Drone button", button ~= nil, true)
    if not button then
        LOG("TEST done: " .. failed .. " failed")
        WaitSeconds(0.5)
        ExitApplication()
        return
    end
    check("no drone at first", table.getn(drones()), 0)
    SelectUnits({ acu })
    WaitSeconds(0.3)
    orders.ReforgedDroneButton():OnClick()
    WaitSeconds(0.5)
    SelectUnits({ acu })
    WaitSeconds(0.3)
    orders.ReforgedDroneButton():OnClick()   -- (a second click while the first is under way: none more)
    WaitSeconds(46)
    local d = drones()
    check("a drone came out of the commander after the build time", table.getn(d), 1)
    if d[1] then
        local _, _, buildable = GetUnitCommandData({ d[1] })
        local n = buildable and table.getn(EntityCategoryGetUnitList(buildable)) or 0
        LOG("TEST note: the drone " .. d[1]:GetBlueprint().BlueprintId .. " can build " .. n .. " kinds")
        check("the Aeon commander's drone builds no UEF building", n, 0)
        local q = d[1]:GetCommandQueue() or {}
        LOG("TEST note: the drone's orders: " .. table.getn(q) .. (q[1] and (" " .. tostring(q[1].type)) or ""))
        check("the drone assists its commander", q[1] and q[1].type == "Guard", true)
    end
    SelectUnits({ acu })
    WaitSeconds(0.3)
    orders.ReforgedDroneButton():OnClick()
    WaitSeconds(46)
    check("a second drone", table.getn(drones()), 2)
    SelectUnits({ acu })
    WaitSeconds(0.3)
    orders.ReforgedDroneButton():OnClick()
    WaitSeconds(46)
    check("never a third", table.getn(drones()), 2)
    SelectUnits(nil)
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(0.5)
    ExitApplication()
end)
