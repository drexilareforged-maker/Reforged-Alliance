-- The sim's side of the early-order check (builder bugs2, 2026-12-11; clean-room sim.md group F, F-sim-561). TEST
-- ONLY: work/bugs2/run_test.ps1 -SimTest fixes_early_sim.lua appends it to a scratch copy of the fixes'
-- SimCallbacks.lua. The callback TestEarlyBuild (cheats only), sent by ui/tests/fixes_early.lua in the game's first
-- beats, gives the player's commander a build order at once, then logs the beat its structure is begun and the beat
-- the commander can be selected again (its warp-in over); Sync.TestEarly = { order, begun, selectable }.
do
    local DoCallbackBeforeEarly = DoCallback
    function DoCallback(name, data, units)
        if name ~= 'TestEarlyBuild' or not CheatsEnabled() then
            return DoCallbackBeforeEarly(name, data, units)
        end
        ForkThread(function()
            local brain = ArmyBrains[1]
            local cdr = brain:GetListOfUnits(categories.COMMAND, false)[1]
            local o = cdr:GetPosition()
            local order = GetGameTick()
            -- a generator of the commander's own faction beside it (within its reach: no walk first)
            local faction = string.sub(cdr:GetUnitId(), 1, 2)
            local gen = ({ ue = 'ueb1101', ua = 'uab1101', ur = 'urb1101', xs = 'xsb1101' })[faction] or 'ueb1101'
            IssueBuildMobile({ cdr }, { o[1] + 5, 0, o[3] }, gen, {})
            local begun, selectable, moved
            for i = 1, 300 do
                local p = cdr:GetPosition()
                if not moved and (math.abs(p[1] - o[1]) > 0.05 or math.abs(p[3] - o[3]) > 0.05) then moved = GetGameTick() end
                if not begun and cdr:GetFocusUnit() then begun = GetGameTick() end
                if not selectable and not cdr:IsUnitState('BlockCommandQueue') and GetGameTick() > order then
                    selectable = GetGameTick()
                end
                if begun and selectable then break end
                WaitTicks(1)
            end
            LOG(string.format('TEST note 561: order at beat %d, structure begun at beat %s, queue free from beat %s, the ' ..
                'commander first moved at beat %s', order, tostring(begun), tostring(selectable), tostring(moved)))
            Sync.TestEarly = { order = order, begun = begun or -1, free = selectable or -1 }
        end)
    end
end
