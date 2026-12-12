-- [ui3] (ours, 2026-12-12; Q3-ui3, F-ui-145 /taunt, F-ui-146 pings after a switch, F-ui-091 faction text colour) Run by
-- work/ui3/checks/run_ui3_test.sh (Seton's Clutch, three armies):
-- - /taunt N is the game's /N (one taunt in 15 seconds counted once); with no number a note;
-- - a ping's data after the focus army was switched goes out for the first army (Owner and Color); before it, untouched;
-- - Use Factional Interface Text Colour: with the Cybran skin the text is the Cybran red, Off it is the default colour.
-- With ReforgedMode = 'vanilla': none of it (the commands say they are Reforged's, pings and colours as the game's).
-- Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function done()
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end

ForkThread(function()
    WaitSeconds(5)
    local chat = import('/moho64ui/reforged/chat.lua')
    local ping = import('/lua/ui/game/ping.lua')
    local UIUtil = import('/lua/ui/uiutil.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    -- /taunt N
    local before = table.getn(chat.State.taunts)
    check("/taunt 3 is ours", chat.Typed('/taunt 3'), true)
    check("  one taunt is counted", table.getn(chat.State.taunts) - before, vanilla and 0 or 1)
    chat.Typed('/taunt 4')
    check("  a second one inside the cooldown is not counted", table.getn(chat.State.taunts) - before, vanilla and 0 or 1)
    check("/taunt with no number is ours", chat.Typed('/taunt'), true)
    check("  no taunt is counted for it", table.getn(chat.State.taunts) - before, vanilla and 0 or 1)
    -- pings after a switch
    local army = GetFocusArmy()
    local args = { Owner = army - 1, Type = 'alert', Color = 'ff102030', Location = { 1, 2, 3 } }
    check("a ping before any switch is untouched", ping.ReforgedPingArgs(args), args)
    ConExecute('SetFocusArmy 2')
    WaitSeconds(1)
    local own = { Owner = 1, Type = 'alert', Color = 'ff102030', Location = { 1, 2, 3 } }
    local out = ping.ReforgedPingArgs(own)
    if vanilla then
        check("Vanilla: a ping after a switch is untouched", out, own)
    else
        check("after a switch the ping goes out for the first army", out.Owner, army - 1)
        check("  with that army's colour", out.Color, GetArmiesTable().armiesTable[army].color)
        check("  the original table is left as it was", own.Owner, 1)
        check("  its place and type are kept", out.Type == 'alert' and out.Location[1] == 1, true)
        local first = { Owner = army - 1, Color = 'ff102030' }
        check("  a ping already for the first army is untouched", ping.ReforgedPingArgs(first), first)
    end
    ConExecute('SetFocusArmy ' .. army)
    WaitSeconds(1)
    -- faction text colour
    UIUtil.SetCurrentSkin('cybran')
    check("the Cybran skin's text is red", string.lower(UIUtil.fontColor()), 'ffe24f2d')
    UIUtil.ReforgedFactionText(0)
    check(vanilla and "Vanilla: Off changes nothing" or "Off: the default colour", string.lower(UIUtil.fontColor()),
        vanilla and 'ffe24f2d' or 'ffbadbdb')
    UIUtil.ReforgedFactionText(1)
    check("On: the faction's colour again", string.lower(UIUtil.fontColor()), 'ffe24f2d')
    UIUtil.SetCurrentSkin('uef')
    done()
end)
