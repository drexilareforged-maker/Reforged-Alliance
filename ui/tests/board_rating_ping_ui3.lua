-- [ui3] (ours, 2026-12-12; Q3-ui3, F-ui-120 and F-ui-134, Reader R-q5 Q23) The score board line's rating (or division) in
-- brackets after the name, and a slow link's ping at the end of the name's place (/moho64ui/reforged/hud.lua RatingOf,
-- BoardName; /moho64ui/reforged/netping.lua over moho64ui_NetworkStats). Run by work/ui3/checks/run_test_ui3.ps1 -Test
-- board_rating_ping_ui3.lua -ThreeArmies; the run has the game options Ratings and ClanTags (-Options): the three armies are
-- the player, an ally, an enemy. With -Options 'ReforgedMode=vanilla': the game's own board, none of it.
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

ForkThread(function()
    WaitSeconds(5)
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local hud = import('/moho64ui/reforged/hud.lua')
    local ping = import('/moho64ui/reforged/netping.lua')
    check("moho64ui_NetworkStats exists", rawget(_G, 'moho64ui_NetworkStats') ~= nil, true)
    if vanilla then
        WaitSeconds(2)
        check("Vanilla: no score board", table.getn(hud.State.board or {}), 0)
        check("Vanilla: the figures were not asked for", ping.State.polls, 0)
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end
    local armies = GetArmiesTable().armiesTable
    local me, ally, enemy = armies[1].nickname, armies[2].nickname, armies[3].nickname

    -- the rating: the run's option Ratings is the player 1520.4, the ally 1500.5 (no entry for the enemy)
    check("the player's rating, rounded", hud.RatingOf(me), '1520')
    check("a half rounds up", hud.RatingOf(ally), '1501')
    check("a player the table does not hold counts 0", hud.RatingOf(enemy), '0')
    check("no name, no rating", hud.RatingOf(nil), nil)
    check("the board name: tag, name, rating", hud.BoardName(1), '[CLN] ' .. me .. ' [1520]')
    check("the board name without a tag", hud.BoardName(2), ally .. ' [1501]')
    hud.State.ratings = {}
    check("an empty Ratings shows nothing", hud.RatingOf(me), nil)
    check("so the board name is the tag and the name", hud.BoardName(1), '[CLN] ' .. me)
    hud.State.ratings = nil
    -- the division: the matchmaker's option, instead of the rating
    hud.State.divisions = { [me] = 'gold', [ally] = 'Silver', [enemy] = '' }
    check("a division, first letter in capitals", hud.RatingOf(me), 'Gold')
    check("an upper-case one stays", hud.RatingOf(ally), 'Silver')
    check("an empty division shows nothing", hud.RatingOf(enemy), nil)
    check("a player the table does not hold shows nothing", hud.RatingOf('Nobody'), nil)
    check("the board name with a division", hud.BoardName(1), '[CLN] ' .. me .. ' [Gold]')
    hud.State.divisions = { x = 'y' }
    hud.State.ratings = { [me] = 2000 }
    check("with divisions the rating is not shown", hud.RatingOf(me), nil)
    hud.State.divisions, hud.State.ratings = nil, nil
    local Prefs = import('/lua/user/prefs.lua')
    Prefs.SetOption('reforged_show_names', 2)
    check("Allies Only: an enemy has no rating after Player 3", hud.BoardName(3), 'Player 3')
    check("Allies Only: the player's own keeps it", hud.BoardName(1), '[CLN] ' .. me .. ' [1520]')
    Prefs.SetOption('reforged_show_names', 1)

    -- the line on the board
    local waited = 0
    while table.getn(hud.State.board or {}) < 2 and waited < 60 do WaitSeconds(0.5) waited = waited + 0.5 end
    local rows = hud.State.board or {}
    check("the board has two lines", table.getn(rows), 2)
    check("the player's line shows the rating", rows[1] and rows[1].shown, '[CLN] ' .. me .. ' [1520]')

    -- the ping: this game has one local client, whose ping is 0
    local real = moho64ui_NetworkStats()
    check("a local game has one client", table.getn(real), 1)
    check("nothing shown for a ping of 0", ping.Text(me), nil)
    ping.State.fake = {
        { name = me, ['local'] = true, connected = true, ping = 900 },
        { name = ally, ['local'] = false, connected = true, ping = 650 },
        { name = enemy, ['local'] = false, connected = true, ping = 80 },
        { name = 'Gone', ['local'] = false, connected = false, ping = 0 },
    }
    local text, color = ping.Text(ally)
    check("a ping above 500 is shown", text, '650 ms')
    check("amber below 1000", color, 'ffffc060')
    check("a ping at or below 500 shows nothing", ping.Text(enemy), nil)
    check("this program's own client shows nothing", ping.Text(me), nil)
    text = ping.Text('Gone')
    check("a client that is not connected shows lost", text, 'lost')
    ping.State.fake[2].ping = 1500
    text, color = ping.Text(ally)
    check("a ping past 1000 is red", color, 'ffff7a5a')
    ping.State.fake[2].ping = 500
    check("500 itself shows nothing", ping.Text(ally), nil)
    ping.State.fake[2].ping = 700
    WaitSeconds(2)
    rows = hud.State.board or {}
    check("the ally's board line carries its ping", rows[2] and rows[2].ping, '700 ms')
    check("the player's own line has none", rows[1] and rows[1].ping, nil)
    ping.State.fake = nil
    ping.State.byName = {}
    local polls = ping.State.polls
    WaitSeconds(3.5)
    check("the figures are asked for about once a second", ping.State.polls - polls >= 2 and ping.State.polls - polls <= 5, true)
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
