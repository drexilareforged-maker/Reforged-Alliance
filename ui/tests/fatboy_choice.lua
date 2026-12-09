-- [fatboychoice] The Fatboy's model as the player's choice (2026-12-09, game ui-51; requested: the Fatboy's community model
-- made each player's own choice, the original's model by default): the Options row (ui/data/stock/hook/lua/options/
-- options.lua, Video tab, before our "FA Remastered" header), the profile's value taken at the start, the row's set
-- (the console's reforged_display_model, moho64ui_Looks().displayModels), and the display table the renderer reads
-- (/reforged-art/display_models.bp, data/art beside the program), while the simulation's /units/uel0401 stays the game's
-- own. In a Vanilla game (the game option ReforgedMode = 'vanilla') the row is not offered. With a window and the test
-- callbacks: a Fatboy made beside the commander, a box over its middle selects it and one beside it nothing (the pick
-- box of the model drawn, render/world.cpp [boxsel]).
--   tools/reforged_tests.ps1 -Test fatboy_choice.lua [-Options 'ReforgedMode=vanilla'] [-Prefs "reforged_fatboy_model = 'community'"]
--   work/fatboy/tools/run_test.ps1 -Test fatboy_choice.lua -Window -Callbacks [-Model community]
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
local function list(t)
    local out = {}
    for _, v in t or {} do table.insert(out, tostring(v)) end
    return table.concat(out, ",")
end
local function selected()
    local sel = GetSelectedUnits() or {}
    if table.getn(sel) == 0 then return "none" end
    if table.getn(sel) > 1 then return table.getn(sel) .. " units" end
    return sel[1]:GetBlueprint().BlueprintId
end
local function drag(x0, y0, x1, y1)  -- (a box dragged as a player drags it: the left button, never the camera's)
    SelectUnits(nil)
    WaitSeconds(0.2)
    moho64ui_MouseMove(x0, y0)
    WaitSeconds(0.1)
    moho64ui_MouseButton("Left", true, x0, y0)
    for k = 1, 6 do
        moho64ui_MouseMove(x0 + (x1 - x0) * k / 6, y0 + (y1 - y0) * k / 6)
        WaitSeconds(0.05)
    end
    moho64ui_MouseButton("Left", false, x1, y1)
    WaitSeconds(0.4)
    return selected()
end

ForkThread(function()
    WaitSeconds(3)
    local info = SessionGetScenarioInfo()
    local vanilla = (info and info.Options and info.Options.ReforgedMode) == 'vanilla'
    local profile = import('/lua/user/prefs.lua').GetFromCurrentProfile('options') or {}
    local want = profile.reforged_fatboy_model or 'original'
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game; the profile's Fatboy model: " .. tostring(profile.reforged_fatboy_model))

    -- the row
    local options = import('/lua/options/options.lua').options
    local items = options.video.items
    local row, rowAt, headerAt
    for i, item in items do
        if item.key == 'reforged_fatboy_model' then row, rowAt = item, i end
        if item.type == 'header' and item.title == "FA Remastered" and not headerAt then headerAt = i end
    end
    local elsewhere = false
    for tab, t in options do
        if tab ~= 'video' and type(t) == 'table' then
            for _, item in t.items or {} do if item.key == 'reforged_fatboy_model' then elsewhere = true end end
        end
    end
    check("the row is in no other tab", elsewhere, false)
    if vanilla then
        check("a Vanilla game offers no Fatboy row", row == nil, true)
    else
        check("the Video tab has the Fatboy row", row ~= nil, true)
    end
    if row then
        check("its title", row.title, "Fatboy Model")
        check("a toggle", row.type, 'toggle')
        check("the original by default", row.default, 'original')
        local keys, texts = {}, {}
        for _, s in row.custom and row.custom.states or {} do table.insert(keys, s.key) table.insert(texts, s.text) end
        check("its choices", table.concat(keys, ","), "original,community")
        check("their names", table.concat(texts, ","), "Original,Community (by mochegonni)")
        check("among the game's graphics rows, just before our header", headerAt ~= nil and rowAt == headerAt - 1, true)
        check("it has a tip", type(row.tip) == 'string' and string.len(row.tip) > 40, true)
        check("its tip is registered", import('/lua/ui/help/tooltips.lua').Tooltips['options_reforged_fatboy_model'] ~= nil, true)
        -- the profile's value, set at the start
        check("at the start, the program draws the profile's choice (" .. want .. ")", list(moho64ui_Looks().displayModels),
            want == 'community' and "fatboy" or "")
        row.set(row.key, 'community', false)
        check("Community: the program's list", list(moho64ui_Looks().displayModels), "fatboy")
        row.set(row.key, 'original', false)
        check("Original: the program's list is empty", list(moho64ui_Looks().displayModels), "")
        row.set(row.key, want, true)
        check("the profile's choice again", list(moho64ui_Looks().displayModels), want == 'community' and "fatboy" or "")
    end
    -- the console command: other words, no change of the others' units
    ConExecute("reforged_display_model fatboy 1")
    ConExecute("reforged_display_model other 1")
    check("the console: two on, sorted", list(moho64ui_Looks().displayModels), "fatboy,other")
    ConExecute("reforged_display_model other 0")
    ConExecute("reforged_display_model fatboy original")
    check("the console: none", list(moho64ui_Looks().displayModels), "")
    ConExecute("reforged_display_model fatboy " .. (want == 'community' and "1" or "0"))

    -- the display table, beside the program (data/art at /reforged-art), and the simulation's files: the game's own
    local entries = {}
    local ok, err = pcall(function() doscript('/reforged-art/display_models.bp', { DisplayModels = function(t) entries = t end }) end)
    check("the display table reads", ok, true)
    if not ok then LOG("TEST note: " .. tostring(err)) end
    check("one unit in it", table.getn(entries), 1)
    local e = entries[1] or {}
    check("the Fatboy", e.Unit, 'uel0401')
    check("its option", e.Option, 'fatboy')
    check("its folder", e.Folder, '/reforged-art/units/uel0401')
    local community = DiskGetFileInfo('/reforged-art/units/uel0401/uel0401_lod0.scm')
    local game = DiskGetFileInfo('/units/uel0401/uel0401_lod0.scm')
    check("the community model is in its folder", community and community.SizeBytes and community.SizeBytes > 0 or false, true)
    check("the simulation's Fatboy is the game's own (not the community file)", game and community and game.SizeBytes ~= community.SizeBytes or false, true)
    check("its credits are in its own place, none at the root", DiskGetFileInfo('/reforged-art/CREDITS.txt') ~= false and DiskGetFileInfo('/CREDITS.txt') == false, true)
    LOG(string.format("TEST note: /units/uel0401/uel0401_lod0.scm %s bytes, /reforged-art/... %s bytes",
        tostring(game and game.SizeBytes), tostring(community and community.SizeBytes)))

    -- with a window and the test callbacks: the pick box of the model drawn
    local view = import("/lua/ui/game/worldview.lua").viewLeft
    local windowed = GetCommandLineArg("/fatboy_box", 0) and true or false
    if windowed then
        check("the box test has a world view", view ~= nil, true)
        UISelectionByCategory("COMMAND", false, false, false, false)
        local cdr = (GetSelectedUnits() or {})[1]
        SelectUnits(nil)
        check("the box test has the player's commander", cdr ~= nil, true)
        local home = view and cdr and cdr:GetPosition()
        if home then
            SimCallback({ Func = 'TestSpawn', Args = { army = 1, bp = 'uel0401', x = home[1] + 30, z = home[3] + 30, count = 1 } })
            WaitSeconds(3)
            UISelectionByCategory("EXPERIMENTAL", false, false, false, false)
            local fat = (GetSelectedUnits() or {})[1]
            SelectUnits(nil)
            check("a Fatboy made", fat and fat:GetBlueprint().BlueprintId, 'uel0401')
            if fat then
                local p = fat:GetPosition()
                GetCamera('WorldCamera'):SnapTo(p, { 0, 0.55, 0 }, 45)
                WaitSeconds(1.5)
                local height = fat:GetBlueprint().SizeY or 4
                local base = view:Project(p)
                local head = view:Project({ p[1], p[2] + height, p[3] })
                local tall = base.y - head.y
                LOG(string.format("TEST note: the Fatboy at %.0f, %.0f on the screen, %.0f pixels tall", base.x, base.y, tall))
                check("a box over its middle selects it", drag(base.x - 30, base.y - tall * 0.3, base.x + 30, base.y - tall * 0.7), 'uel0401')
                check("a box beside it selects nothing", drag(base.x + tall * 3, base.y + 10, base.x + tall * 4, head.y), "none")
            end
        end
    end
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
