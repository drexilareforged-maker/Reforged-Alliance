-- the nearest wide deep sea to army 1's start
local function NavySea()
    local x0, z0 = GetArmyBrain(1):GetArmyStartPos()
    local best, bd
    for x = 100, 924, 16 do for z = 100, 924, 16 do
        local ok = true
        for dx = -70, 70, 14 do for dz = -28, 28, 14 do
            if GetSurfaceHeight(x + dx, z + dz) - GetTerrainHeight(x + dx, z + dz) < 5 then ok = false break end
        end if not ok then break end end
        local d = (x - x0) * (x - x0) + (z - z0) * (z - z0)
        if ok and (not bd or d < bd) then best, bd = { x, GetSurfaceHeight(x, z), z }, d end
    end end
    return best
end
-- (TODO 214) two battleships and an enemy HARMS: on their own, on an Attack order, on ground fire; then a submarine
Callbacks.NavyHarms = function(data) ForkThread(function()
    local s = NavySea()
    if not s then LOG("TEST FAIL no sea") LOG("TEST done: 1 failed") return end
    local failed = 0
    local function check(what, ok, more) if ok then LOG("TEST ok   " .. what .. ": " .. more) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": " .. more) end end
    local function Make(id, army, dx, dz) return CreateUnitHPR(id, army, s[1] + dx, s[2], s[3] + dz, 0, 0, 0) end
    SetAlliance(1, 2, 'Enemy')
    local h = Make('xrb2308', 2, -25, 0)
    h:SetCanBeKilled(false)
    LOG("TEST note: layer when made " .. h:GetCurrentLayer())
    WaitSeconds(5)
    LOG("TEST note: layer after sinking " .. h:GetCurrentLayer() .. ", down " .. tostring(h.ReforgedHarmsDown) .. ", own weapon range " .. h:GetWeapon(1):GetBlueprint().MaxRadius)
    local viz = import('/lua/sim/VizMarker.lua').VizMarker
    viz({ X = s[1] - 25, Z = s[3], Radius = 30, LifeTime = -1, Army = 1, Omni = true, Radar = true, Vision = true, WaterVision = true })
    viz({ X = s[1] + 25, Z = s[3], Radius = 30, LifeTime = -1, Army = 2, Omni = true, Radar = true, Vision = true, WaterVision = true })
    local ships = { Make('ues0302', 1, 25, -12), Make('xss0302', 1, 25, 12) }
    local shots = 0
    for _, u in ships do
        u:SetCanBeKilled(false)
        for i = 1, u:GetWeaponCount() do
            local w = u:GetWeapon(i)
            if w:GetBlueprint().AboveWaterTargetsOnly and w:GetBlueprint().Label ~= 'InainoMissiles' then
                local old = w.CreateProjectileAtMuzzle
                w.CreateProjectileAtMuzzle = function(self, m) shots = shots + 1 return old(self, m) end
            end
        end
    end
    local function Aimed() local n = 0 for _, u in ships do for i = 1, u:GetWeaponCount() do local w = u:GetWeapon(i) if w:GetBlueprint().AboveWaterTargetsOnly and w:GetCurrentTarget() == h then n = n + 1 end end end return n end
    local function Phase(what, secs) shots = 0 local hp, aimed = h:GetHealth(), 0 local left = hp for i = 1, secs do WaitSeconds(1) if h:BeenDestroyed() then left = 0 break end left = h:GetHealth() aimed = math.max(aimed, Aimed()) end
        LOG(string.format("TEST info %s: %d gun shots, %d guns on it, damage %d", what, shots, aimed, hp - left)) return shots, aimed, hp - left end
    local hp0 = ships[1]:GetHealth() + ships[2]:GetHealth()
    local n, a = Phase('on their own', 15)
    check("no gun takes the sunken HARMS by itself", n == 0 and a == 0, n .. " shots, " .. a .. " guns")
    check("the HARMS fires its torpedoes", ships[1]:GetHealth() + ships[2]:GetHealth() < hp0, "battleships lost " .. (hp0 - ships[1]:GetHealth() - ships[2]:GetHealth()))
    IssueClearCommands(ships) IssueAttack(ships, h)
    n = Phase('Attack order on it', 12)
    check("no gun shot on an Attack order on it", n == 0, n .. " shots")
    IssueClearCommands(ships) IssueAttack(ships, { s[1] - 25, s[2], s[3] })
    local d
    n, a, d = Phase('ground fire', 15)
    check("ground fire works", n > 0, n .. " shots, damage " .. d)
    IssueClearCommands(ships) for _, u in ships do u:Destroy() end ships = {}
    if not h:BeenDestroyed() then h:Destroy() end WaitSeconds(1) h = Make('xrb2308', 2, -25, 0) WaitSeconds(5)
    local sub = Make('xss0201', 1, 0, 14) sub:SetCanBeKilled(false)
    n, a, d = Phase('torpedoes of a destroyer', 15)
    check("torpedoes still take it", d > 0, "damage " .. d)
    sub:Destroy() h:Destroy()
    -- one built by engineers, as a player's
    local eng = {} for i = 1, 16 do table.insert(eng, Make('url0309', 1, i - 8, 10)) end
    GetArmyBrain(1):GiveStorage('MASS', 20000) GetArmyBrain(1):GiveStorage('ENERGY', 200000) GetArmyBrain(1):GiveResource('MASS', 20000) GetArmyBrain(1):GiveResource('ENERGY', 200000)
    WaitSeconds(1) IssueBuildMobile(eng, { s[1], s[2], s[3] }, 'xrb2308', {})
    local built for i = 1, 60 do WaitSeconds(1) GetArmyBrain(1):GiveResource('MASS', 4000) GetArmyBrain(1):GiveResource('ENERGY', 40000) built = GetArmyBrain(1):GetListOfUnits(categories.xrb2308, false)[1] if built and built:GetFractionComplete() == 1 then break end end
    WaitSeconds(5)
    check("engineers build one", built and built:GetFractionComplete() == 1, built and (built:GetCurrentLayer() .. ", height over the water " .. (built:GetPosition()[2] - s[2]) .. ", down " .. tostring(built.ReforgedHarmsDown)) or "none")
    LOG("TEST info built fraction " .. tostring(built and built:GetFractionComplete()))
    LOG("TEST done: " .. failed .. " failed")
end) end
