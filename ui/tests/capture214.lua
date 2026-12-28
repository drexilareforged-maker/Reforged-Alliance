-- (TODO 214, after the second review) engineers guarding one that captures an enemy's paused silo join in
ForkThread(function()
    WaitSeconds(3)
    local function Sim(what) SimCallback({ Func = "Capture214", Args = { What = what } }) end
    Sim('make') WaitSeconds(9) Sim('go') WaitSeconds(8) Sim('look') WaitSeconds(1) Sim('done')
end)
