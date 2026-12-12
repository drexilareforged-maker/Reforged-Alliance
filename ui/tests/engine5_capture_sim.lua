-- (builder engine, batch 5; TEST ONLY: a picture's scene for the hidden capture runs of work/engine/tools/eng_tests.ps1
-- --screenshot) artillery shelling a target that takes no damage, and an engineer with a floating anti-air tower
-- ordered on the deep water near the start; Sync.EngineCapture says where.
Q3Tests['engine 5 capture'] = function(T)
    local o = T.origin
    local function Depth(x, z) return GetSurfaceHeight(x, z) - GetTerrainHeight(x, z) end
    local spot = nil
    for r = 16, 400, 8 do
        for a = 0, 345, 15 do
            local x = o[1] + r * math.cos(a * math.pi / 180)
            local z = o[3] + r * math.sin(a * math.pi / 180)
            if Depth(x, z) >= 6 and Depth(x + 9, z + 9) >= 5 and Depth(x - 9, z - 9) >= 5 then
                spot = { math.floor(x) + 0.5, math.floor(z) + 0.5 }
                break
            end
        end
        if spot then break end
    end
    local target = T.spawn('ueb1101', 26, 42, T.enemy)
    local arty = {}
    for i = 1, 6 do table.insert(arty, T.spawn('uel0103', 17 + i * 3, 18)) end
    WaitTicks(5)
    if target.SetCanTakeDamage then target:SetCanTakeDamage(false) end
    IssueAttack(arty, target)
    local q = target:GetPosition()
    local c = { shots = { q[1], q[2], q[3] } }
    if spot then
        local eng = T.spawn('uel0105', -8, -8)
        WaitTicks(2)
        IssueStop({ eng })
        IssueBuildMobile({ eng }, { spot[1], GetSurfaceHeight(spot[1], spot[2]), spot[2] }, 'ueb2104', {})
        c.water = { spot[1], GetSurfaceHeight(spot[1], spot[2]), spot[2] }
    end
    Sync.EngineCapture = c
    WaitSeconds(900)
end
