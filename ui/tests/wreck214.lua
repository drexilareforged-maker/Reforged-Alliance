-- (TODO 214) the repair order on a factory's wreck: alone, and with a unit's wreck lying on it
ForkThread(function()
    WaitSeconds(3)
    local failed = 0
    for _, c in { { 'a tank wreck on it', 2 }, { 'only a tank wreck', 5 }, { 'support, a tank wreck on it', 7 }, { 'a tank wreck 5 beside a point defence wreck', 8 } } do
        SimCallback({ Func = "FactoryWreck", Args = { What = 'make', Case = c[2] } }) WaitSeconds(2)
        UISelectionByCategory("ENGINEER TECH3", false, false, false, false) WaitSeconds(0.3)
        SimCallback({ Func = "FactoryWreck", Args = { What = 'at', Case = c[2] } }, true) WaitSeconds(c[2] >= 6 and 25 or 12)
        SimCallback({ Func = "FactoryWreck", Args = { What = 'say', Case = c[2], Text = c[1] } }) WaitSeconds(1)
    end
    LOG("TEST done")
end)
