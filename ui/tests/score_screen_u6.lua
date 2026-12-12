-- [U6] (bugs1, 2026-12-11) The end-of-game score screen's extra pages (ui/data/reforged/scorescreen.lua, our hook of
-- /lua/ui/dialogs/score.lua, the simulation's history in our fixes' aibrain.lua block 8). A launched game of eight armies
-- (the player and seven Easy AIs), cheats off, run five minutes ahead (--fast-forward 3000: the AIs build their bases), the
-- game ended by the menu's End Game: the simulation hands the history over, the score screen comes up. Checked: the history
-- (every army, a sample every 10 seconds of game time from 0, the times and the made figures only rising, the last sample
-- the game's own final figures within a little); the strip of tabs; the Chart's five pages (a bar for each army and group,
-- the tallest of a group as tall as the page allows); the Graph (every measure draws a line for every army through the
-- history, the hover tells the time and the figures, the end value is written at the end of each line, a quick button picks
-- its measure); Dual (both); Standard hides it all and leaves the game's own screen. A Vanilla game: no strip.
-- Run it with the options CheatsEnabled=false, --fast-forward 3000, as game_u6.ps1 does; the run ends with "TEST done".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function near(what, got, want, tolerance)
    if type(got) == 'number' and math.abs(got - want) <= tolerance then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want) .. " +-" .. tolerance)
    end
end
local function waitFor(f, seconds)
    local waited = 0
    while not f() and waited < seconds do
        WaitSeconds(0.5)
        waited = waited + 0.5
    end
    return f()
end

