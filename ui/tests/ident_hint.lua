-- (PR-152, 2026-12-19) What to do when the version check says the game code differs. identity_diff.lua's Hint, the direct lobby's
-- sentence (sc64_direct.lua) and the original lobby's hook (SC64VersionCheck.Hint). A front-end test (--stage setup --lua <this
-- file> --frames 2); the lists of sources are made up here, as ui/tests/ident_sources.lua does for the comparison itself.
--   1. the hint appears for an extra archive, a missing one, a changed stock archive (lua.scd) and a mod's archive that differs
--      on both PCs, in English then Russian, and says the right thing (remove / the store's file check);
--   2. it does not appear when the lists agree, when there are no lists, when the difference is not in a gamedata archive, and
--      when only the program or our scripts differ (the code is the same);
--   3. 'long' names Reforged's Unit cap option only for an archive with "cap" in its name;
--   4. the direct lobby's line for the case in the report (a unit cap mod: three extra archives and a changed lua.scd) holds the
--      hint in English and Russian and is no longer than 290 characters, at the longest names, with one player and with three.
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
local function Has(text, part) return text ~= nil and string.find(text, part, 1, true) ~= nil end
local function Chars(text)
    local _, marks = string.gsub(text, "[\128-\191]", "")
    return string.len(text) - marks
end
local function Cyrillic(text) return text ~= nil and string.find(text, "[\208\209]") ~= nil end

local function Src(name, id, files) return { name = name, id = id, files = files } end
local function With(list, code) return { sources = list, program = "p", code = code or "c2", ours = "o" } end
local mine = With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "02", 9), Src("gamedata/units.scd", "03", 7) }, "c1")
local D = import('/moho64ui/lua/identity_diff.lua')
local direct = import('/moho64ui/lua/sc64_direct.lua')

local extra = With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/foo.scd", "04", 1), Src("gamedata/lua.scd", "02", 9), Src("gamedata/units.scd", "03", 7) })
local missing = With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/units.scd", "03", 7) })
local changed = With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "99", 9), Src("gamedata/units.scd", "03", 7) })

-- 1. the three kinds
local h = D.Hint(mine, extra)
check("extra archive: a hint", h ~= nil, true)
check("extra archive: names the gamedata folder, in English", Has(h, "gamedata folder") and Has(h, "delete"), true)
check("extra archive: and in Russian", Cyrillic(h) and Has(h, "папки gamedata"), true)
check("extra archive: says the mod came from a copy into the game's folder", Has(h, "mod was copied into the game's folder"), true)
check("extra archive: no store check named", Has(h, "Verify"), false)
h = D.Hint(mine, missing)
check("missing archive: the PC that has it removes it", Has(h, "gamedata folder") and Has(h, "delete"), true)
h = D.Hint(mine, changed)
check("changed lua.scd: a hint", h ~= nil, true)
check("changed lua.scd: the store's file check, Steam and GOG", Has(h, "Verify integrity of game files") and Has(h, "GOG Galaxy: Verify / Repair"), true)
check("changed lua.scd: in Russian too", Cyrillic(h) and Has(h, "проверка файлов в магазине"), true)
check("changed lua.scd: not told to delete anything", Has(h, "delete"), false)
local modsame = With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "02", 9), Src("gamedata/zz_mod.scd", "05", 3) })
local modother = With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "02", 9), Src("gamedata/zz_mod.scd", "06", 3) })
check("a mod's archive that differs on both PCs is removed, not repaired", Has(D.Hint(modsame, modother), "delete") and not Has(D.Hint(modsame, modother), "Verify"), true)
local both = With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/01_UnitCap_Incr.scd", "07", 1), Src("gamedata/lua.scd", "99", 9), Src("gamedata/units.scd", "03", 7) })
h = D.Hint(mine, both)
check("extra and changed: both said", Has(h, "delete") and Has(h, "Verify integrity of game files"), true)
check("the sizes: long, short and tiny all there, shorter each", Chars(D.Hint(mine, both, 'long')) > Chars(D.Hint(mine, both, 'short')) and Chars(D.Hint(mine, both, 'short')) > Chars(D.Hint(mine, both, 'tiny')), true)
check("tiny still names the gamedata folder and the file check", Has(D.Hint(mine, both, 'tiny'), "gamedata") and Has(D.Hint(mine, both, 'tiny'), "Verify game files"), true)
check("an unknown size: nothing", D.Hint(mine, both, 'huge'), nil)

