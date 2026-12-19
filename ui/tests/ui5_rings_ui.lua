-- ui5 (2026-12-19, PR-130) the coverage ring of a radar, sonar or omni being placed gets a bright colour and a thicker line while
-- the placing mode lasts (/moho64ui/reforged/placerings.lua), and the game's values come back. Vanilla: untouched. Run as the game of
-- tools/reforged_tests.ps1.
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what)
    else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
ForkThread(function()
    WaitSeconds(5)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local P = import('/moho64ui/reforged/placerings.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local params = import('/lua/ui/game/rangeoverlayparams.lua').RangeOverlayParams
    local cdr = GetArmyAvatars()[1]
    SelectUnits({ cdr })
    WaitSeconds(1)
    local function last(name) local l = P.Last and P.Last[name] return l and (l[1] .. ' ' .. l[2] .. ' ' .. l[3]) or 'none' end
    local function game(name) return params[name].NormalColor .. ' ' .. params[name].Outer[1] .. ' ' .. params[name].Outer[2] end
    CM.StartCommandMode('build', { name = 'ueb3101' })
    WaitSeconds(0.5)
    if vanilla then
        check('Vanilla: radar placing leaves the colours alone', P.Active, false)
    else
        check('Reforged: radar placing makes the rings bright', P.Active, true)
        check('Radar ring bright and thicker', last('Radar'), '0030e0ff ' .. (params.Radar.Outer[1] * 4) .. ' ' .. (params.Radar.Outer[2] * 4))
        check('Sonar bright too', string.sub(last('Sonar'), 1, 8), '0070ff30')
        check('Omni bright too', string.sub(last('Omni'), 1, 8), '00ff5050')
        CM.EndCommandMode(true)
        WaitSeconds(0.2)
        check('the end puts the game\'s colours back', last('Radar'), game('Radar'))
        check('inactive after the end', P.Active, false)
        -- a sonar, an omni
        CM.StartCommandMode('build', { name = 'ueb3102' })
        check('sonar placing: bright', P.Active, true)
        CM.StartCommandMode('build', { name = 'ueb3104' })
        check('omni placing after a sonar: still bright', P.Active, true)
        CM.EndCommandMode(true)
        check('omni end: back', last('Omni'), game('Omni'))
        -- a building with no sensor, an order mode
        CM.StartCommandMode('build', { name = 'ueb2301' })
        check('a point defence: no bright rings', P.Active, false)
        CM.EndCommandMode(true)
        CM.StartCommandMode('order', { name = 'RULEUCC_Move' })
        check('an order mode: no bright rings', P.Active, false)
        CM.EndCommandMode(true)
        -- a radar then a point defence directly: the first ends, the second does not start them
        CM.StartCommandMode('build', { name = 'ueb3101' })
        CM.StartCommandMode('build', { name = 'ueb2301' })
        check('radar then a defence: back to the game\'s', last('Radar'), game('Radar'))
        CM.EndCommandMode(true)
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
