-- Build templates beyond the game's own (Q3-ui2, 2026-12-11; ui.md F-ui-078 and F-ui-020): the option rows "All faction
-- templates" (On), "Template rotation" (Off), "Visible template names" (Off), "Template name cutoff" (0); a template of two
-- UEF power generators, a mass extractor and a storage is offered to Aeon, Cybran and Seraphim engineers converted to their
-- faction (the build menu's Templates tab, the icon, a click placing it, the hotbuild template key); one with a structure
-- the builders cannot build is not shown; the option off: none; rotation turns the template on the cursor by 90 degrees (the
-- option off: not) and a middle press and release too; names under the icons; the Alternative preset's A key on factories
-- cycles the factory queue templates (and the queue is given); the factory template's menu has no Send item. A Vanilla game
-- has none of it. Run as the game of tools/reforged_tests.ps1 (three armies, cheats on; TestSpawn), once as it is and once
-- with ReforgedMode = 'vanilla'. Every check logs "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end

ForkThread(function()
    WaitSeconds(6)
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    LOG("TEST note: a " .. (vanilla and "Vanilla" or "Reforged") .. " game")
    local C = import('/lua/ui/game/construction.lua')
    local BT = import('/moho64ui/reforged/buildtemplates.lua')
    local HB = import('/moho64ui/reforged/hotbuild.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local Templates = import('/lua/ui/game/build_templates.lua')
    local CM = import('/lua/ui/game/commandmode.lua')
    local cdr = GetArmyAvatars()[1]
    local home = cdr:GetPosition()
    local actions = import('/lua/keymap/keymapper.lua').GetKeyActions()
    local rows = {}
    for _, item in import('/lua/options/options.lua').options.gameplay.items do
        if item.key and item.key ~= '' then rows[item.key] = item end
    end
    local function spawn(bp, dx, dz)
        SimCallback({ Func = 'TestSpawn', Args = { bp = bp, army = 1, x = home[1] + dx, z = home[3] + dz, count = 1 } }, false)
    end
    local function find(bp)
        UISelectionByCategory('ALLUNITS', false, false, false, false)
        local out = {}
        for _, u in GetSelectedUnits() or {} do
            if u:GetBlueprint().BlueprintId == bp then table.insert(out, u) end
        end
        SelectUnits(nil)
        return out
    end
    local function queueOf(u)
        local q = SetCurrentFactoryForQueueDisplay(u) or {}
        local out = {}
        for _, e in q do table.insert(out, e.id .. 'x' .. e.count) end
        ClearCurrentFactoryForQueueDisplay()
        return table.concat(out, ',')
    end
    -- the Templates tab's buttons for the current selection
    local function tabItems()
        local out = {}
        for _, b in C.controls.choices.Items or {} do
            if b and b.Data and b.Data.type == 'templates' then table.insert(out, b) end
        end
        return out
    end
    local function ids(t)
        local s = {}
        for i = 3, table.getn(t.templateData) do table.insert(s, t.templateData[i][1]) end
        return table.concat(s, ',')
    end
    local function offsets(data)
        local s = data[1] .. 'x' .. data[2]
        for i = 3, table.getn(data) do s = s .. ' ' .. data[i][3] .. '/' .. data[i][4] end
        return s
    end

    -- the units: UEF structures for the template, one engineer of each faction, a factory of the Aeon
    spawn('ueb1101', 30, 0)
    spawn('ueb1101', 34, 0)
    spawn('ueb1103', 30, 6)
    spawn('ueb1105', 30, -6)
    spawn('ual0105', 8, 8)
    spawn('url0105', 10, 8)
    spawn('xsl0105', 12, 8)
    spawn('uel0105', 14, 8)
    spawn('uab0101', -25, 0)
    WaitSeconds(4)
    local aeon, cyb, ser, uef = find('ual0105')[1], find('url0105')[1], find('xsl0105')[1], find('uel0105')[1]
    local fac = find('uab0101')[1]
    check("the engineers and the factory made", aeon ~= nil and cyb ~= nil and ser ~= nil and uef ~= nil and fac ~= nil, true)
    if not (aeon and cyb and ser and uef and fac) then
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    if vanilla then
        check("Vanilla: no all-faction row", rows.reforged_template_all_factions, nil)
        check("Vanilla: no rotation row", rows.reforged_template_rotation, nil)
        check("Vanilla: no names row", rows.reforged_template_names, nil)
        check("Vanilla: no cutoff row", rows.reforged_template_name_cutoff, nil)
        check("Vanilla: no queue-template key family", actions['reforged_hau_templates'], nil)
        check("Vanilla: all faction is off", BT.AllFaction(), false)
        Prefs.SetOption('reforged_template_rotation', 1)
        Prefs.SetOption('reforged_template_names', 1)
        check("Vanilla: rotation is off even with the option set", BT.Rotation(), false)
        check("Vanilla: names are off even with the option set", BT.Names(), false)
        -- a UEF template, an Aeon engineer: not offered
        local uefStructs = {}
        UISelectionByCategory('STRUCTURE', false, false, false, false)
        for _, u in GetSelectedUnits() or {} do
            local b = u:GetBlueprint().BlueprintId
            if b == 'ueb1101' or b == 'ueb1103' or b == 'ueb1105' then table.insert(uefStructs, u) end
        end
        SelectUnits(uefStructs)
        WaitSeconds(0.4)
        GenerateBuildTemplateFromSelection()
        local t = GetActiveBuildTemplate()
        ClearBuildTemplates()
        Templates.AddTemplate(t)
        SelectUnits({ aeon })
        WaitSeconds(0.8)
        check("Vanilla: an Aeon engineer is not offered the UEF template", C.GetTabByID('templates'):IsDisabled(), true)
        SelectUnits({ uef })
        WaitSeconds(0.8)
        check("Vanilla: a UEF engineer is", C.GetTabByID('templates'):IsDisabled(), false)
        C.SetCurrentTechTab(5)
        WaitSeconds(0.6)
        local items = tabItems()
        check("Vanilla: its template button", table.getn(items), 1)
        check("Vanilla: no name under its icon", items[1] and items[1].ReforgedName, nil)
        check("Vanilla: the turn does nothing", BT.TurnActive(), false)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- ---- Reforged
    check("the all-faction row is On at first", rows.reforged_template_all_factions ~= nil and rows.reforged_template_all_factions.default, 1)
    check("the rotation row is Off at first", rows.reforged_template_rotation ~= nil and rows.reforged_template_rotation.default, 0)
    check("the names row is Off at first", rows.reforged_template_names ~= nil and rows.reforged_template_names.default, 0)
    check("the cutoff row is 0 to 10, 0 at first", rows.reforged_template_name_cutoff ~= nil and rows.reforged_template_name_cutoff.default == 0
        and rows.reforged_template_name_cutoff.custom.min == 0 and rows.reforged_template_name_cutoff.custom.max == 10, true)
    check("the factory queue key family exists, no key in the Hotbuild preset's actions", type(actions['reforged_hau_templates']) == 'table', true)
    check("all faction is on", BT.AllFaction(), true)
    check("rotation is off", BT.Rotation(), false)
    check("names are off", BT.Names(), false)
    check("the cutoff is 0", BT.Cutoff(), 0)

    -- the template: the UEF structures, in the game's own way
    local uefStructs = {}
    UISelectionByCategory('STRUCTURE', false, false, false, false)
    for _, u in GetSelectedUnits() or {} do
        local b = u:GetBlueprint().BlueprintId
        if b == 'ueb1101' or b == 'ueb1103' or b == 'ueb1105' then table.insert(uefStructs, u) end
    end
    SelectUnits(uefStructs)
    WaitSeconds(0.4)
    check("four UEF structures selected", table.getn(GetSelectedUnits() or {}), 4)
    GenerateBuildTemplateFromSelection()
    local made = GetActiveBuildTemplate()
    ClearBuildTemplates()
    Templates.AddTemplate(made)
    local saved = Templates.GetTemplates()
    check("one template saved", table.getn(saved), 1)
    local original = saved[1] and saved[1].name
    LOG("TEST note: its name is '" .. tostring(original) .. "', icon " .. tostring(saved[1] and saved[1].icon))

    -- the units' faction letters
    check("the Aeon engineer's faction letter", BT.FactionLetter(aeon), 'a')
    check("the Cybran engineer's", BT.FactionLetter(cyb), 'r')
    check("the Seraphim engineer's", BT.FactionLetter(ser), 's')
    check("the UEF engineer's", BT.FactionLetter(uef), 'e')
    -- the id swap
    local can = { uab1101 = true, xsb1101 = true, urb1103 = true }
    check("swap to Aeon", BT.ConvertId('ueb1101', 'a', can), 'uab1101')
    check("swap to Seraphim (the x prefix)", BT.ConvertId('ueb1101', 's', can), 'xsb1101')
    check("swap to Cybran", BT.ConvertId('ueb1103', 'r', can), 'urb1103')
    check("no counterpart: nil", BT.ConvertId('ueb1105', 'a', can), nil)

    local function open(unit, want)
        SelectUnits({ unit })
        WaitSeconds(0.9)
        C.SetCurrentTechTab(5)
        WaitSeconds(0.6)
        return tabItems()
    end

    -- each faction's engineer
    local want = { { aeon, 'Aeon', 'uab1101,uab1101,uab1103,uab1105', 'uab1101' },
                   { cyb, 'Cybran', 'urb1101,urb1101,urb1103,urb1105', 'urb1101' },
                   { ser, 'Seraphim', 'xsb1101,xsb1101,xsb1103,xsb1105', 'xsb1101' },
                   { uef, 'UEF', 'ueb1101,ueb1101,ueb1103,ueb1105', 'ueb1101' } }
    for _, w in want do
        local items = open(w[1])
        check(w[2] .. " engineer: the Templates tab is open", C.GetTabByID('templates'):IsDisabled(), false)
        check(w[2] .. " engineer: one template button", table.getn(items), 1)
        local t = items[1] and items[1].Data.template
        check(w[2] .. " engineer: its structures", t and ids(t), w[3])
        check(w[2] .. " engineer: the icon", t and t.icon, w[4])
        check(w[2] .. " engineer: the number in the profile's list", t and t.templateID, 1)
    end

    -- a click places the converted template
    local items = open(aeon)
    C.OnClickHandler(items[1], { Left = true })
    WaitSeconds(0.4)
    local m = CM.GetCommandMode()
    check("a click on the converted template: placing mode", m and m[1], 'build')
    check("its first structure is the Aeon generator", m and m[2] and m[2].name, 'uab1101')
    local active = GetActiveBuildTemplate()
    check("the template on the cursor is the converted one", active and active[5] and active[5][1], 'uab1103')

    -- rotation: off at first, then on
    check("rotation off: the turn does nothing", BT.TurnActive(), false)
    check("rotation off: the template is as it was", offsets(GetActiveBuildTemplate()), '6x14 0/0 4/0 0/6 0/-6')
    Prefs.SetOption('reforged_template_rotation', 1)
    check("rotation is on", BT.Rotation(), true)
    check("a turn", BT.TurnActive(), true)
    check("turned a quarter: sizes swapped, offsets (-z, x)", offsets(GetActiveBuildTemplate()), '14x6 0/0 0/4 -6/0 6/0')
    check("the structures are the same", GetActiveBuildTemplate()[5][1], 'uab1103')
    BT.TurnActive()
    BT.TurnActive()
    BT.TurnActive()
    check("four turns: back as it was", offsets(GetActiveBuildTemplate()), '6x14 0/0 4/0 0/6 0/-6')
    -- the middle button: a press and release in the same place
    local turned = BT.Turned
    BT.Event({ Type = 'ButtonPress', Modifiers = { Middle = true }, MouseX = 300, MouseY = 300 })
    check("a middle press alone turns nothing", BT.Turned, turned)
    check("its release at the same place turns it", BT.Event({ Type = 'ButtonRelease', Modifiers = {}, MouseX = 301, MouseY = 299 }), true)
    check("one turn more", BT.Turned, turned + 1)
    BT.Event({ Type = 'ButtonPress', Modifiers = { Middle = true }, MouseX = 300, MouseY = 300 })
    check("a drag (release far away) turns nothing", BT.Event({ Type = 'ButtonRelease', Modifiers = {}, MouseX = 380, MouseY = 300 }), false)
    check("no turn for it", BT.Turned, turned + 1)
    check("a release with no press turns nothing", BT.Event({ Type = 'ButtonRelease', Modifiers = {}, MouseX = 300, MouseY = 300 }), false)
    CM.EndCommandMode(true)
    ClearBuildTemplates()
    check("not placing: the turn does nothing", BT.TurnActive(), false)
    Prefs.SetOption('reforged_template_rotation', 0)

    -- the hotbuild template key: the Aeon engineer is given the converted template
    SelectUnits({ aeon })
    WaitSeconds(0.6)
    local did = HB.Try('reforged_hb_template', GetSelectedUnits(), false)
    WaitSeconds(0.3)
    local m2 = CM.GetCommandMode()
    check("the template key with an Aeon engineer: it did something", did, true)
    check("placing the Aeon generator", m2 and m2[2] and m2[2].name, 'uab1101')
    check("the template on the cursor is the converted one (key)", GetActiveBuildTemplate()[6] and GetActiveBuildTemplate()[6][1], 'uab1105')
    CM.EndCommandMode(true)
    ClearBuildTemplates()

    -- the names under the icons
    Prefs.SetOption('reforged_template_names', 1)
    check("names are on", BT.Names(), true)
    check("the shown name: seven characters", BT.ShownName('abcdefghijkl'), 'abcdefg')
    Prefs.SetOption('reforged_template_name_cutoff', 3)
    check("cutoff 3: from the fourth", BT.ShownName('abcdefghijkl'), 'defghij')
    check("a short name", BT.ShownName('ab'), '')
    Prefs.SetOption('reforged_template_name_cutoff', 0)
    SelectUnits(nil)
    WaitSeconds(0.4)
    items = open(uef)
    LOG("TEST note: commander tab items " .. table.getn(items) .. " name control " .. tostring(items[1] and items[1].ReforgedName ~= nil))
    local shown = C.ReforgedTemplateNames()
    check("a UEF engineer's template icon shows the name", shown[1], BT.ShownName(original))
    Prefs.SetOption('reforged_template_name_cutoff', 2)
    SelectUnits(nil)
    WaitSeconds(0.4)
    items = open(aeon)
    shown = C.ReforgedTemplateNames()
    check("the cutoff 2: the Aeon engineer's icon shows the name from its third character", shown[1], BT.ShownName(original))
    Prefs.SetOption('reforged_template_names', 0)
    SelectUnits(nil)
    WaitSeconds(0.4)
    items = open(aeon)
    check("names off: none under the icon", next(C.ReforgedTemplateNames()), nil)
    Prefs.SetOption('reforged_template_name_cutoff', 0)

    -- a template the builders cannot build: a T3 structure; and a number-less counterpart
    Templates.AddTemplate({ 2, 2, { 'ueb2401', 1, 0, 0 } })
    check("two templates saved", table.getn(Templates.GetTemplates()), 2)
    items = open(aeon)
    check("the T1 engineer is offered only the first", table.getn(items), 1)
    Templates.RemoveTemplate(2)
    check("the extra template removed", table.getn(Templates.GetTemplates()), 1)
    -- an entry with no counterpart at all (the list function with a list of its own)
    local fake = { { name = 'x', templateData = { 2, 2, { 'ueb1101', 1, 0, 0 }, { 'zzb9999', 2, 4, 0 } } },
                   { name = 'y', templateData = { 2, 2, { 'ueb1101', 1, 0, 0 } } } }
    local list = BT.ForBuilders({ aeon }, { 'uab1101' }, fake)
    check("a template with an unknown structure is not listed, the other is", table.getn(list) .. (list[1] and list[1].name or ''), '1y')
    check("its structure is the converted one", list[1] and list[1].templateData[3][1], 'uab1101')
    check("the original is left as it was", fake[2].templateData[3][1], 'ueb1101')

    -- the option off: the Aeon engineer has none; the UEF one has
    Prefs.SetOption('reforged_template_all_factions', 0)
    check("all faction is off", BT.AllFaction(), false)
    SelectUnits(nil)
    WaitSeconds(0.4)
    SelectUnits({ aeon })
    WaitSeconds(0.9)
    check("option off: no template tab for an Aeon engineer", C.GetTabByID('templates'):IsDisabled(), true)
    check("option off: the hotbuild template key refuses", HB.Try('reforged_hb_template', GetSelectedUnits(), false), false)
    SelectUnits({ uef })
    WaitSeconds(0.9)
    check("option off: the UEF engineer still has its template", C.GetTabByID('templates'):IsDisabled(), false)
    Prefs.SetOption('reforged_template_all_factions', 1)

    -- factory queue templates: the family on factories (the Alternative preset's A key)
    local H = import('/moho64ui/reforged/hotkeys.lua')
    local alt = H.Presets and H.Presets.alternative
    check("the Alternative preset's A on factories is the queue template family", alt and alt.unit and alt.unit.A, 'reforged_hau_templates')
    check("and on engineers the user template family", alt and alt.build and alt.build.A, 'reforged_hb_template')
    local hotbuildPreset = H.Presets and H.Presets.hotbuild
    check("the Hotbuild preset's G on factories stays the tech 2 units", hotbuildPreset and hotbuildPreset.unit and hotbuildPreset.unit.G, 'reforged_hu_t2_amphibious')
    local Q = import('/moho64ui/reforged/queuetemplates.lua')
    SelectUnits({ fac })
    WaitSeconds(0.6)
    check("option off: the factory key refuses", HB.Try('reforged_hau_templates', GetSelectedUnits(), false), false)
    Prefs.SetOption('reforged_factory_queue_templates', 1)
    check("no queue template: the factory key refuses", HB.Try('reforged_hau_templates', GetSelectedUnits(), false), false)
    Q.Add({ { id = 'ual0201', count = 3 }, { id = 'ual0105', count = 1 } })
    Q.Add({ { id = 'ual0105', count = 2 } })
    check("two queue templates saved", table.getn(Q.All()), 2)
    SelectUnits(nil)
    WaitSeconds(0.3)
    SelectUnits({ fac })
    WaitSeconds(0.6)
    SetPaused({ fac }, true)
    check("the family lists both for the factory", table.getn(HB.Choices(HB.Family('reforged_hau_templates'), GetSelectedUnits())), 2)
    check("the key with the factory: first template", HB.Try('reforged_hau_templates', GetSelectedUnits(), false), true)
    WaitSeconds(0.8)
    check("the factory's queue is the first template", queueOf(fac), 'ual0201x3,ual0105x1')
    check("the pick is shown as built", HB.State.template, '(1)')
    check("a second press: the next template", HB.Try('reforged_hau_templates', GetSelectedUnits(), false), true)
    WaitSeconds(0.8)
    local q = SetCurrentFactoryForQueueDisplay(fac) or {}
    local tanks, engs = 0, 0
    for _, e in q do
        if e.id == 'ual0201' then tanks = tanks + e.count end
        if e.id == 'ual0105' then engs = engs + e.count end
    end
    ClearCurrentFactoryForQueueDisplay()
    check("the queue has the second template behind: 3 tanks, 3 engineers", tanks .. ' ' .. engs, '3 3')
    check("a press with an engineer selected: refused", HB.Try('reforged_hau_templates', { aeon }, false), false)
    -- the key actions' words
    local descriptions = import('/lua/keymap/keydescriptions.lua').keyDescriptions
    check("the family has its words", type(descriptions['reforged_hau_templates']) == 'string', true)

    -- the template menu of a queue template: no Send; a structure template's keeps it
    SelectUnits(nil)
    WaitSeconds(0.3)
    SelectUnits({ fac })
    WaitSeconds(0.9)
    C.SetCurrentTechTab(5)
    WaitSeconds(0.6)
    local qitems = tabItems()
    check("the factory's Templates tab has both", table.getn(qitems), 2)
    if qitems[1] then
        C.OnClickHandler(qitems[1], { Right = true })
        WaitSeconds(0.3)
        local menu = qitems[1].OptionMenu
        check("the factory template's menu opens", menu ~= nil and menu ~= false, true)
        check("without Send", menu and menu.ReforgedNoSend, true)
        if menu then menu:Destroy() qitems[1].OptionMenu = nil end
    end
    items = open(uef)
    if items[1] then
        C.OnClickHandler(items[1], { Right = true })
        WaitSeconds(0.3)
        local menu = items[1].OptionMenu
        check("a structure template's menu opens", menu ~= nil and menu ~= false, true)
        check("with Send as before", menu and menu.ReforgedNoSend, nil)
        if menu then menu:Destroy() items[1].OptionMenu = nil end
    end
    Prefs.SetOption('reforged_factory_queue_templates', 0)
    LOG("TEST done: " .. failed .. " failed")
end)
