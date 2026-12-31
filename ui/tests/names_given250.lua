-- (ours, 2026-12-29; TODO 250) A commander handed to another army; "Show Player Names: Allies Only" in the unit panel's owner line, in the
-- game's own score list and on a handed commander; an enemy's bar and name while the mouse is over it.
-- run.sh ... names_given250 "ReforgedMode=reforged;FogOfWar=none;Victory=sandbox" -ThreeArmies (its simulation half: names_given250_sim.lua).
import('/lua/user/prefs.lua').SetOption('reforged_score_table', 'two')  -- (this test reads the two tables' lines; the one: scoretable298.lua)
ForkThread(function()
    local PICS = 'D:/sc64-build/r107/h/out/name-pics/'
    local failed = 0
    local function check(what, got, want)
        if got == want then LOG("TEST ok   " .. what .. ": " .. tostring(got))
        else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
    end
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    WaitSeconds(7)
    local Prefs = import('/lua/user/prefs.lua')
    local tag = 'given-' .. (vanilla and 'vanilla-' or '') .. (GetCommandLineArg('/tag', 1) or { 'x' })[1]
    local UV = import('/lua/ui/game/unitview.lua')
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local names = {}
    for a, info in GetArmiesTable().armiesTable do names[a] = info.nickname end
    local function first(a, skip)
        for k = 0, 40 do
            local u = GetUnitById((a - 1) * 1048576 + k)
            if u and not u:IsDead() and u:IsInCategory('COMMAND') and k ~= skip then return u end
        end
    end
    local function look(u, pic, dist)
        SelectUnits(nil)
        GetCamera('WorldCamera'):SnapTo(u:GetPosition(), { 3.1415927, 1.2, 0 }, dist or 40) WaitSeconds(1)
        local s = view:Project(u:GetPosition()) moho64ui_MouseMove(s.x, s.y - 8) WaitSeconds(0.7)
        if pic then moho64ui_CaptureForTests(PICS .. tag .. '-' .. pic .. '.png') WaitSeconds(0.5) end
        if UV.controls.bg:IsHidden() then return 'hidden', 'hidden' end
        local owner = UV.controls.statGroups[1]
        return UV.controls.name:GetText(), owner.icon:IsHidden() and 'hidden' or owner.value:GetText()
    end
    local function line(a)
        for _, l in import('/lua/ui/game/score.lua').controls.armyLines do if l.armyID == a then return l.name:GetText() end end
    end
    local function mode(v) Prefs.SetOption('reforged_show_names', v) WaitSeconds(2.5) end
    local hidden = vanilla and names[3] or 'Player 3'

    -- the enemy's own commander: bar and name under the mouse, and neither beside it
    local _, owner = look(first(3), 'hover-on')
    if not vanilla then check("On: the panel's owner line of the enemy", owner, names[3]) end  -- (Vanilla's panel has the enemy's mass there)
    check("On: the score list's line of the enemy", line(3), names[3])
    moho64ui_MouseMove(300, 300) WaitSeconds(0.7)
    moho64ui_CaptureForTests(PICS .. tag .. '-hover-off.png') WaitSeconds(0.5)
    mode(2)
    _, owner = look(first(3), 'hover-allies-only')
    if not vanilla then check("Allies Only: the panel's owner line of the enemy", owner, hidden) end
    check("Allies Only: the score list's line of the enemy", line(3), hidden)
    check("Allies Only: the score list's line of the ally", line(2), names[2])
    _, owner = look(first(2))
    check("Allies Only: the panel's owner line of the ally (its name, or its mass while it builds) hides nothing", owner ~= 'Player 2', true)

    -- the enemy's commander to the ally, the ally's own to the enemy, the player's named one to the ally
    first(1):SetCustomName('Boss') WaitSeconds(1.5)
    local ally = first(2)
    local allyKept = tonumber(ally:GetEntityId()) - 1048576
    SimCallback({ Func = 'Test250Give', Args = { from = 3, to = 2 } }) WaitSeconds(1.5)
    local given = first(2, allyKept)
    check("the enemy's commander is the ally's now", given ~= nil, true)
    if given then
        check("Allies Only: it keeps its first owner's name, hidden", given:GetCustomName(), hidden)
        local text = look(given, 'handed')
        check("Allies Only: the panel says so", string.find(text, hidden .. ': ', 1, true), 1)
        mode(1)
        check("On: its first owner's name", given:GetCustomName(), names[3])
        mode(2)
    end
    SimCallback({ Func = 'Test250Give', Args = { from = 1, to = 3 } }) WaitSeconds(1.5)
    local mine = first(3)
    check("the player's named commander, the enemy's now, keeps its given name", mine and mine:GetCustomName(), 'Boss')
    mode(1)
    check("On again: the score list", line(3), names[3])
    LOG("TEST done: " .. failed .. " failed") WaitSeconds(1) ExitApplication()
end)
