-- (TEST ONLY, fix-ui2, sheet No. 67 / PR-123 / TODO item 24) the Megalith's build panel: pictures, and which icon file each tile and each strategic symbol uses.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local pictures = (GetCommandLineArg("/u6_pictures", 1) or {})[1]
local function shot(name)
    if pictures and moho64ui_CaptureForTests then WaitSeconds(0.6) moho64ui_CaptureForTests(pictures .. "_" .. name .. ".png") WaitSeconds(0.6) end
end
ForkThread(function()
    WaitSeconds(6)
    local cdr = GetArmyAvatars()[1]
    local c = cdr:GetPosition()
    local army = GetFocusArmy()
    SimCallback({ Func = 'TestSpawn', Args = { army = army, bp = 'xrl0403', x = c[1] + 12, z = c[3] + 12, count = 1 } })
    WaitSeconds(3)
    UISelectionByCategory('EXPERIMENTAL', false, false, false, false)
    local sel = GetSelectedUnits() or {}
    check("a Megalith selected", sel[1] and sel[1]:GetBlueprint().BlueprintId, 'xrl0403')
    local bp = __blueprints['xrl0403']
    LOG("TEST note: Megalith BuildableCategory: " .. tostring(bp.Economy and bp.Economy.BuildableCategory and table.concat(bp.Economy.BuildableCategory, ' ')))
    -- the units the panel can offer
    local ids = {}
    for id, b in __blueprints do
        if type(b) == 'table' and b.Categories then
            -- (the sim's own list is the truth; the UI's __blueprints holds the same)
        end
    end
    local cam = GetCamera('WorldCamera')
    cam:SnapTo({ c[1] + 12, c[2], c[3] + 12 }, { 0, 1.0, 0 }, 60)
    WaitSeconds(1.5)
    shot('panel')
    -- every tile in the panel: the construction.lua's list
    local ok, CT = pcall(function() return import('/lua/ui/game/construction.lua') end)
    LOG("TEST note: construction module loaded " .. tostring(ok))
    for _, id in { 'xrl0002', 'xrl0003', 'xrl0004', 'rrl0312', 'url0105', 'url0208', 'url0309', 'xrl0005' } do
        local b = __blueprints[id]
        if b then
            LOG(string.format("TEST note: %s '%s' icon file: %s  strategic icon: %s", id, tostring(b.Description or b.General and b.General.UnitName), tostring(b.Icon), tostring(b.StrategicIconName)))
        else
            LOG("TEST note: " .. id .. " has no blueprint")
        end
    end
    LOG("TEST done: " .. failed .. " failed")
end)