-- 2. nothing to say
check("alike: no hint", D.Hint(mine, With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "02", 9), Src("gamedata/units.scd", "03", 7) })), nil)
check("an older game (no sources): no hint", D.Hint(mine, { code = "x" }), nil)
check("a loose folder only: no hint", D.Hint(mine, With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "02", 9), Src("gamedata/units.scd", "03", 7), Src("forged alliance/units", "08", 2) })), nil)
check("an archive outside gamedata only: no hint", D.Hint(mine, With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "02", 9), Src("gamedata/units.scd", "03", 7), Src("maps/x.scd", "08", 2) })), nil)
check("a folder name that only looks like an archive: no hint", D.Hint(mine, With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "02", 9), Src("gamedata/units.scd", "03", 7), Src("gamedata/sub/x.scd", "08", 2) })), nil)

-- 3. the Unit cap option, long form only, and only for a name with "cap" in it
check("a cap mod: the long hint names Reforged's Unit cap option", Has(D.Hint(mine, both, 'long'), "Reforged has its own Unit cap option in the lobby"), true)
check("a cap mod: in Russian", Has(D.Hint(mine, both, 'long'), "параметр «Лимит юнитов»"), true)
check("a cap mod: in the short and tiny forms too, in both languages", Has(D.Hint(mine, both, 'short'), "lobby Unit cap option") and Has(D.Hint(mine, both, 'tiny'), "lobby Unit cap option") and Has(D.Hint(mine, both, 'tiny'), "«Лимит юнитов»"), true)
check("a cap mod's tiny hint: the three sentences", Has(D.Hint(mine, both, 'tiny'), "Delete the mod's .scd from gamedata. Verify game files (Steam/GOG). Reforged has a lobby Unit cap option. /"), true)
check("another extra archive: no word of a Unit cap, in any size", Has(D.Hint(mine, extra, 'long'), "Unit cap") or Has(D.Hint(mine, extra, 'short'), "Unit cap") or Has(D.Hint(mine, extra, 'tiny'), "Unit cap"), false)
check("a changed stock archive: no word of a Unit cap", Has(D.Hint(mine, changed, 'long'), "Unit cap"), false)

-- 4. the direct lobby's line
local function Line(name, theirs, a)
    local out = direct.FitForTests(function(level)
        local s = direct.SentenceForTests(name, a or mine, theirs, level)
        return { s }
    end)
    return out[1]
end
local capcase = With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/01_UnitCap_Incr_a.scd", "07", 1), Src("gamedata/01_UnitCap_Incr_b.scd", "08", 1),
    Src("gamedata/01_UnitCap_Incr_c.scd", "09", 1), Src("gamedata/lua.scd", "99", 9), Src("gamedata/units.scd", "03", 7) })
