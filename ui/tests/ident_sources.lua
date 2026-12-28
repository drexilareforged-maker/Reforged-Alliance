-- [supcom-fork] (PR-81, 2026-12-18) The lobby's version check names the archive that differs: two programs on loopback, each
-- with its own copy of the game's file list (the runner gives the joiner another --init, with an archive of its own made
-- for the test: tools in D:\sc64-build\gamecode\tools). The hook of the lobby in use (the original's: stock/hook) says,
-- after "the game's files" / "the game code", which archive is on one side only or has other contents, in English and
-- Russian; copies that are alike say nothing and the host's launch has no problem.
-- Globals in front of this file (the runner writes them): ISRC_ROLE = 'host' | 'join'; ISRC_NAME = the source that must be
-- named in the lobby's lines (the chat's, or the launch problems) and ISRC_KIND = 'differs' | 'extra' | 'missing', how;
-- both '' when the copies are alike.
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
local function WaitFor(cond, seconds)
    local deadline = moho64ui_WallSeconds() + seconds
    while not cond() and moho64ui_WallSeconds() < deadline do WaitFrames(1) end
    return cond()
end
local function Find(lists, text)
    for _, list in lists do
        for _, l in list or {} do
            if string.find(l, text, 1, true) then return l end
        end
    end
end
local ROLE = rawget(_G, 'ISRC_ROLE') or 'host'
local NAME = rawget(_G, 'ISRC_NAME') or ''
local KIND = rawget(_G, 'ISRC_KIND') or ''
local EXPECT, EXPECT_RU = '', ''
if KIND == 'differs' then
    EXPECT, EXPECT_RU = NAME .. " differs", NAME .. " отличается"
elseif KIND == 'extra' then
    EXPECT, EXPECT_RU = "extra: " .. NAME, "лишнее: " .. NAME
elseif KIND == 'missing' then
    EXPECT, EXPECT_RU = "missing: " .. NAME, "нет: " .. NAME
end
local function Chars(text)  -- (UTF-8 characters: the chat's limit counts these)
    local _, marks = string.gsub(text, "[\128-\191]", "")
    return string.len(text) - marks
end
ForkThread(function()
    local stop = moho64ui_WallSeconds() + 120
    while moho64ui_WallSeconds() < stop do WaitFrames(1) end
    LOG("TEST FAIL the run took over two minutes")
    LOG("TEST done: hung")
    ExitApplication()
end)

-- the comparison itself, on lists made up here (every case of identity_diff.lua), and the direct lobby's line
local function Src(name, id, files) return { name = name, id = id, files = files } end
local D = import('/moho64ui/lua/identity_diff.lua')
local base = { sources = { Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "02", 9), Src("gamedata/units.scd", "03", 7) } }
local function With(list) return { sources = list } end
check("alike: nothing to say", D.Detail(base, With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "02", 9), Src("gamedata/units.scd", "03", 7) })), nil)
check("an older game (no sources): nothing to say", D.Detail(base, { code = "x" }), nil)
check("one archive with other contents", D.Detail(base, With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "99", 9), Src("gamedata/units.scd", "03", 7) })),
    "gamedata/lua.scd differs / gamedata/lua.scd отличается")
check("one archive with other files only", D.Detail(base, With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "02", 10), Src("gamedata/units.scd", "03", 7) })),
    "gamedata/lua.scd differs / gamedata/lua.scd отличается")
