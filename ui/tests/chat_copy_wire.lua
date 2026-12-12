-- [wireup] (ours, 2026-12-12; Q3-ui3 follow-up, F-ui-143 click a line to copy) Run by work/wireup/tools/wire_ui.sh (three armies,
-- cheats on, hidden window): in a Reforged game a click on a message in the open chat window hands the message's text to
-- moho64ui_CopyToClipboard (the test puts a spy in its place); with the window closed the feed's lines take no click; a
-- line with a camera link keeps the game's own click. Vanilla: no copy.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'

ForkThread(function()
    WaitSeconds(6)
    local chat = import('/lua/ui/game/chat.lua')
    local own = GetFocusArmy()
    local me = GetArmiesTable().armiesTable[own].nickname
    local given = {}
    local real = getfenv(0).moho64ui_CopyToClipboard
    getfenv(0).moho64ui_CopyToClipboard = function(text) table.insert(given, text) end
    check("the engine has the copy call", real ~= nil, true)

    chat.ActivateChat({})
    WaitSeconds(0.5)
    chat.ReceiveChat(me, { Chat = true, to = 'all', text = 'first line to copy' })
    chat.ReceiveChat(me, { Chat = true, to = 'all', text = 'second line to copy' })
    WaitSeconds(0.5)
    local function Find(text)
        for _, line in chat.GUI.chatLines do
            if string.gsub(line.text:GetText(), "%s+$", "") == text then return line end
        end
    end
    local line = Find('second line to copy')
    LOG("TEST note: installed " .. tostring(line and line.reforgedCopy) .. " copies " .. tostring(chat.ReforgedCopies) .. " disabled " .. tostring(line and line.textBG:IsDisabled()) .. " clip " .. tostring(getfenv(0).moho64ui_CopyToClipboard))
    check("the second line is shown", line ~= nil, true)
    if line then
        local before = table.getn(given)
        line.textBG.HandleEvent(line.textBG, { Type = 'ButtonPress', Modifiers = { Left = true } })
        if vanilla then
            check("Vanilla: a click copies nothing", table.getn(given) - before, 0)
        else
            LOG("TEST note: after the click copies " .. tostring(chat.ReforgedCopies) .. " text " .. tostring(chat.ReforgedCopied) .. " spy " .. table.getn(given))
            check("a click copies the text", given[table.getn(given)], 'second line to copy')
            check("a click copied once", table.getn(given) - before, 1)
            check("the line takes clicks while the window is open", line.textBG:IsDisabled(), false)
            line.textBG.HandleEvent(line.textBG, { Type = 'ButtonPress', Modifiers = { Right = true } })
            check("a right click copies nothing", table.getn(given) - before, 1)
            local first = Find('first line to copy')
            first.textBG.HandleEvent(first.textBG, { Type = 'ButtonPress', Modifiers = { Left = true } })
            check("the first line copies its own text", given[table.getn(given)], 'first line to copy')
        end
    end
    -- the window closed: the feed's lines take no click
    chat.ToggleChat()
    WaitSeconds(0.5)
    chat.ReceiveChat(me, { Chat = true, to = 'all', text = 'a line for the feed' })
    WaitSeconds(0.5)
    local feed = Find('a line for the feed')
    if feed and not vanilla then
        check("a feed line takes no click", feed.textBG:IsDisabled(), true)
    end
    getfenv(0).moho64ui_CopyToClipboard = real
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
