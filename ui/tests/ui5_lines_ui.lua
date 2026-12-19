-- ui5 (2026-12-19, PR-113) the chat lines for a player who left, rejoined or whose army was taken over
-- (/moho64ui/reforged/playerlines.lua). Run as the game of tools/reforged_tests.ps1 (a local game: the module's test switch Forced
-- makes the lines as in a network game). The clients are made up as GetSessionClients gives them.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(4)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local P = import('/moho64ui/reforged/playerlines.lua')
    local chat = import('/lua/ui/game/chat.lua')
    local armies = GetArmiesTable().armiesTable
    local function nick(i) return armies[i] and armies[i].nickname or ('Army' .. i) end
    -- (not forced, a local game, or Vanilla: none)
    check('a local game: no lines', P.Active(), false)
    P.Forced = true
    check('forced and ' .. (vanilla and 'Vanilla' or 'Reforged'), P.Active(), not vanilla)
    if vanilla then
        P.Forced = false
        P.Clients({ { name = 'A', uid = '1', connected = true } })
        P.Clients({ { name = 'A', uid = '1', connected = false } })
        check('Vanilla: no line', table.getn(P.Lines), 0)
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end
    local before = table.getn(chat.ReforgedHistory())
    local me = { name = nick(1), uid = '10', connected = true, ['local'] = true }
    local a = { name = 'Bob', uid = '11', connected = true }
    P.Clients({ me, a })
    check('first look: nothing yet', table.getn(P.Lines), 0)
    P.Clients({ me, a })
    check('no change: nothing', table.getn(P.Lines), 0)
    a = { name = 'Bob', uid = '11', connected = false }
    P.Clients({ me, a })
    check('left: one line', table.getn(P.Lines), 1)
    check('left: the words', P.Lines[1] and (P.Lines[1].name .. '|' .. P.Lines[1].text), 'Bob|left the game.')
    P.Clients({ me, a })
    check('still gone: no second line', table.getn(P.Lines), 1)
    a = { name = 'Bob', uid = '11', connected = true }
    P.Clients({ me, a })
    check('rejoined: second line', P.Lines[2] and (P.Lines[2].name .. '|' .. P.Lines[2].text), 'Bob|rejoined the game.')
    -- the local player never gets a line for himself
    me = { name = nick(1), uid = '10', connected = false, ['local'] = true }
    P.Clients({ me, a })
    check('the local client: no line', table.getn(P.Lines), 2)
    P.Rejoining('Carl')
    check('the launcher word: a line', P.Lines[3] and (P.Lines[3].name .. '|' .. P.Lines[3].text), 'Carl|is rejoining the game.')
    P.Takeover({ { army = 1, by = 2, what = 'teammate' }, { army = 1, what = 'ai' }, { army = 1, what = 'back' } }, nick)
    check('takeover: teammate', P.Lines[4] and (P.Lines[4].name .. '|' .. P.Lines[4].text), nick(2) .. '|took over ' .. nick(1) .. "'s army.")
    check('takeover: AI', P.Lines[5] and (P.Lines[5].name .. '|' .. P.Lines[5].text), nick(1) .. '|is replaced by an AI.')
    check('takeover: back', P.Lines[6] and (P.Lines[6].name .. '|' .. P.Lines[6].text), nick(1) .. '|is back and commands their army again.')
    -- the chat window got them
    local history = chat.ReforgedHistory()
    check('the chat window kept 6 new lines', table.getn(history) - before, 6)
    local last = history[table.getn(history)]
    check('the last line text', last and last.text, 'is back and commands their army again.')
    check('the last line is the player\'s name and a space (no "to all:")', last and last.name, nick(1) .. ' ')
    check('the colour is the player\'s own', last and last.color, armies[1] and armies[1].color)
    LOG("TEST note: the chat entry name '" .. tostring(last and last.name) .. "' text '" .. tostring(last and last.text) .. "'")
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
