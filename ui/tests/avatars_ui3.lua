-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-066 the rest) The commander avatar's shield bar and the idle factory button without the
-- orbital units (the stock hook /lua/ui/game/avatars.lua, in Reforged games only). Run with -Window, three armies, cheats on,
-- the TestSpawn callback (-Callbacks): the avatar of a stand-in unit whose shield ratio is told by the test; a Novax Center and
-- a land factory made for the idle list. Vanilla: no shield bar, and the list is the engine's.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'

local function has(list, bp)
    for _, u in list or {} do
        if u:GetBlueprint().BlueprintId == bp then return true end
    end
    return false
end

ForkThread(function()
    WaitSeconds(6)
    local avatars = import('/lua/ui/game/avatars.lua')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()

    -- the shield bar: a stand-in for the commander whose shield the test sets
    local ratio = 0
    local stand = setmetatable({}, { __index = function(t, key)
        return function(self, a, b, c) 
            if key == 'GetShieldRatio' then return ratio end
            return cdr[key](cdr, a, b, c)
        end
    end })
    local bg = avatars.CreateAvatar(stand)
    bg.Left:Set(100) bg.Top:Set(300)   -- (the column's layout is not run here)
    check("an avatar is made for the stand-in", bg ~= nil and bg ~= false, true)
    if vanilla then
        check("Vanilla: no shield bar", bg.reforgedShield, nil)
    else
        check("Reforged: the avatar has a shield bar", bg.reforgedShield ~= nil, true)
        bg:Update()
        check("no shield: the bar is hidden", bg.reforgedShield.back:IsHidden(), true)
        ratio = 0.5
        bg:Update()
        check("a shield up: the bar shows", bg.reforgedShield.back:IsHidden(), false)
        local full = bg.reforgedShield.back.Width()
        check("its width is the charge (half)", math.abs(bg.reforgedShield.bar.Width() - full / 2) <= 1, true)
        ratio = 1
        bg:Update()
        check("full charge: the full width", bg.reforgedShield.bar.Width(), full)
        ratio = 0
        bg:Update()
        check("the shield gone: the bar goes", bg.reforgedShield.back:IsHidden(), true)
    end
    bg:Destroy()

    -- the idle factory list
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'xeb2402', x = home[1] + 30, z = home[3] + 30, count = 1 } })
    SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'ueb0101', x = home[1] + 30, z = home[3] - 30, count = 1 } })
    WaitSeconds(4)
    local raw = getfenv(0).GetIdleFactories() or {}
    local list = avatars.GetIdleFactories() or {}
    LOG("TEST note: the engine's list has " .. table.getn(raw) .. " factories (Novax " .. tostring(has(raw, 'xeb2402')) ..
        "), the button's " .. table.getn(list) .. " (Novax " .. tostring(has(list, 'xeb2402')) .. ")")
    check("the land factory is on the idle list", has(list, 'ueb0101'), true)
    if vanilla then
        check("Vanilla: the list is the engine's", table.getn(list), table.getn(raw))
    else
        check("Reforged: the Novax Center is not on the button's list", has(list, 'xeb2402'), false)
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
