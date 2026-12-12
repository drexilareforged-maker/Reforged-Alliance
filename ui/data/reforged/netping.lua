-- [ui3] (ours, 2026-12-12; Q3-ui3, ui.md F-ui-134, the ping display) A player's link to this program, for the score board's
-- lines (/moho64ui/reforged/hud.lua): the program's moho64ui_NetworkStats (engine batch 4, E20) gives every client's ping in
-- milliseconds and whether it is connected; a ping above Slow (500 ms) is shown on the player's line, as the lobby's slot
-- does, and a client that is no longer connected shows "lost". Nothing else is shown (the peers' addresses are not given
-- to the scripts at all). The figures are asked for at most once a second. Reforged games only (the board is ours); a game
-- that is not a network game has the one local client, whose ping is 0, so nothing shows.
Slow = 500      -- a ping above this (ms) is shown
Every = 1       -- seconds between two askings of the program
-- (for the tests: State.fake stands in for the program's list; polls counts the askings)
State = { at = nil, byName = {}, polls = 0, fake = nil }

local function Refresh()
    local now = GetSystemTimeSeconds()
    if State.at and now - State.at < Every and not State.fake then return end
    State.at = now
    local list = State.fake
    if not list and rawget(_G, 'moho64ui_NetworkStats') then
        State.polls = State.polls + 1
        local ok, got = pcall(moho64ui_NetworkStats)
        list = ok and got or nil
    end
    local by = {}
    for _, c in list or {} do
        if type(c) == 'table' and type(c.name) == 'string' and not c['local'] then by[c.name] = c end
    end
    State.byName = by
end

-- the text and colour for a player's line, or nil when the link is fine (or is this program's own)
function Text(nickname)
    if type(nickname) ~= 'string' then return nil end
    Refresh()
    local c = State.byName[nickname]
    if not c then return nil end
    if c.connected == false then return 'lost', 'ffff5a4a' end
    local ping = tonumber(c.ping) or 0
    if ping > Slow then
        return string.format('%d ms', math.floor(ping + 0.5)), ping > 2 * Slow and 'ffff7a5a' or 'ffffc060'
    end
    return nil
end
