-- (TEST ONLY, fix-ui2) which unit each tile of a Megalith's build panel is
ForkThread(function()
    WaitSeconds(6)
    local cdr = GetArmyAvatars()[1]
    local c = cdr:GetPosition()
    SimCallback({ Func = 'TestSpawn', Args = { army = GetFocusArmy(), bp = 'xrl0403', x = c[1] + 12, z = c[3] + 12, count = 1 } })
    WaitSeconds(3)
    UISelectionByCategory('EXPERIMENTAL', false, false, false, false)
    WaitSeconds(1.5)
    local CT = import('/lua/ui/game/construction.lua')
    local ctl = CT.controls
    LOG("TEST note: controls " .. tostring(ctl))
    if ctl and ctl.choices then
        for i, item in ctl.choices.Items or {} do
            local d = item.Data
            LOG(string.format("TEST note: tile %d: type %s id %s", i, tostring(d and d.type), tostring(d and d.id)))
            if d and d.id then
                local b = __blueprints[d.id]
                LOG(string.format("TEST note:    %s", tostring(b and b.Description)))
            end
        end
    end
    LOG("TEST done: 0 failed")
end)
