Callbacks.Fuel231 = function(data)
    local b = GetArmyBrain(1)
    local fails = 0
    local function Check(name, ok, got) if not ok then fails = fails + 1 end LOG("TEST " .. (ok and "ok  " or "FAIL") .. " " .. name .. ": " .. tostring(got)) end
    ForkThread(function()
        local x, z = b:GetArmyStartPos()
        local list = {}
        local function Make(id, i, tag)
            local px, pz = x - 45 + i * 15, z + 25
            local u = CreateUnitHPR(id, 1, px, GetSurfaceHeight(px, pz) + 10, pz, 0, 0, 0)
            table.insert(list, { u = u, id = id .. tag })
            return u
        end
        Make('uea0107', 1, '') Make('uea0104', 2, '') Make('uaa0104', 3, '')
        Make('xea0306', 4, '')
        local full = Make('xea0306', 6, ' with tanks')
        WaitTicks(10)
        local tanks = {}
        for i = 1, 4 do tanks[i] = CreateUnitHPR('uel0201', 1, x + 45 + i * 2, GetSurfaceHeight(x + 45 + i * 2, z + 38), z + 38, 0, 0, 0) end
        WaitTicks(5)
        IssueTransportLoad(tanks, full)
        WaitTicks(300)
        for _, e in list do
            e.u:SetFuelRatio(0.5)
            local p = e.u:GetPosition()
            IssueClearCommands({ e.u })
            IssueMove({ e.u }, { p[1], p[2], p[3] + 25 })
            local bp = e.u:GetBlueprint()
            LOG("TEST note " .. e.id .. " use " .. tostring(bp.Physics.FuelUseTime) .. " recharge " .. tostring(bp.Physics.FuelRechargeRate) .. " land " .. tostring(bp.Air.AutoLandTime) .. " foot " .. tostring(bp.Footprint.SizeX) .. "x" .. tostring(bp.Footprint.SizeZ) .. " cargo " .. table.getn(e.u:GetCargo() or {}) .. " staging " .. tostring(not EntityCategoryContains(categories.CANNOTUSEAIRSTAGING, e.u)))
        end
        for step = 1, 8 do
            WaitTicks(200)
            local s = ''
            for _, e in list do
                local p = e.u:GetPosition()
                if not e.at and e.u:GetCurrentLayer() ~= 'Air' then e.at, e.f0 = GetGameTick(), e.u:GetFuelRatio() end
                s = s .. string.format(" | %s %.3f %s h%.1f", e.id, e.u:GetFuelRatio(), e.u:GetCurrentLayer(), p[2] - GetSurfaceHeight(p[1], p[3]))
            end
            LOG("TEST note t" .. step * 200 .. s)
        end
        for _, e in list do
            Check(e.id .. ' landed and is full again', e.u:GetCurrentLayer() ~= 'Air' and e.u:GetFuelRatio() > 0.99, string.format("%.3f", e.u:GetFuelRatio()))
        end
        LOG("TEST done: " .. fails .. " failed")
    end)
end