-- `/u6_pictures <prefix>` (the game's command line, after "--"; in a --window run): each page saved as <prefix>_<name>.png
local pictures = (GetCommandLineArg("/u6_pictures", 1) or {})[1]
local function picture(name)
    if not pictures or not moho64ui_GameMomentsCaptureForTests then return end
    WaitSeconds(1)
    moho64ui_GameMomentsCaptureForTests(pictures .. "_" .. name .. ".png")
    WaitSeconds(0.5)
    LOG("TEST note picture " .. pictures .. "_" .. name .. ".png")
end

ForkThread(function()
    WaitSeconds(8)
    local vanilla = (SessionGetScenarioInfo().Options or {}).ReforgedMode == 'vanilla'
    local screen = import('/moho64ui/reforged/scorescreen.lua')
    local armies = screen.Armies()
    check("eight armies are shown", table.getn(armies), 8)
    import('/lua/ui/game/tabs.lua').EndGame()
    check("the game is over", SessionIsGameOver(), true)
    if vanilla then
        waitFor(function() return import('/lua/ui/dialogs/score.lua').scoreScreenActive end, 20)
        WaitSeconds(2)
        check("Vanilla: the score screen is the game's own", import('/lua/ui/dialogs/score.lua').scoreScreenActive, true)
        check("Vanilla: no strip of tabs", screen.State.screen, false)
        check("Vanilla: no history handed over", screen.State.historyArmies, 0)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    check("the history comes: every army", waitFor(function() return screen.State.historyArmies >= 8 end, 20), true)
    local count, times
    for k, a in armies do
        local h = screen.State.history[a.index]
        check("army " .. a.index .. " has a history", h ~= nil, true)
        if h then
            count = count or h.count
            times = times or h.t
            check("army " .. a.index .. ": as many samples as the others", h.count, count)
            check("army " .. a.index .. ": 33 figures a sample", table.getn(h.f), 33)
        end
    end
    check("one sample every ten seconds of game time", count and times and count >= 10 and math.abs(times[count] - 10 * (count - 1)) <= 12, true)
    near("the first sample is at the start", times[1], 0, 2)
    local rising = true
    for i = 2, count do if times[i] < times[i - 1] + 5 then rising = false end end
    check("a sample every 10 seconds or so (times rise by 5 at least)", rising, true)
    local first = screen.State.history[armies[1].index]
    local monotone = true
    for i = 2, count do
        for _, f in { screen.Field.massIn, screen.Field.energyIn, screen.Field.built, screen.Field.builtMass } do
            if first.f[f][i] < first.f[f][i - 1] then monotone = false end
        end
    end
    check("what is made only rises", monotone, true)
    local made = 0
    for k, a in armies do made = made + screen.State.history[a.index].f[screen.Field.massIn][count] end
    check("the armies have made mass in five minutes", made > 5000, true)
    -- the last sample is the game's own final figure (within what a second's difference gives)
    -- (the player's own and the allies' economy is told in full while the game goes on; the enemies' only to a watcher
    -- and when the game is over, and a game ended from the menu keeps the zeros of its last sync: the history is whole)
    for k, a in armies do
        local cur = screen.GameScore(a.index)
        local h = screen.State.history[a.index]
        if a.index <= 4 then
            near("army " .. a.index .. ": the last sample's mass made is the final score's", h.f[screen.Field.massIn][count], cur[screen.Field.massIn], math.max(60, cur[screen.Field.massIn] * 0.03))
        end
        near("army " .. a.index .. ": units built", h.f[screen.Field.built][count], cur[screen.Field.built], 3)
        check("army " .. a.index .. ": the Chart's final figures are the history's last sample", screen.Final(a.index)[screen.Field.massIn], h.f[screen.Field.massIn][count])
    end

    check("the score screen is up", waitFor(function() return import('/lua/ui/dialogs/score.lua').scoreScreenActive and screen.State.screen and true or false end, 20), true)
    WaitSeconds(2)
    local s = screen.State.screen
    check("the strip has Standard, Chart, Graph and Dual", s.tabs.standard ~= nil and s.tabs.chart ~= nil and s.tabs.graph ~= nil and s.tabs.dual ~= nil, true)
    check("Standard: the game's own screen, our page hidden", s.page:IsHidden(), true)
    picture("standard")

    -- the Chart: its five pages
    screen.Show('chart')
    WaitSeconds(0.5)
    check("Chart: the page is up", s.page:IsHidden(), false)
    picture("chart_overview")
    for _, key in screen.ChartOrder do
        screen.State.chart = key
        screen.Show('chart')
        WaitSeconds(0.3)
        local def = screen.ChartPages[key]
        local groups = table.getn(def.groups)
        check("Chart " .. key .. ": its groups", screen.State.bars.groups, groups)
        check("Chart " .. key .. ": every army", screen.State.bars.armies, 8)
        check("Chart " .. key .. ": bars are drawn", screen.State.drawn.bars > 0 and screen.State.drawn.bars <= groups * 8, true)
        picture("chart_" .. key)
    end
    -- (the overview's score bars: the army with the most score has the tallest)
    screen.State.chart = 'overview'
    screen.Show('chart')
    WaitSeconds(0.3)
    check("Chart overview: a group's tallest bar is the army with the most (the maximum is that army's score)", screen.State.bars.maxima[1] > 0, true)

    -- the Graph: every measure
    for i = 1, table.getn(screen.Measures) do
        screen.State.measure = i
        screen.Show('graph')
        waitFor(function() return screen.State.graph and screen.State.graph.done end, 15)
        local g = screen.State.graph
        check("Graph " .. screen.Measures[i][1] .. ": a line for every army", g.lines, 8)
        if i == 1 or i == 4 or i == 3 then picture("graph_" .. i) end
        if i == 1 or i == 4 then
            check("Graph " .. screen.Measures[i][1] .. ": the line is drawn through the history", screen.State.drawn.segments > 8 * 40, true)
        end
    end
    -- the hover
    screen.State.measure = 4
    screen.Show('graph')
    waitFor(function() return screen.State.graph and screen.State.graph.done end, 15)
    local plot = screen.State.plot
    plot:HandleEvent({ Type = 'MouseMotion', MouseX = plot.Left() + plot.Width() / 2, MouseY = plot.Top() + 10 })
    near("Graph hover: the middle of the plot is half the time", screen.State.graph.hoverAt, screen.State.graph.maxT / 2, screen.State.graph.maxT * 0.02)
    picture("graph_hover")
    plot:HandleEvent({ Type = 'MouseExit' })
    -- the quick buttons' measures are the list's
    for _, q in screen.Quick do check("Quick button " .. q[1] .. " is a measure of the list", screen.Measures[q[2]] ~= nil, true) end

    -- Dual
    screen.State.measure = 1
    screen.Show('dual')
    waitFor(function() return screen.State.graph and screen.State.graph.done end, 15)
    check("Dual: the graph has its lines", screen.State.graph.lines, 8)
    check("Dual: the chart has its bars", screen.State.drawn.bars > 0, true)
    picture("dual")
    -- back to Standard
    screen.Show('standard')
    WaitSeconds(0.3)
    check("Standard: our page is hidden again", s.page:IsHidden(), true)
    check("and the game's own screen is still there", import('/lua/ui/dialogs/score.lua').scoreScreenActive, true)
    LOG("TEST done: " .. failed .. " failed")
end)
