-- (TEST ONLY, builder uifix, PR-56) An engineer's build menu, with an HQ of every faction, tech and layer standing: each tech 2
-- support factory (<fac>b0211..0213) is on the tech 2 tab and each tech 3 one (<fac>b0311..0313) on the tech 3 tab, none on another.
-- Run with the test callbacks (TestSpawn) in a Reforged game.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local function own(category)
    UISelectionByCategory(category, false, false, false, false)
    local list = GetSelectedUnits() or {}
    SelectUnits(nil)
    return list
end
ForkThread(function()
    WaitSeconds(5)
    local cdr = GetArmyAvatars()[1]
    local pos = cdr:GetPosition()
    local c = import('/lua/ui/game/construction.lua')
    local engineers = { ueb = 'uel0309', uab = 'ual0309', urb = 'url0309', xsb = 'xsl0309' }
    local i = 0
    for _, bp in engineers do
        i = i + 1
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = pos[1] + 4 + 3 * i, z = pos[3] + 6, count = 1 } })
    end
    local n = 0
    for f in engineers do for _, t in { '0201', '0202', '0203', '0301', '0302', '0303' } do
        n = n + 1
        SimCallback({ Func = 'TestSpawn', Args = { bp = f .. t, army = 1, x = pos[1] - 40 + 6 * math.mod(n, 8), z = pos[3] - 50 + 7 * math.floor(n / 8), count = 1 } })
    end end
    WaitSeconds(4)
    for fac, id in engineers do
        local pick
        for _, u in own('ENGINEER') do if u:GetUnitId() == id then pick = u end end
        check(fac .. ": the engineer is there", pick ~= nil, true)
        if pick then
            SelectUnits({ pick })
            WaitSeconds(2)
            local tabs = c.ReforgedDumpTabs()
            for tier = 2, 3 do
                for layer = 1, 3 do
                    local sid = fac .. '0' .. tier .. '1' .. layer
                    for k = 1, 3 do
                        local has = string.find(tabs[k], sid, 1, true) ~= nil
                        check(fac .. ": " .. sid .. (has and " is" or " is not") .. " on tab T" .. k, has, k == tier)
                    end
                end
            end
        end
    end
    LOG("TEST done: " .. failed .. " failed")
end)
