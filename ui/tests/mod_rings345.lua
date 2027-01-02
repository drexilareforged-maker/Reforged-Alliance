-- (TODO 345, bug post 1588490477634723960) the ring at the cursor while a mod's building is placed: which filter draws it, and its radius. Needs a game with BeyondInfrastructure or
-- BrewLAN (our copies in the vault): r112/ringmods/run.sh. Before 2027-01-01 no ring for any of the nine
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local WANT = {
    -- { blueprint, filter, radius }
    { 'jeb4102', 'Defense', 9 }, { 'jab4102', 'Defense', 7 }, { 'jeb2103', 'IndirectFire', 60 }, { 'jsb2103', 'IndirectFire', 60 }, { 'jeb1202', 'Defense', 8 },
    { 'seb4102', 'Defense', 7.6 }, { 'sab4102', 'Defense', 6.25 }, { 'seb2103', 'IndirectFire', 60 }, { 'seb2311', 'DirectFire', 145 },
    { 'ueb4202', 'Defense', 0 }, { 'ueb2303', 'IndirectFire', 0 }, { 'ueb2101', 'DirectFire', 0 },   -- (the game's own, radius not asked)
}
ForkThread(function()
    WaitSeconds(5)
    local CM = import('/lua/ui/game/commandmode.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local cdr = GetArmyAvatars()[1]
    GetCamera('WorldCamera'):SnapTo(cdr:GetPosition(), nil, 90)
    WaitSeconds(1)
    SelectUnits({ cdr })
    local n = 0
    for _, w in WANT do
        local bp = __blueprints[w[1]]
        if bp then
            n = n + 1
            CM.StartCommandMode('build', { name = w[1] })
            view.bMouseIn = true
            WaitSeconds(0.5)
            local got, radius = false, 0
            for _, r in moho64ui_RangeRings('scene') or {} do
                if r.pass == 'build' and r.filter == w[2] then got = true; radius = r.radius end
            end
            check(w[1] .. ': ' .. w[2] .. ' ring at the cursor', got, true)
            if w[3] > 0 then check(w[1] .. ': its radius ' .. w[3], got and math.abs(radius - w[3]) < 0.6, true); LOG('TEST note: ' .. w[1] .. ' radius ' .. tostring(radius)) end
            CM.EndCommandMode(true)
        end
    end
    LOG('TEST note: ' .. n .. ' blueprints of the list are in this game')
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