local line = Line("PlayerNameTwenty20ch", capcase)
LOG("TEST note: the line for the report's case (" .. Chars(line) .. " characters): " .. line)
check("the report's case: under 290 characters", Chars(line) <= 290, true)
check("the report's case: names the player and the game code", Has(line, "PlayerNameTwenty20ch's game differs from the host's: the game code"), true)
check("the report's case: has a fix in English", Has(line, "gamedata") and (Has(line, "Delete") or Has(line, "delete")) and Has(line, "Verify"), true)
check("the report's case: and in Russian", Cyrillic(line) and Has(line, "gamedata"), true)
check("the report's case: the Unit cap option is named, in both languages", Has(line, "Unit cap option") and Has(line, "Лимит юнитов"), true)
check("the report's case: no longer the bare sentence", Has(line, "Everyone needs the same version"), false)
local onlyextra = Line("Nine", extra)
LOG("TEST note: one extra archive (" .. Chars(onlyextra) .. " characters): " .. onlyextra)
check("one extra archive: the archive and the fix are both in the line", Has(onlyextra, "extra: gamedata/foo.scd") and Has(onlyextra, "gamedata folder"), true)
check("one extra archive: under 290", Chars(onlyextra) <= 290, true)
local onlychanged = Line("Nine", changed)
LOG("TEST note: lua.scd changed (" .. Chars(onlychanged) .. " characters): " .. onlychanged)
check("changed lua.scd: names the archive and the store's file check", Has(onlychanged, "gamedata/lua.scd differs") and Has(onlychanged, "Verify"), true)
check("changed lua.scd: in Russian", Has(onlychanged, "отличается") and Cyrillic(onlychanged), true)
check("changed lua.scd: under 290", Chars(onlychanged) <= 290, true)
-- three players
local three = direct.FitForTests(function(level)
    local out = {}
    for _, n in { "Alpha", "Bravo", "Charlie" } do table.insert(out, direct.SentenceForTests(n, mine, capcase, level)) end
    return out
end)
local text = table.concat(three, " ")
LOG("TEST note: three such players (" .. Chars(text) .. " characters): " .. text)
check("three players: under 290 characters, or the last level (no hint) and nothing worse than before", Chars(text) <= 290 or not Has(text, "Delete"), true)
check("three players: all three named", Has(text, "Alpha") and Has(text, "Bravo") and Has(text, "Charlie"), true)
-- not for the program or our scripts
local prog = With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "02", 9), Src("gamedata/units.scd", "03", 7) }, "c1")
prog.program = "other"
local sentence = direct.SentenceForTests("Nine", mine, prog, { detail = true, hint = 'long' })
check("only the program differs: the old sentence, no hint", sentence, "Nine's game differs from the host's: the program. Everyone needs the same version.")
local ours = With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "02", 9), Src("gamedata/units.scd", "03", 7) }, "c1")
ours.ours = "other"
sentence = direct.SentenceForTests("Nine", mine, ours, { detail = true, hint = 'long' })
check("only our scripts differ: the old sentence, no hint", sentence, "Nine's game differs from the host's: our scripts. Everyone needs the same version.")
local alike = With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "02", 9), Src("gamedata/units.scd", "03", 7) }, "c1")
check("an alike copy: nothing said", direct.SentenceForTests("Nine", mine, alike, { detail = true, hint = 'long' }), nil)
check("no hint when the code is the same, whatever the lists say", direct.HintForTests(mine, With({ Src("gamedata/foo.scd", "01", 1) }, "c1"), 'long'), nil)
local old = direct.SentenceForTests("Nine", mine, changed, { detail = true, hint = false })
check("without a hint level: the old sentence, with the detail", old, "Nine's game differs from the host's: the game code [gamedata/lua.scd differs / gamedata/lua.scd отличается]. Everyone needs the same version.")
-- the sentence of the one with program AND code differences carries the hint for the code part only
local mixed = With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "99", 9), Src("gamedata/units.scd", "03", 7) })
mixed.program = "other"
check("program and code differ: the hint is for the code", Has(direct.SentenceForTests("Nine", mine, mixed, { detail = true, hint = 'short' }), "Verify integrity"), true)

-- the original lobby's hook
local lobby = import('/lua/ui/lobby/lobby.lua')
local V = lobby.SC64VersionCheck
check("the lobby's version check is there", type(V), 'table')
if type(V) == 'table' then
    check("the lobby: a hint for a changed lua.scd", Has(V.Hint(mine, changed), "Verify integrity of game files"), true)
    check("the lobby: a hint for an extra archive, in Russian too", Has(V.Hint(mine, extra), "delete") and Cyrillic(V.Hint(mine, extra)), true)
    check("the lobby: none when the code is the same", V.Hint(mine, With({ Src("gamedata/foo.scd", "01", 1) }, "c1")), nil)
    check("the lobby: none for no identity", V.Hint(nil, changed), nil)
    check("the lobby: none for an older game", V.Hint(mine, { code = "x" }), nil)
    check("the lobby: the long form (the chat has room)", V.Hint(mine, both), D.Hint(mine, both, 'long'))
    check("the lobby: its own difference line is as before", V.Differs(mine, changed), "the game's files [gamedata/lua.scd differs / gamedata/lua.scd отличается]")
end
LOG("TEST done: " .. failed .. " failed")
ExitApplication()
