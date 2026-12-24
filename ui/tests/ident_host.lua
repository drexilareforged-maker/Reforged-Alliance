-- [differs] (2026-12-23, TODO 53) Whom the direct lobby's version check names (sc64_direct.lua DifferLines): the host when only
-- the host's game is another, players with the same other game in one sentence. A front-end test (--stage setup --lua, --frames 2).
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function Has(text, part) return text ~= nil and string.find(text, part, 1, true) ~= nil end
local direct = import('/moho64ui/lua/sc64_direct.lua')
local function Game(code, lua, extra)
    local s = { { name = "gamedata/env.scd", id = "01", files = 5 }, { name = "gamedata/lua.scd", id = lua, files = 9 } }
    if extra then table.insert(s, { name = extra, id = "05", files = 2 }) end
    return { program = "p", ours = "o", code = code, sources = s }
end
local good, other, third = Game("c1", "02"), Game("c2", "99"), Game("c3", "02", "gamedata/foo.scd")
local function Lines(mine, people)
    local about
    local out = direct.FitForTests(function(level)
        local lines
        lines, about = direct.DifferLinesForTests(mine, people, level)
        return lines
    end)
    LOG("TEST note: " .. table.concat(out, " "))
    return out, about
end
local function P(name, identity) return { name = name, identity = identity } end
local l, about = Lines(other, { P("Alpha", good), P("Bravo", good), P("Charlie", good) })
check("only the host's game is another: one line", table.getn(l), 1)
check("it names the host", Has(l[1], "The host's game differs from everyone else's: the game code"), true)
check("with the archive", Has(l[1], "gamedata/lua.scd differs"), true)
check("and what to do", Has(l[1], "Verify"), true)
check("no player is blamed", Has(l[1], "Alpha"), false)
check("the players' maps are not asked about then", about.Alpha and about.Bravo and about.Charlie, true)
l = Lines(third, { P("Alpha", good), P("Bravo", good) })
check("the host's extra archive is told as extra", Has(l[1], "extra: gamedata/foo.scd"), true)
l, about = Lines(good, { P("Alpha", good), P("Bravo", other), P("Charlie", other) })
check("two with the same other game: one line", table.getn(l), 1)
check("both named", Has(l[1], "Bravo, Charlie's game differs from the host's"), true)
check("the third is not", about.Alpha, nil)
l = Lines(good, { P("Alpha", third), P("Bravo", other) })
check("two different games: two lines", table.getn(l), 2)
check("both named, each with what to do", Has(table.concat(l, " "), "Alpha") and Has(table.concat(l, " "), "Bravo") and Has(table.concat(l, " "), "Delete") and Has(table.concat(l, " "), "Verify"), true)
l = Lines(other, { P("Alpha", good) })
check("one other player only: that player's differs from the host's, as before", Has(l[1], "Alpha's game differs from the host's"), true)
check("alike: nothing", table.getn(Lines(good, { P("Alpha", good), P("Bravo", good) })), 0)
l = Lines(good, { P("Alpha", nil), P("Bravo", nil) })
check("no identity from them: the host is not blamed", Has(table.concat(l, " "), "The host's game"), false)
LOG("TEST done: " .. failed .. " failed")
ExitApplication()
