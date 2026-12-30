-- [Q3-ui2] (2026-12-12) the network windows (/moho64ui/reforged/netstats.lua; ui.md F-ui-134, keys.md 13, the engine's
-- moho64ui_NetworkStats): the three key actions under the Interface heading, Reforged only; F9 on the network statistics in the
-- Hotbuild and Alternative presets, the other two on no key; the figures as text (bytes, rates, times) and each view's
-- table for made-up players (this PC, one with a link, one lost), with the totals, the note of a game with no network and
-- no address anywhere; the window opened by its key from the engine's own figures (one local player in this game), the
-- same key closing it, another key changing the view, the figures brought up to date while it is open (twice a second), the
-- X closing it. In a Vanilla game (-Options ReforgedMode=vanilla): none of the actions, and the keys do nothing.
-- Run by run_test58.ps1 -ThreeArmies -Callbacks. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is
-- "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

local Names = { 'reforged_network_stats', 'reforged_connection_details', 'reforged_bandwidth' }

ForkThread(function()
    WaitSeconds(5)
    local NS = import('/moho64ui/reforged/netstats.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
    local descriptions = import('/lua/keymap/keydescriptions.lua').keyDescriptions
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    local run = function(name)
        ConExecute('UI_Lua import("/moho64ui/reforged/netstats.lua").Run("' .. name .. '")')
        WaitSeconds(0.3)
    end

    -- 1. the actions
    check("3 actions", table.getn(NS.Actions), 3)
    if vanilla then
        local any = nil
        for _, n in Names do
            if actions[n] then any = n end
        end
        check("Vanilla: none of them in Key Bindings", any, nil)
        run('reforged_network_stats')
        check("Vanilla: the key opens nothing", NS.IsOpen(), false)
        check("Vanilla: no window", NS.Panel() and true or false, false)
        run('reforged_bandwidth')
        check("Vanilla: the other key opens nothing", NS.IsOpen(), false)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local wrong, noText = {}, {}
    for _, n in Names do
        local k = actions[n]
        if not k or k.category ~= 'ui' or not k.reforgedOnly then table.insert(wrong, n) end
        if not descriptions[n] then table.insert(noText, n) end
    end
    check("each a key action under Interface, Reforged only", table.concat(wrong, ','), '')
    check("each with a description", table.concat(noText, ','), '')
    local f9 = {}
    for preset, def in HK.Presets do
        for _, layer in { 'build', 'unit', 'orders' } do
            for k, a in def[layer] or {} do
                for _, n in Names do
                    if a == n then table.insert(f9, preset .. ' ' .. k .. ' ' .. a) end
                end
            end
        end
    end
    table.sort(f9)
    check("F9 opens the statistics in Hotbuild and Alternative only",
        table.concat(f9, ';'), 'alternative F9 reforged_network_stats;hotbuild F9 reforged_network_stats')

    -- 2. the figures as text
    check("500 bytes", NS.Bytes(500), "500 B")
    check("1.5 KB", NS.Bytes(1536), "1.5 KB")
    check("3 MB", NS.Bytes(3 * 1048576), "3.00 MB")
    check("rate 0", NS.Rate(0), "0 B/s")
    check("rate 20 KB/s", NS.Rate(20480), "20.0 KB/s")
    check("rate 2 MB/s", NS.Rate(2097152), "2.00 MB/s")
    check("45 ms", NS.Millis(45), "45 ms")
    check("1.5 s", NS.Millis(1500), "1.5 s")
    check("12 s", NS.Millis(12000), "12 s")

    -- 3. each view's table, for a game of three
    local fake = {
        { name = 'Alpha', uid = '1', ['local'] = true, connected = true, ping = 0, quiet = 0, protocol = '', bytesOut = 5000,
          bytesIn = 4000, packetsOut = 50, packetsIn = 40, resends = 0, rateOut = 1024, rateIn = 2048 },
        { name = 'Bravo', uid = '2', ['local'] = false, connected = true, ping = 45, quiet = 120, protocol = 'UDP',
          bytesOut = 1048576, bytesIn = 2097152, packetsOut = 1000, packetsIn = 2000, resends = 7, rateOut = 20480, rateIn = 5120 },
        { name = 'Charlie', uid = '3', ['local'] = false, connected = false, ping = 900, quiet = 15000, protocol = 'TCP',
          bytesOut = 100, bytesIn = 200, packetsOut = 3, packetsIn = 4, resends = 0, rateOut = 0, rateIn = 0 },
    }
    local t = NS.Table('reforged_network_stats', fake)
    check("statistics: title", t.title, "Network statistics")
    check("statistics: three rows", table.getn(t.rows), 3)
    check("statistics: the note says what PC speed is", string.find(t.note or '', '^PC speed: ') ~= nil, true)
    check("statistics: my row, no measure yet", table.concat(t.rows[1].cells, '|'), "Alpha|-|-|-|-|this PC|1.0 KB/s|2.0 KB/s")
    check("statistics: a player's row", table.concat(t.rows[2].cells, '|'), "Bravo|-|45 ms|120 ms|-|UDP|20.0 KB/s|5.0 KB/s")
    -- (sheet No. 111: who holds the game up)
    local asked = NS.Asked
    NS.Asked = function() return 0 end
    local function with(mine, his, quiet)
        fake[1].maxSP, fake[2].maxSP, fake[2].quiet = mine, his, quiet or 120
        return NS.Table('reforged_network_stats', fake)
    end
    t = with(12, 4)
    check("both fast enough: the note says what PC speed is", string.find(t.note, '^PC speed: ') ~= nil, true)
    check("their PC speeds", t.rows[1].cells[2] .. ' ' .. t.rows[2].cells[2], '+12 +4')
    t = with(12, -3)
    check("Bravo too slow: said", t.note, "Bravo holds the game at -3: their PC can't run it faster now.")
    check("Bravo's line yellow, mine not", t.rows[2].colour .. ' ' .. t.rows[1].colour, 'ffffd36b ffe8eef2')
    t = with(-4, -3)
    check("the slowest is named: this PC", t.note, "Your PC holds the game at -4: your PC can't run it faster now.")
    t = with(12, -3, 6000)
    check("silence comes first", t.note, "The game waits for Bravo: nothing heard for 6.0 s.")
    NS.Asked = function() return 10 end
    t = with(12, 4)
    check("asked for +10, one manages +4", t.note, "Bravo holds the game at +4: their PC can't run it faster now.")
    -- (TODO 294: whose link loses packets; the counts of eleven seconds, one more every half second)
    NS.Asked = function() return 0 end
    local function lossy(perMilleB, perMilleC, steps, c3)
        fake[1].maxSP, fake[2].maxSP, fake[2].quiet = 12, 4, 120
        local b, c = { out = 1000, again = 7 }, { out = 500, again = 0 }
        for i = 1, steps do
            b.out, b.again, c.out, c.again = b.out + 10, b.again + perMilleB / 100, c.out + 10, c.again + perMilleC / 100
            fake[2].packetsOut, fake[2].resends = b.out, b.again
            c3.packetsOut, c3.resends = c.out, c.again
            NS.Losses({ fake[1], fake[2], c3 })
        end
        local tt = NS.Table('reforged_network_stats', { fake[1], fake[2], c3 })
        NS.Close()
        fake[2].packetsOut, fake[2].resends = 1000, 7
        return tt
    end
    local function third() return { name = 'Delta', uid = '4', ['local'] = false, connected = true, ping = 60, quiet = 90, protocol = 'UDP', maxSP = 9 } end
    t = lossy(120, 10, 25, third())
    check("lost: Bravo 12%, Delta 1%, mine none", t.rows[2].cells[5] .. ' ' .. t.rows[3].cells[5] .. ' ' .. t.rows[1].cells[5], '12% 1% -')
    check("lost: Bravo is named", t.note, "The connection between you and Bravo loses packets: 12% in the last 10 seconds.")
    check("lost: Bravo's line yellow, Delta's not", t.rows[2].colour .. ' ' .. t.rows[3].colour, 'ffffd36b ffe8eef2')
    t = lossy(120, 200, 25, third())
    check("lost to everyone: this PC's own connection", t.note, "Packets get lost on the way to every player: likely your own connection.")
    t = lossy(20, 10, 25, third())
    check("a little lost: nobody named", string.find(t.note, '^PC speed: ') ~= nil, true)
    t = lossy(120, 10, 2, third())
    check("too few packets yet: no figure", t.rows[2].cells[5], '-')
    fake[2].lost = nil
    local tcp = third()
    tcp.protocol = 'TCP'
    t = lossy(0, 200, 25, tcp)
    check("a TCP link: no figure", t.rows[3].cells[5], '-')
    fake[2].lost = nil
    NS.Asked = asked
    fake[1].maxSP, fake[2].maxSP, fake[2].quiet = nil, nil, 120
    t = NS.Table('reforged_network_stats', fake)
    check("statistics: a lost player's colour", t.rows[3].colour, 'fff08080')
    check("statistics: a fine player's colour", t.rows[2].colour, 'ffe8eef2')
    t = NS.Table('reforged_connection_details', fake)
    check("details: a player's row", table.concat(t.rows[2].cells, '|'), "Bravo|connected|UDP|45 ms|120 ms|7|1000|2000")
    check("details: a lost player's state", t.rows[3].cells[2], "lost")
    check("details: my state", t.rows[1].cells[2], "you")
    t = NS.Table('reforged_bandwidth', fake)
    check("bandwidth: four rows with the totals", table.getn(t.rows), 4)
    check("bandwidth: a player's row", table.concat(t.rows[2].cells, '|'), "Bravo|20.0 KB/s|5.0 KB/s|1.00 MB|2.00 MB")
    check("bandwidth: the totals", table.concat(t.rows[4].cells, '|'), "All|21.0 KB/s|7.0 KB/s|1.00 MB|2.00 MB")
    local addresses = 0
    for _, n in Names do
        local tt = NS.Table(n, fake)
        for _, row in tt.rows do
            for _, cell in row.cells do
                if string.find(cell, "%d+%.%d+%.%d+%.%d+") or string.find(cell, ":%d%d%d+") then addresses = addresses + 1 end
            end
        end
    end
    check("no address in any view", addresses, 0)
    t = NS.Table('reforged_network_stats', { fake[1] })
    check("alone: a note of no network", t.note ~= nil, true)
    check("alone: one row", table.getn(t.rows), 1)
    check("an unknown view", NS.Table('nothing', fake), nil)

    -- 4. the window, from the engine's own figures (a game with no network: this player alone)
    check("closed at first", NS.IsOpen(), false)
    local live = moho64ui_NetworkStats()
    check("the engine gives one player here", table.getn(live), 1)
    run('reforged_network_stats')
    check("the key opens the window", NS.IsOpen(), true)
    check("the window's view", NS.State.mode, 'reforged_network_stats')
    check("the window exists", NS.Panel() and true or false, true)
    check("one row", NS.State.shown, 1)
    check("the row's player is this one", NS.State.rows[1][1], live[1].name ~= '' and live[1].name or '?')
    check("the note of no network", NS.State.note ~= nil, true)
    run('reforged_bandwidth')
    check("another key changes the view", NS.State.mode, 'reforged_bandwidth')
    check("the window stays open", NS.IsOpen(), true)
    check("the title follows", NS.State.title, "Bandwidth")
    run('reforged_bandwidth')
    check("the same key closes it", NS.IsOpen(), false)
    check("no window left", NS.Panel() and true or false, false)

    -- 5. a game of three: the window shows each row and follows the figures twice a second
    local saved = NS.Source
    local now = fake
    NS.Source = function() return now end
    run('reforged_connection_details')
    check("details: three rows", NS.State.shown, 3)
    local p = NS.Panel()
    check("details: the window's cell", p and p.cells[2][2]:GetText(), "connected")
    check("details: the lost player's cell", p and p.cells[3][2]:GetText(), "lost")
    run('reforged_connection_details')
    run('reforged_bandwidth')
    check("bandwidth: four rows in the window", NS.State.shown, 4)
    p = NS.Panel()
    check("bandwidth: Bravo sending", p and p.cells[2][2]:GetText(), "20.0 KB/s")
    local before = NS.State.refreshes
    now = {
        fake[1],
        { name = 'Bravo', uid = '2', ['local'] = false, connected = true, ping = 60, quiet = 10, protocol = 'UDP',
          bytesOut = 1048576, bytesIn = 2097152, packetsOut = 1000, packetsIn = 2000, resends = 7, rateOut = 40960, rateIn = 5120 },
        fake[3],
    }
    WaitSeconds(1.6)
    check("the window refreshed on its own", NS.State.refreshes > before, true)
    p = NS.Panel()
    check("bandwidth: Bravo sending, now", p and p.cells[2][2]:GetText(), "40.0 KB/s")
    -- a player gone: the window shrinks to the rows left
    now = { fake[1], fake[2] }
    WaitSeconds(1.2)
    check("a player gone: three rows with the totals", NS.State.shown, 3)
    p = NS.Panel()
    check("a player gone: the window rebuilt", p and table.getn(p.cells), 3)
    -- the X closes it
    p.closeButton:HandleEvent({ Type = 'ButtonPress', Modifiers = {} })
    check("the X closes the window", NS.IsOpen(), false)
    check("no window left after the X", NS.Panel() and true or false, false)
    NS.Source = saved
    -- F11 (the original's connectivity window's key) opens the statistics in a game with other players, and closes them; alone it does nothing, as always
    local map = import('/lua/keymap/keymapper.lua').GetKeyMappings and import('/lua/keymap/keymapper.lua').GetCurrentKeyMap() or {}
    check("F11 is still the connectivity key", map['F11'] == nil or map['F11'] == 'toggle_disconnect_screen', true)
    local conn = import('/lua/ui/game/connectivity.lua')
    conn.CreateUI()
    WaitSeconds(0.3)
    check("F11 alone: nothing", NS.IsOpen(), false)
    LOG("TEST done: " .. failed .. " failed")
end)
