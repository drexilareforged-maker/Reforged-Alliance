-- (ours, 2026-12-26; TODO 100) Units of the next tier queued in a land factory while it upgrades: the new factory must have them
-- all. Run by work/ui3/checks/run_ui3_test.sh (hidden window, TestSpawn). Vanilla keeps the original's count (one of each order).
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what .. ": " .. tostring(got))
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function done() LOG("TEST done: " .. failed .. " failed") ExitApplication() end
local function shown(f)
    local t = {}
    for _, e in SetCurrentFactoryForQueueDisplay(f) or {} do table.insert(t, e.count .. "x" .. e.id) end
    return table.concat(t, " ")
end
local function mine(cat, bp)
    UISelectionByCategory(cat, false, false, false, false)
    local r = {}
    for _, u in GetSelectedUnits() or {} do if u:GetBlueprint().BlueprintId == bp then table.insert(r, u) end end
    return r
end
ForkThread(function()
    WaitSeconds(5)
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local p = GetArmyAvatars()[1]:GetPosition()
    local army = GetFocusArmy()
    local function spawn(bp, dx, dz, n) SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = army, x = p[1] + dx, z = p[3] + dz, count = n or 1 } }, false) end
    spawn('ueb0101', 24, 10)
    for i = 0, 3 do spawn('ueb1301', -24, -20 + 12 * i) spawn('ueb1303', -36, -20 + 12 * i) end
    WaitSeconds(2)
    local f = mine('FACTORY', 'ueb0101')[1]
    check("a tier 1 factory", f ~= nil, true)
    if not f then done() return end
    SelectUnits({ f })
    WaitSeconds(0.5)
    IssueBlueprintCommand("UNITCOMMAND_Upgrade", "ueb0201", 1)
    WaitSeconds(1.5)
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", "uel0208", 5)
    WaitSeconds(0.5)
    IssueBlueprintCommand("UNITCOMMAND_BuildFactory", "uel0202", 3)
    WaitSeconds(1)
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged") .. ", the old factory's queue: " .. shown(f))
    SetGameSpeed(10)
    local new
    for i = 1, 600 do
        WaitSeconds(0.5)
        new = mine('FACTORY', 'ueb0201')[1]
        if new and not IsDestroyed(new) and (f:IsDead() or IsDestroyed(f)) then break end
    end
    check("the upgrade finished", new ~= nil, true)
    if not new then done() return end
    check("the new factory's queue", shown(new), vanilla and "1xuel0208 1xuel0202" or "5xuel0208 3xuel0202")
    for i = 1, 600 do
        WaitSeconds(0.5)
        if shown(new) == "" then break end
    end
    WaitSeconds(2)
    check("engineers built", table.getn(mine('ENGINEER', 'uel0208')), vanilla and 1 or 5)
    check("tanks built", table.getn(mine('LAND', 'uel0202')), vanilla and 1 or 3)
    done()
end)
