-- [online3] (ours, 2026-12-12; PR-44 "the chat does not open in the game") Enter that no key-map action takes opens the chat
-- window, as the original's key handler calls /lua/ui/game/chat.lua's ActivateChat(modifiers) (engine: ui/user/keymap.cpp
-- ActivateChatByEnter). A local game with a hidden window or headless, both modes alike (the engine's key, the game's own
-- window): Enter opens it to all, Enter in the edit line sends (the window stays), Enter on an empty line closes it, Shift+Enter opens it to allies, a held
-- (repeating) Enter does nothing, Enter goes to an input-modal dialog and not to the chat while one is up. The online games (two clients, a watcher) are work/online3/checks/online_o3.ps1's.
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function Frames(n) for i = 1, n do WaitFrames(1) end end

ForkThread(function()
    WaitSeconds(4)
    local chat = import('/lua/ui/game/chat.lua')
    local function Shown() return chat.GUI.bg and not chat.GUI.bg:IsHidden() and true or false end
    local function To() local ok, s = pcall(chat.ReforgedState) return ok and s.to or '?' end
    local function Has(text)
        local ok, h = pcall(chat.ReforgedHistory)
        for _, e in (ok and h) or {} do if e.text == text then return true end end
        return false
    end
    LOG("TEST note: focus army " .. GetFocusArmy() .. ", mode " .. tostring(((SessionGetScenarioInfo() or {}).Options or {}).ReforgedMode))
    check("the chat window is closed at first", Shown(), false)

    moho64ui_Key(13)
    Frames(3)
    check("Enter opens the chat window", Shown(), true)
    check("Enter: to all", To(), 'all')
    chat.GUI.chatEdit.edit:SetText('pr44 line')
    moho64ui_Key(13)
    Frames(3)
    check("Enter in the edit line sends the line", Has('pr44 line'), true)
    check("the window stays open after a line (the original's)", Shown(), true)
    moho64ui_Key(13)
    Frames(3)
    check("Enter on an empty line closes the window", Shown(), false)

    moho64ui_Key(13, 'Shift')
    Frames(3)
    check("Shift+Enter opens the chat window", Shown(), true)
    check("Shift+Enter: to allies", To(), 'allies')
    moho64ui_Key(27)
    Frames(3)
    LOG("TEST note: after Escape the window is " .. (Shown() and "open" or "closed") .. " (the game's own edit line decides)")
    if Shown() then chat.CloseChat() Frames(2) end

    -- a held Enter: the repeats open nothing
    moho64ui_Key(13, '', 'down')
    Frames(2)
    check("Enter down opens it", Shown(), true)
    if Shown() then chat.CloseChat() Frames(2) end
    moho64ui_Key(13, '', 'down')
    Frames(2)
    moho64ui_Key(13, '', 'up')
    Frames(2)
    LOG("TEST note: a second down without an up (a repeat in a live window only): shown " .. tostring(Shown()))
    if Shown() then chat.CloseChat() Frames(2) end

    -- an input-modal dialog takes Enter: the chat stays closed
    local UIUtil = import('/lua/ui/uiutil.lua')
    local Group = import('/lua/maui/group.lua').Group
    local modal = Group(GetFrame(0))
    modal.Width:Set(10) modal.Height:Set(10)
    modal.Left:Set(0) modal.Top:Set(0)
    local got = 0
    UIUtil.MakeInputModal(modal, function() got = got + 1 end, nil)
    Frames(2)
    moho64ui_Key(13)
    Frames(3)
    check("with an input-modal dialog up, Enter does not open the chat", Shown(), false)
    check("the dialog gets the Enter", got, 1)
    modal:Destroy()
    Frames(2)
    moho64ui_Key(13)
    Frames(3)
    check("the dialog gone, Enter opens the chat again", Shown(), true)
    if Shown() then chat.CloseChat() Frames(2) end

    LOG("TEST done: " .. failed .. " failed")
end)
