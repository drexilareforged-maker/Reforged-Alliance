-- [supcom-fork] The build menu at the game's start (2026-12-01; the user: "when the game starts the commander is
-- highlighted but nothing buildable appears unless I click off and reclick the commander"). The game's own gamemain
-- selects the commander 3 s after the first frame; the commander's warp-in keeps it busy for its first 2.1 s of game
-- time. This logs, every half second, the selection, what GetUnitCommandData says it can build, and what the
-- construction panel shows; and checks that once the warp-in is over the panel offers what the commander builds,
-- without a click.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

local construction = import("/lua/ui/game/construction.lua")
local seen = {}
local function shown()
    -- (the construction tab, as the panel's OnSelection leaves it: enabled when the selection can build, and open for a
    -- new selection that can: 1 when it is both)
    local tab = construction.controls and construction.controls.constructionTab
    if not tab or IsDestroyed(tab) then return 0 end
    return (not tab:IsDisabled() and tab:IsChecked()) and 1 or 0
end

ForkThread(function()
    local last = -1
    for i = 1, 30 do
        WaitSeconds(0.5)
        local sel = GetSelectedUnits() or {}
        local _, _, buildable = GetUnitCommandData(sel)
        local n = buildable and table.getn(EntityCategoryGetUnitList(buildable)) or 0
        local panel = shown()
        local avatars = GetArmyAvatars() or {}
        local busy = ""
        if avatars[1] then
            local _, _, own = GetUnitCommandData({ avatars[1] })
            busy = string.format(", the commander alone %d buildable", own and table.getn(EntityCategoryGetUnitList(own)) or 0)
        end
        LOG(string.format("TEST note: %.1f s, game tick %d: %d selected, %d buildable, the panel shows %d; %d avatars, focus army %s%s", i * 0.5, GameTick(),
            table.getn(sel), n, panel, table.getn(avatars), tostring(GetFocusArmy()), busy))
        last = panel
        if table.getn(sel) > 0 then table.insert(seen, { n = n, panel = panel }) end
    end
    check("the commander is selected at the start", table.getn(seen) > 0, true)
    local final = seen[table.getn(seen)] or { n = 0, panel = 0 }
    check("it can build at the end", final.n > 0, true)
    check("the construction panel shows its buildings without a click", final.panel > 0, true)
    LOG("TEST done: " .. failed .. " failed")
    WaitSeconds(0.5)
    ExitApplication()
end)
