-- (ours, 2026-12-29; TODO 270) Survival on a map with several enemy slots: all wave armies in one colour that no player has, in the army table (chat,
-- names), on the units themselves, the icons and minimap, and on the score board. The players come from the run's players file; one
-- run needs a first enemy slot with a colour of 11 to 20 (Reforged's own, which the simulation's list has not).
ForkThread(function()
    WaitSeconds(6)
    local function Check(what, ok, got) LOG('TEST ' .. (ok and 'ok   ' or 'FAIL ') .. what .. ': ' .. tostring(got)) end
    local score = import('/lua/ui/game/score.lua')
    local bars = {}
    for _, l in score.controls.armyLines or {} do if l.armyID and l.color then bars[l.armyID] = l.color end end
    local model = moho64ui_ModelColors and moho64ui_ModelColors() or {}
    local info = GetArmiesTable()
    local me = info.armiesTable[info.focusArmy]
    local mine, waves, n, units, barred = {}, nil, 0, nil, nil
    for i, a in info.armiesTable do
        if not a.civilian then
            local given, seen = moho64ui_ArmyColors(i)
            local bar = bars[i] and bars[i].Solid270
            LOG(string.format('TEST note: army %d %s ally %s: colour %s, icon %s, seen %s, unit %s, score board %s', i, tostring(a.nickname), tostring(IsAlly(info.focusArmy, i)), tostring(a.color), tostring(a.iconColor), tostring(seen), tostring(model[i]), tostring(bar)))
        end
    end
    local first, same, clash = nil, true, false
    for i, a in info.armiesTable do
        if not a.civilian then
            if IsAlly(info.focusArmy, i) then mine[string.lower(a.color)] = true mine[string.lower(a.iconColor)] = true
            else
                n = n + 1
                first = first or { a.color, tostring(model[i]), bars[i] and tostring(bars[i].Solid270) }
                if string.lower(a.color) ~= string.lower(first[1]) or string.lower(a.iconColor) ~= string.lower(first[1]) or tostring(model[i]) ~= first[2] or string.lower(bars[i] and tostring(bars[i].Solid270) or '') ~= string.lower(first[3] or '') then same = false end
            end
        end
    end
    for i, a in info.armiesTable do if not a.civilian and not IsAlly(info.focusArmy, i) and (mine[string.lower(a.color)] or mine[string.lower(a.iconColor)]) then clash = true end end
    Check('all wave armies have one colour', same and n > 1, n .. ' armies')
    Check('no player has it', not clash, first and first[1])
    Check('the score board shows it', first and first[3] == first[1], first and first[3])
    LOG('TEST done')
    ExitApplication()
end)
-- (what the score board's colour bars were given last)
do
    local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
    local before = Bitmap.SetSolidColor
    Bitmap.SetSolidColor = function(self, c) self.Solid270 = c return before(self, c) end
end
