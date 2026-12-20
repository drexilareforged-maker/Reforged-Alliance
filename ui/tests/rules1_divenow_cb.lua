-- [rules1] (2026-12-19) TEST ONLY, the sim side of ui/tests/rules1_divenow_ui.lua (added to a scratch copy of the fixes by the
-- test runner; no build has it; cheats only). Callback: R1Move { id, x, z } clears the unit's orders and gives it a Move to (x, z).
do
    local DoCallbackBeforeR1b = DoCallback
    function DoCallback(name, data, units)
        if name == 'R1Move' and CheatsEnabled() then
            local u = GetEntityById(data.id)
            if u and not u:BeenDestroyed() then IssueClearCommands({ u }) IssueMove({ u }, { data.x, GetSurfaceHeight(data.x, data.z), data.z }) end
            return
        end
        return DoCallbackBeforeR1b(name, data, units)
    end
end
