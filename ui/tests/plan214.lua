-- (TODO 214) reported points 3 and 4: the engineering suites backwards, and support factories planned behind a suite without an HQ
ForkThread(function()
    local OUT = "D:/sc64-build/round105/h/commander/out/"
    local mode = import('/moho64ui/reforged/mode.lua').Vanilla() and 'vanilla' or 'reforged'
    local failed = 0
    local function check(what, got, want) if got == want then LOG("TEST ok   " .. what .. ": " .. tostring(got)) else failed = failed + 1 LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end end
    local E = import('/moho64ui/reforged/enhance.lua')
    local C = import('/lua/ui/game/construction.lua')
    local UIUtil = import('/lua/ui/uiutil.lua')
    local Common = import('/lua/enhancementcommon.lua')
    local asked = 0
    UIUtil.QuickDialog = function(parent, text, b1, f1) asked = asked + 1 LOG("TEST info question: " .. tostring(text)) if f1 then f1() end end
    WaitSeconds(3)
    local function Sim(what) SimCallback({ Func = "CommanderPlan", Args = { what = what } }) end
    local function Sel() UISelectionByCategory("COMMAND", false, false, false, false) WaitSeconds(0.6) return GetSelectedUnits()[1] end
    local u = Sel()
    local function Fitted() return tostring((Common.GetEnhancements(u:GetEntityId()) or {}).LCH) end
    local function Queue() local s = {} for _, c in u:GetCommandQueue() or {} do table.insert(s, tostring(c.type)) end return table.concat(s, ',') end
    local function Offers(id) local _, _, cats = GetUnitCommandData({ u }) return EntityCategoryContains(cats, id) end
    local function Offered() return string.format("sup land T2 %s, T2 power %s, sup land T3 %s, T3 power %s", tostring(Offers('ueb0211')), tostring(Offers('ueb1201')), tostring(Offers('ueb0311')), tostring(Offers('ueb1301'))) end
    local function Button(id)
        for _, b in C.controls.choices.Items or {} do if b.Data and b.Data.type == 'enhancement' and b.Data.id == id and not b:IsHidden() then return b end end
    end
    local function Tab() C.controls.enhancementTab:SetCheck(true) WaitSeconds(0.4)
        for _, t in C.controls.tabs do if t.ID == 'LCH' then t:SetCheck(true) end end WaitSeconds(0.4) end
    local function State(id) local b = Button(id) if not b then return 'none' end return (b.Data.Selected and 'selected' or 'plain') .. (b.Data.Disabled and ' disabled' or ' open') end
    local function Built(id)
        UISelectionByCategory(string.upper(id), false, false, false, false) WaitSeconds(0.4)
        local n = table.getn(GetSelectedUnits() or {}) u = Sel() return n > 0
    end
    local function Shot(what) moho64ui_CaptureForTests(OUT .. mode .. "-" .. what .. ".bmp") WaitSeconds(0.4) end

    -- a building placed with Shift and the mouse, as a player does
    local view = import('/lua/ui/game/worldview.lua').viewLeft
    local at = u:GetPosition()
    local function Place(id, dx, dz)
        GetCamera('WorldCamera'):SnapTo(at, { 3.1415927, 1.4, 0 }, 90) WaitSeconds(0.8)
        import('/lua/ui/game/commandmode.lua').StartCommandMode('build', { name = id }) WaitSeconds(0.3)
        local s = view:Project({ at[1] + dx, at[2], at[3] + dz })
        local mx, my = view.Left() + s.x, view.Top() + s.y
        moho64ui_Key(306, "Shift", "down") moho64ui_MouseMove(mx - 5, my, "Shift") WaitSeconds(0.2) moho64ui_MouseMove(mx, my, "Shift") WaitSeconds(0.3)
        moho64ui_MouseButton("Left", true, mx, my, "Shift") WaitSeconds(0.1) moho64ui_MouseButton("Left", false, mx, my, "Shift") WaitSeconds(0.3)
        moho64ui_Key(306, "", "up") WaitSeconds(0.3)
        import('/lua/ui/game/commandmode.lua').EndCommandMode(true) WaitSeconds(0.3)
    end

    -- point 4: the first suite under way, no HQ
    if mode == 'reforged' then
        LOG("TEST info no suite: " .. Offered())
        Sim('slow') WaitSeconds(1)
        E.Click({ id = 'AdvancedEngineering' }, {}, { u }) WaitSeconds(3)
        LOG("TEST info T2 suite under way, no HQ: " .. Offered() .. "; queue " .. Queue())
        check("no HQ: the T2 support factory is not offered", Offers('ueb0211'), false)
        check("no HQ: the T2 power generator is offered", Offers('ueb1201'), true)
        Shot('underway')
        local planned = Offers('ueb0211')
        if planned then Place('ueb0211', 0, 14) end
        Place('ueb1101', 10, 0)
        LOG("TEST info planned " .. (planned and "a support factory, then " or "") .. "a T1 power generator: queue " .. Queue())
        Sim('fast')
        for i = 1, 40 do WaitSeconds(0.5) if Fitted() ~= 'nil' then break end end
        WaitSeconds(1.5)
        LOG("TEST info T2 suite done: fitted " .. Fitted() .. "; queue '" .. Queue() .. "'; " .. Offered())
        WaitSeconds(6) Sim('count') WaitSeconds(1)
        check("the T1 power generator behind it is built", Built('ueb1101'), true)
        -- the second suite with an HQ of tech 2 there
        Sim('hq2') WaitSeconds(3.5)
        Sim('slow') WaitSeconds(0.5)
        u = Sel()
        E.Click({ id = 'T3Engineering' }, {}, { u }) WaitSeconds(3)
        LOG("TEST info T3 suite under way, T2 HQ: " .. Offered())
        check("T2 HQ: the T2 support factory is offered", Offers('ueb0211'), true)
        check("T2 HQ: the T3 support factory is not offered", Offers('ueb0311'), false)
        check("T2 HQ: the T3 power generator is offered", Offers('ueb1301'), true)
        Sim('hq3') WaitSeconds(3.5)
        LOG("TEST info T3 suite under way, T3 HQ: " .. Offered())
        check("T3 HQ: the T3 support factory is offered", Offers('ueb0311'), true)
        Place('ueb0311', 0, 16) LOG("TEST info ordered the T3 support factory: queue " .. Queue())
        Sim('nohq3') WaitSeconds(3.5)
        check("T3 HQ lost: the T3 support factory is not offered", Offers('ueb0311'), false)
        Sim('hq3') WaitSeconds(3.5)
        Sim('fast')
        for i = 1, 40 do WaitSeconds(0.5) if Fitted() == 'T3Engineering' then break end end
        WaitSeconds(10) LOG("TEST info T3 suite done, T3 HQ: fitted " .. Fitted() .. "; queue '" .. Queue() .. "'") Sim('count') WaitSeconds(1)
        Sim('stop') WaitSeconds(1)
    else
        Sim('fit') WaitSeconds(2)
    end

    -- point 3: T3 fitted, a click on T2
    Sim('fast') u = Sel() Tab()
    LOG("TEST info fitted " .. Fitted() .. ": T2 " .. State('AdvancedEngineering') .. ", T3 " .. State('T3Engineering'))
    do local b = Button("AdvancedEngineering") moho64ui_MouseMove(b.Left() + 20, b.Top() + 20) WaitSeconds(0.6) Shot("t3hover") moho64ui_MouseMove(600, 300) WaitSeconds(0.5) end
    Shot('t3fitted')
    asked = 0
    C.OnClickHandler(Button('AdvancedEngineering'), { Left = true })
    for i = 1, 24 do WaitSeconds(0.5) if Fitted() == 'nil' then LOG('TEST info T3 is off the commander') Sim('fast') break end end
    for i = 1, 24 do WaitSeconds(0.5) if Fitted() == 'AdvancedEngineering' then break end end
    LOG("TEST info after the click on T2: asked " .. asked .. ", fitted " .. Fitted() .. ", queue '" .. Queue() .. "'")
    if mode == 'reforged' then
        check("T3 fitted: a click on T2 changes nothing", Fitted() .. ' ' .. asked, 'T3Engineering 0')
        -- another line in a slot (a shield with its field on the back; the teleporter): still asks and replaces
        Sim('shield') WaitSeconds(2) asked = 0
        E.Click({ id = 'Shield' }, {}, { u }) WaitSeconds(0.5)
        WaitSeconds(0.3) check("the shield field fitted: the personal shield can be chosen, as in the original", asked .. ' ' .. tostring(E.Last[tostring(u:GetEntityId())]), '1 ShieldGeneratorFieldRemove Shield')
        asked = 0
        E.Click({ id = 'Teleporter' }, {}, { u }) WaitSeconds(0.7)
        check("the personal shield on its way: the teleporter still asks", asked .. ' ' .. tostring(E.Last[tostring(u:GetEntityId())]), '1 ShieldRemove Teleporter')
    end
    LOG("TEST done: " .. failed .. " failed")
end)
