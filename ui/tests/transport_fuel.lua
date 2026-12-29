-- (TODO 231) The transports' fuel, the UEF tier 3 one's too: none of them may use an air staging platform (the original's blueprints:
-- CANNOTUSEAIRSTAGING); idle, they land by themselves and are full again on the ground in about 2 minutes. Both rule sets.
ForkThread(function()
    WaitSeconds(3)
    ConExecute('WLD_GameSpeed 10')
    SimCallback({ Func = "Fuel231", Args = {} })
end)
