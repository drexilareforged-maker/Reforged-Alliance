-- (ours, 2026-12-29; TODO 246) prints the plain support commanders and the presets as this game has them
ForkThread(function()
    WaitSeconds(3)
    LOG('TEST note: vanilla ' .. tostring(import('/moho64ui/reforged/mode.lua').Vanilla()))
    local rows = {}
    for id, bp in __blueprints do
        if type(id) == 'string' and string.find(id, '^[ux][ears]l0301') and not string.find(id, '/') then
            local e, w, gun = bp.Economy, nil, 0
            for _, x in bp.Weapon do if gun == 0 and x.Label ~= 'DeathWeapon' then w = x gun = x.Damage end end
            table.insert(rows, string.format('TEST ok   %s health %d, gun %s x %s a second, mass %d, energy %d, build time %d', id, bp.Defense.MaxHealth,
                tostring(gun), tostring(w and w.RateOfFire), e.BuildCostMass, e.BuildCostEnergy, e.BuildTime))
        end
    end
    table.sort(rows)
    for _, r in rows do LOG(r) end
    -- every value of every one of them (lines "SACU"), to compare two runs in full; and each preset against its plain one in the parts
    -- a mission's mod changes: they may differ in cost, build time and the teleport factors only
    local own = { ['Economy.BuildCostMass'] = 1, ['Economy.BuildCostEnergy'] = 1, ['Economy.BuildTime'] = 1, ['Economy.TeleportMassMod'] = 1, ['Economy.TeleportEnergyMod'] = 1 }
    local fails, sacus, n = 0, {}, 0
    local function Flat(t, path, out)
        for k, v in t do
            if type(v) == 'table' then Flat(v, path .. tostring(k) .. '.', out)
            else out[path .. tostring(k)] = type(v) == 'userdata' and 'a sound' or tostring(v) end
        end
        return out
    end
    for id, bp in __blueprints do
        if type(id) == 'string' and string.find(id, '^[ux][ears]l0301') and not string.find(id, '/') then sacus[id] = Flat(bp, '', {}) end
    end
    for id, all in sacus do
        for k, v in all do LOG('SACU ' .. id .. ' ' .. k .. ' = ' .. v) end
        if string.len(id) > 7 then
            n = n + 1
            local plain, diff = sacus[string.sub(id, 1, 7)], {}
            for a, b in { [plain] = all, [all] = plain } do for k, v in a do
                local _, _, part = string.find(k, '^(%a+)%.')
                if b[k] ~= v and not own[k] and (part == 'AI' or part == 'Defense' or part == 'Economy' or part == 'Intel' or part == 'Physics' or part == 'Weapon') then
                    table.insert(diff, k)
                end
            end end
            for what, key in { mass = 'BuildCostMass', energy = 'BuildCostEnergy', time = 'BuildTime' } do
                local sum = tonumber(plain['Economy.' .. key])
                for _, e in __blueprints[id].ReforgedPreset.Enhancements do sum = sum + (__blueprints[id].Enhancements[e][key] or 0) end
                if math.abs(sum - tonumber(all['Economy.' .. key])) > 0.5 then table.insert(diff, what .. ' is not plain plus upgrades') end
            end
            if diff[1] then fails = fails + 1 LOG('TEST FAIL ' .. id .. ' is not as the plain one: ' .. table.concat(diff, ', ')) end
        end
    end
    LOG('TEST note: ' .. n .. ' presets compared with their plain one')
    LOG('TEST done: ' .. fails .. ' failed') WaitSeconds(0.5)
    ExitApplication()
end)
