-- (TODO 214, after the second review) Vanilla: a Stop on a Hive, a Kennel's drone or a commander's drone leaves their helping by itself on
ForkThread(function()
    WaitSeconds(3)
    local function Sim(what) SimCallback({ Func = "Hive214", Args = { What = what } }) end
    Sim('make') WaitSeconds(4) Sim('hurt') WaitSeconds(6) Sim('before') WaitSeconds(1)
    UISelectionByCategory("ENGINEERSTATION", false, false, false, false) WaitSeconds(0.4)
    LOG("TEST note: stations selected " .. table.getn(GetSelectedUnits() or {}))
    IssueCommand("Stop") WaitSeconds(3) Sim('stopped') WaitSeconds(1)
    Sim('hurt') WaitSeconds(6) Sim('after') WaitSeconds(1) Sim('done')
end)
