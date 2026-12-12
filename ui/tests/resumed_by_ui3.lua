-- [ui3] (ours, 2026-12-12; Q3-ui3, F-ui-089 and engine batch 4 E19) The Game Resumed banner names who resumed (our hooks of
-- /lua/UserSync.lua and /lua/ui/game/tabs.lua, /moho64ui/reforged/pauserules.lua). Run by work/ui3/checks/run_test_ui3.ps1
-- -Test resumed_by_ui3.lua -ThreeArmies; cheats on. The test game has the one human, so two command sources are stood in for
-- (SessionGetCommandSourceNames, SessionGetLocalCommandSource: "Commander" and "Other"), the program's own pause being real:
-- - the player pauses and resumes (the real resume is by the player's own source, which the program tells in Sync.ResumedBy);
--   at the moment the resume reaches the interface this player is "Other", so the banner is for another player's resume: it
--   says Game Resumed with the secondary line "By Commander";
-- - the same as the resumer itself (the local source is the resumer's): the banner has no second line, as the pause banner has
--   none for the one who paused;
-- With -Options 'ReforgedMode=vanilla': the game's own banner, no second line, and no Sync.ResumedBy.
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
    local rules = import('/moho64ui/reforged/pauserules.lua')
    local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
    local G = getfenv(0)
    local real = { names = G.SessionGetCommandSourceNames, source = G.SessionGetLocalCommandSource }
    local ann = import('/lua/ui/game/announcement.lua')
    local shown = {}
    local realAnnounce = ann.CreateAnnouncement
    ann.CreateAnnouncement = function(text, control, secondary)
        table.insert(shown, { text = text, secondary = secondary })
        return realAnnounce(text, control, secondary)
    end
    local localIs = 1
    G.SessionGetCommandSourceNames = function() return { 'Commander', 'Other' } end
    G.SessionGetLocalCommandSource = function() return localIs end
    LOG("TEST note: " .. (vanilla and "Vanilla" or "Reforged"))
    local function pause()
        SessionRequestPause()
        local waited = 0
        while not SessionIsPaused() and waited < 10 do WaitSeconds(0.25) waited = waited + 0.25 end
        WaitSeconds(1)
    end
    local function lastResumed()
        for i = table.getn(shown), 1, -1 do
            if string.find(tostring(shown[i].text), 'Resumed', 1, true) then return shown[i] end
        end
    end

    -- 1. another player's resume
    pause()
    check("paused", SessionIsPaused(), true)
    localIs = 1
    G.SessionResume()
    localIs = 2   -- (the resume reaches the interface as this player is the other one)
    WaitSeconds(2)
    check("resumed", SessionIsPaused(), false)
    local b = lastResumed()
    check("a Game Resumed banner was made", b ~= nil, true)
    if vanilla then
        check("Vanilla: no second line", b and b.secondary, false)
        check("Vanilla: nobody was named", rules.State.named, 0)
    else
        check("the banner names the resumer", b and b.secondary, "By Commander")
        check("one banner was named", rules.State.named, 1)
        check("the resumer is taken", rules.Resumer(), nil)
    end

    -- 2. the resumer's own banner
    local before = table.getn(shown)
    pause()
    localIs = 1
    G.SessionResume()
    WaitSeconds(2)
    b = lastResumed()
    check("a second banner was made", table.getn(shown) > before, true)
    check("the resumer's own banner has no second line", b and b.secondary, false)
    G.SessionGetCommandSourceNames, G.SessionGetLocalCommandSource = real.names, real.source
    ann.CreateAnnouncement = realAnnounce
    done()
end)