check("an extra archive", D.Detail(base, With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/foo.scd", "04", 1), Src("gamedata/lua.scd", "02", 9), Src("gamedata/units.scd", "03", 7) })),
    "extra: gamedata/foo.scd / лишнее: gamedata/foo.scd")
check("a missing archive", D.Detail(base, With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/units.scd", "03", 7) })),
    "missing: gamedata/lua.scd / нет: gamedata/lua.scd")
local many = D.Detail(base, With({ Src("gamedata/a.scd", "1", 1), Src("gamedata/b.scd", "1", 1), Src("gamedata/c.scd", "1", 1) }))
check("many (3 extra, 3 missing): two named, the rest counted, in both languages", many,
    "extra: gamedata/a.scd; extra: gamedata/b.scd +4 / лишнее: gamedata/a.scd; лишнее: gamedata/b.scd +4")
local long = D.Detail(base, With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/" .. string.rep("ж", 30) .. ".scd", "04", 1), Src("gamedata/lua.scd", "02", 9), Src("gamedata/units.scd", "03", 7) })) or ""
local function ValidUtf8(text)  -- (a lead byte is followed by its continuation bytes, nothing else)
    local i, n = 1, string.len(text)
    while i <= n do
        local c = string.byte(text, i)
        local more = c >= 240 and 3 or c >= 224 and 2 or c >= 192 and 1 or 0
        if c >= 128 and c < 192 then return false end
        for k = 1, more do
            local d = string.byte(text, i + k)
            if not d or d < 128 or d >= 192 then return false end
        end
        i = i + 1 + more
    end
    return true
end
check("a long name is cut with '..', inside no character", string.find(long, "..", 1, true) ~= nil and ValidUtf8(long), true)
local theirs = With({ Src("gamedata/env.scd", "01", 5), Src("gamedata/lua.scd", "99", 9), Src("gamedata/units.scd", "03", 7) })
base.program, base.code, base.ours = "p", "c1", "o"
theirs.program, theirs.code, theirs.ours = "p", "c2", "o"
local direct = import('/moho64ui/lua/sc64_direct.lua')
check("the direct lobby's line names the archive", direct.DiffersForTests(base, theirs),
    "the game code [gamedata/lua.scd differs / gamedata/lua.scd отличается]")
check("and, plain, as before", direct.DiffersForTests(base, theirs, true), "the game code")
theirs.code = "c1"
check("the direct lobby says nothing for alike copies", direct.DiffersForTests(base, theirs), nil)
local lobby = import('/lua/ui/lobby/lobby.lua')
if ROLE == 'host' then
    lobby.CreateLobby('UDP', 16131, 'Host', nil, nil, GetFrame(0), function() end)
    lobby.HostGame('Version check', '/maps/scmp_009/scmp_009_scenario.lua', false)
end
local V = lobby.SC64VersionCheck
ForkThread(function()
    if ROLE == 'join' then
        WaitFor(function() return false end, 2)  -- (the host's program listens by then)
        lobby.CreateLobby('UDP', 0, 'Joiner', nil, nil, GetFrame(0), function() end)
        lobby.JoinGame('127.0.0.1:16131', false)
        V = lobby.SC64VersionCheck
    end
    check("our version check is there", type(V), 'table')
    check("our identity is made", WaitFor(function() return moho64ui_GameIdentity() ~= nil end, 90), true)
    local mine = moho64ui_GameIdentity() or {}
    local names = {}
    for _, s in mine.sources or {} do table.insert(names, tostring(s.name) .. "=" .. tostring(s.files)) end
    LOG("TEST note: this copy's code " .. tostring(mine.code) .. ", " .. table.getn(names) .. " sources: " .. table.concat(names, "; "))
    check("it lists its sources", table.getn(names) > 0, true)
    local lua_scd = false
    -- ([uifiles] the scripts' archive comes by its folders; the interface's own files are not counted)
    local skins = false
    for _, s in mine.sources or {} do
        if s.name == "gamedata/lua.scd/ai" then lua_scd = s end
        if s.name == "gamedata/lua.scd/skins" or s.name == "gamedata/lua.scd/keymap" then skins = true end
    end
    check("gamedata/lua.scd/ai is one of them, with files and a hash", lua_scd and lua_scd.files > 50 and string.len(tostring(lua_scd.id)) == 16, true)
    check("the interface's files are not among them", skins, false)
    local function Other()
        for _, p in V.peers do if p.identity then return p end end
    end
    check("the other copy's identity comes", WaitFor(function() return Other() ~= nil end, 60), true)
    check("it carries its sources", type((Other() or { identity = {} }).identity.sources), 'table')
    local problems = {}
    if ROLE == 'host' then
        check("the joiner's map and mods come", WaitFor(function() return Other().content ~= nil end, 60), true)
        check("the joiner has a slot, and the check sees it", WaitFor(function()
            local _, others = V.LaunchProblems()
            return others == 1
        end, 30), true)
        problems = V.LaunchProblems()
        for _, p in problems do LOG("TEST note: launch problem: " .. p) end
    end
    WaitFor(function() return false end, 3)  -- (the chat's lines: ours is made at once, the other's own answer may follow)
    for _, l in V.said do LOG("TEST note: said: " .. l) end
    if EXPECT == '' then
        check("alike: nothing is said about a different version", Find({ V.said }, "different version"), nil)
        check("alike: the launch has no problem", table.getn(problems), 0)
        check("alike: no fix is offered (PR-152)", Find({ V.said }, "gamedata folder") == nil and Find({ V.said }, "Verify integrity") == nil, true)
    else
        -- (PR-152) the chat's next line says what to do: an extra or missing archive is deleted from the game's gamedata folder, a changed
        -- stock archive is repaired by the store's file check; in English then Russian
        local fix = KIND == 'differs' and "Verify integrity of game files" or "gamedata folder"
        local hint = Find({ V.said }, fix)
        check("the chat says what to do (" .. fix .. ")", hint ~= nil, true)
        check("and says it in Russian too", hint ~= nil and string.find(hint, "[\208\209]") ~= nil, true)
        check("the fix is not in the launch problem (its 200 characters stay as they were)", Find({ problems }, fix), nil)
        local line = Find({ V.said, problems }, EXPECT)
        check("the line names what differs (" .. EXPECT .. ")", line ~= nil, true)
        check("and says it in Russian (" .. EXPECT_RU .. ")", line ~= nil and string.find(line, EXPECT_RU, 1, true) ~= nil, true)
        check("and says the game's files differ", line ~= nil and (string.find(line, "game code", 1, true) ~= nil or string.find(line, "game's files", 1, true) ~= nil), true)
        if ROLE == 'host' then
            check("the launch is refused", Find({ problems }, EXPECT) ~= nil, true)
            check("one problem only", table.getn(problems), 1)
            LOG("TEST note: the problem is " .. Chars(problems[1] or "") .. " characters long")
            check("the problem is under 200 characters (the direct lobby's chat line is 300 for all its problems)", Chars(problems[1] or "") < 200, true)
        end
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
