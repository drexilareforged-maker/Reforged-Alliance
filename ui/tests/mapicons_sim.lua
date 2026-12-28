-- wishes 181, 188 (test only): the units with symbols of their own, and those they were taken for, in a grid: ours above, the enemy's below
do
    local Before = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'MapIcons' then return Before(name, data, units) end
        ForkThread(function()
            SetArmyColor(1, 60, 130, 250) SetArmyColor(2, 232, 42, 30) SetAlliance(1, 2, 'Neutral') SetAlliance(2, 1, 'Neutral')
            local cx, cz, step = 512, 512, 34
            local out = { at = { cx, GetSurfaceHeight(cx, cz), cz }, list = {} }
            for army = 1, 2 do
                for i, id in data.ids do
                    local x = cx + (math.mod(i - 1, 9) - 4) * step
                    local z = cz + (army == 1 and -112 or 8) + math.floor((i - 1) / 9) * step
                    local u = CreateUnitHPR(id, army, x, GetSurfaceHeight(x, z), z, 0, 0, 0)
                    table.insert(out.list, { id = id, army = army, e = u:GetEntityId(), p = { x, GetSurfaceHeight(x, z), z } })
                end
                CreateUnitHPR('ueb3104', army, cx + 5 * step, GetSurfaceHeight(cx + 5 * step, cz), cz + (army == 1 and -112 or 8), 0, 0, 0)
            end
            WaitTicks(12)
            Sync.MapIcons = out
        end)
    end
end
