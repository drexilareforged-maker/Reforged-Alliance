-- Missile launchers: a launch order given with a clear while the launcher repacks after its last launch (builder nukes,
-- 2026-12-18, PR-83). TEST ONLY, appended after ui/tests/reforged_q3_kit_sim.lua (run_test60.ps1 -SimTest). The order
-- (IssueClearCommands, then IssueNuke or IssueTactical, as a plain click in the order mode and the interface's launch
-- rule give it) used to wait for ever when it came in the repack (the stock weapon ignores a fire event then, and the
-- order waits for the unit to turn busy); the Reforged firing package now carries it out when the repack ends. A Vanilla
-- game keeps the original's behaviour (the check is made in Reforged only; the Vanilla run shows the original's answers).
local function Aim(T, kind)
    if kind == 'Tactical' then return T.pos(60, 100) end
    local ex, ez = ArmyBrains[2]:GetArmyStartPos()
    return { ex + 60, GetTerrainHeight(ex + 60, ez + 60), ez + 60 }
end

local function Second(T, bp, kind, delay, clear, cancelAfter)
    local u = T.spawn(bp, -20, 100)
    WaitTicks(3)
    u:SetCanTakeDamage(false)
    local function count() return kind == 'Nuke' and u:GetNukeSiloAmmoCount() or u:GetTacticalSiloAmmoCount() end
    local tgt = Aim(T, kind)
    local function issue() if kind == 'Nuke' then IssueNuke({ u }, tgt) else IssueTactical({ u }, tgt) end end
    if kind == 'Nuke' then u:GiveNukeSiloAmmo(2) else u:GiveTacticalSiloAmmo(2) end
    WaitTicks(3)
    issue()
    T.waitFor(function() return count() < 2 end, 40)
    T.check(bp .. ': the first missile leaves', count(), 1)
    WaitTicks(delay * 10)
    local before = count()
    if clear then IssueClearCommands({ u }) end
    issue()
    if cancelAfter then
        WaitTicks(cancelAfter * 10)
        IssueClearCommands({ u })
        local went = T.waitFor(function() return count() < before end, 60)
        T.note(bp .. ' ' .. kind .. ' order cancelled ' .. cancelAfter .. ' s after it was given: ' .. (went and 'LAUNCHED' or 'no launch'))
        T.check(bp .. ': a cancelled launch order does not launch', went, false)
    else
        local t0 = GetGameTick()
        local went = T.waitFor(function() return count() < before end, 90)
        T.note(string.format('%s %s: second launch %d s after the first, %s the clear: %s after %.1f s', bp, kind, delay,
            clear and 'with' or 'without', went and 'launched' or 'NOT launched', (GetGameTick() - t0) / 10))
        if T.reforged or not clear then
            T.check(string.format('%s %s: second launch %d s after the first, clear %s', bp, kind, delay, tostring(clear)), went, true)
        else
            T.check(string.format('%s %s: Vanilla keeps the original (the order waits)', bp, kind), went, false)
        end
    end
    T.clear({ u })
end

Q3Tests['nukes 0 safe'] = function(T)
    ArmyBrains[T.army]:GetListOfUnits(categories.COMMAND, false)[1]:SetCanTakeDamage(false)
end
Q3Tests['nukes 1 second nuke with a clear in the repack'] = function(T)
    for _, d in { 1, 12, 18 } do Second(T, 'ueb2305', 'Nuke', d, true) end
    Second(T, 'uab2305', 'Nuke', 1, true)
    Second(T, 'urb2305', 'Nuke', 1, true)
    Second(T, 'xsb2305', 'Nuke', 1, true)
end
Q3Tests['nukes 2 second nuke without a clear'] = function(T) Second(T, 'ueb2305', 'Nuke', 1, false) end
Q3Tests['nukes 3 second tactical missile with a clear in the repack'] = function(T)
    for _, bp in { 'ueb2108', 'uab2108', 'urb2108', 'xsb2108' } do Second(T, bp, 'Tactical', 1, true) end
end
Q3Tests['nukes 4 a cancelled launch order does not launch'] = function(T) Second(T, 'ueb2305', 'Nuke', 1, true, 4) end
