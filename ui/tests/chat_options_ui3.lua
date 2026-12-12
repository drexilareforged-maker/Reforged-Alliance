-- [ui3] (ours, 2026-12-11; Q3-ui3, F-ui-144) The chat options window of Reforged games (the hook of /lua/ui/game/chat.lua
-- and /moho64ui/reforged/chat.lua's Option, Defaults, NoticeColor, Hidden): the window opens with controls for the thirteen
-- settings and a filter for each human player; Reset, Cancel and Ok; a font size of 18 makes the lines taller at once; the
-- profile keeps the settings; Enter to allies swaps Enter and Shift+Enter; the dark bar of the feed; "units given" and
-- "resources given" hidden; the notices' colour. Vanilla keeps the game's own window. Run with -Window, three armies.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
-- a slider let go at a value, as the mouse does
local function slide(cfg, key, value)
    local s = cfg.controls[key][2]
    s:SetValue(value)
    s:OnValueSet(value)
end
local vanilla = ((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode == 'vanilla'
local Prefs = import('/lua/user/prefs.lua')

ForkThread(function()
    WaitSeconds(6)
    local chat = import('/lua/ui/game/chat.lua')
    local rchat = import('/moho64ui/reforged/chat.lua')
    check("the chat window is made", chat.GUI and chat.GUI.bg ~= nil and chat.GUI.bg ~= false, true)

    if vanilla then
        chat.CreateConfigWindow()
        check("Vanilla: the game's own options window opens", chat.GUI.config ~= nil and chat.GUI.config ~= false, true)
        check("Vanilla: it is not the Reforged one", chat.ReforgedConfig, false)
        chat.CloseChatConfig()
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end

    -- the defaults, before any change
    check("default font size", rchat.Option('font_size'), 14)
    check("default fade time", rchat.Option('fade_time'), 15)
    check("default opacity", rchat.Option('win_alpha'), 1)
    check("default notices colour is the eighth", rchat.Option('notify_color'), 8)
    check("default: no dark bar", rchat.Option('feed_bar'), false)
    check("default: Enter sends to all", rchat.Option('enter_allies'), false)
    check("default: camera links shown", rchat.Option('links'), true)
    check("default: units-given lines shown", rchat.Option('hide_units_given'), false)
    check("default: resources-given notices shown", rchat.Option('hide_resources_given'), false)

    -- the window
    chat.CreateConfigWindow()
    WaitSeconds(0.5)
    local cfg = chat.ReforgedConfig
    check("the window opens", chat.GUI.config ~= nil and chat.GUI.config ~= false and cfg ~= false, true)
    if not cfg then
        LOG("TEST done: " .. failed .. " failed")
        ExitApplication()
        return
    end
    check("it has controls for 13 settings", table.getn(cfg.keys), 13)
    check("and a filter for each human player", table.getn(cfg.filters) >= 1, true)
    check("nothing changed yet", table.getsize(cfg.temp), 0)

    -- Cancel keeps nothing
    cfg.set('font_size', 18)
    cfg.cancel()
    check("Cancel closes the window", chat.GUI.config == false or chat.GUI.config == nil, true)
    check("Cancel keeps nothing", rchat.Option('font_size'), 14)

    -- Reset puts the defaults back in the window
    chat.CreateConfigWindow()
    cfg = chat.ReforgedConfig
    local heightBefore = chat.GUI.chatLines[1] and chat.GUI.chatLines[1].name.Height() or 0
    slide(cfg, 'font_size', 18)
    slide(cfg, 'fade_time', 9)
    slide(cfg, 'win_alpha', 50)
    cfg.controls.all_color[2]:SetItem(5)
    cfg.set('all_color', 5)
    cfg.reset()
    check("Reset: font size back", cfg.temp.font_size, 14)
    check("Reset: fade back", cfg.temp.fade_time, 15)
    check("Reset: opacity back", cfg.temp.win_alpha, 1)
    check("Reset: colour back", cfg.temp.all_color, 1)
    check("Reset: Enter to allies off", cfg.temp.enter_allies, false)
    cfg.cancel()

    -- Ok keeps them in the profile
    chat.CreateConfigWindow()
    cfg = chat.ReforgedConfig
    slide(cfg, 'font_size', 18)
    slide(cfg, 'fade_time', 9)
    slide(cfg, 'win_alpha', 50)
    cfg.set('notify_color', 3)
    cfg.set('enter_allies', true)
    cfg.set('feed_bar', true)
    cfg.set('hide_units_given', true)
    cfg.set('hide_resources_given', true)
    cfg.set('links', false)
    check("the slider's own value reaches the change", cfg.temp.font_size, 18)
    check("the opacity is a fraction", cfg.temp.win_alpha, 0.5)
    cfg.ok()
    WaitSeconds(0.5)
    check("Ok closes the window", chat.GUI.config == false or chat.GUI.config == nil, true)
    check("the game's table has font size 18", chat.ReforgedConfigOptions().font_size, 18)
    check("the profile keeps font size 18", rchat.Option('font_size'), 18)
    check("the profile keeps fade 9", rchat.Option('fade_time'), 9)
    check("the profile keeps opacity 0.5", rchat.Option('win_alpha'), 0.5)
    check("the notices colour is the third", rchat.NoticeColor(), 'ffefff42')
    check("the profile keeps camera links off", rchat.Option('links'), false)
    local saved = Prefs.GetFromCurrentProfile('chatoptions')
    check("saved as the game's own table", type(saved) == 'table' and saved.font_size == 18 and saved.enter_allies == true, true)
    local heightAfter = chat.GUI.chatLines[1] and chat.GUI.chatLines[1].name.Height() or 0
    check("the lines are taller at once (font 18)", heightAfter > heightBefore, true)

    -- Enter to allies: Enter goes to allies, Shift+Enter to all
    if chat.ReforgedState().hidden == false then chat.ToggleChat() end
    chat.ActivateChat({})
    check("Enter to allies: Enter sends to allies", chat.ReforgedState().to, 'allies')
    chat.ToggleChat()
    chat.ActivateChat({ Shift = true })
    check("Enter to allies: Shift+Enter sends to all", chat.ReforgedState().to, 'all')
    chat.ToggleChat()

    -- the dark bar: a line while the window is closed
    local before = chat.ReforgedBars
    local own = GetFocusArmy()
    local me = GetArmiesTable().armiesTable[own].nickname
    chat.ReceiveChat(me, { Chat = true, to = 'all', text = 'a line for the feed' })
    WaitSeconds(0.5)
    check("the dark bar is put behind a new line of the feed", chat.ReforgedBars > before, true)

    -- hidden gift lines
    check("a units-given line is hidden", rchat.Hidden('Other', { Chat = true, to = 'allies', text = 'sent x 2 units', ReforgedGift = 'units' }), true)
    check("a resources-given line is hidden", rchat.Hidden('Other', { Chat = true, to = 'allies', text = 'x', ReforgedGift = 'resources' }), true)
    check("a plain line is not", rchat.Hidden('Other', { Chat = true, to = 'all', text = 'hello' }), false)

    -- back to the defaults: Reset, then Ok
    chat.CreateConfigWindow()
    chat.ReforgedConfig.reset()
    chat.ReforgedConfig.ok()
    WaitSeconds(0.3)
    check("after Reset and Ok the font size is the default", rchat.Option('font_size'), 14)
    check("and the units-given lines show again", rchat.Hidden('Other', { Chat = true, to = 'allies', text = 'x', ReforgedGift = 'units' }), false)
    LOG("TEST done: " .. failed .. " failed")
    ExitApplication()
end)
