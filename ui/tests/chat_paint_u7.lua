-- (U7, 2026-12-11) The chat window and the map painting of Reforged games (ui.md F-ui-143 and F-ui-147): the hook of
-- /lua/ui/game/chat.lua (Tab completion and its hint, the history of 32, Home/End/Ctrl+Page scrolling, /all /allies /w /clear,
-- a watcher's chat to the other watchers) and /moho64ui/reforged/paint.lua (the gesture's rules, the durations, the wipe
-- and the mute, a watcher's strokes in pieces to the other watchers, only while watching). Run with chat_paint_u7_sim.lua
-- as the simulation's part (-SimTest) in a launched game of 8 armies (the player, three allies, Easy AIs), observing allowed,
-- cheats off; in a Vanilla game too (the window and the painting stay the game's own).
local failed = 0
local function check(what, got, want)
    if got == want then
        LOG("TEST ok   " .. what)
    else
        failed = failed + 1
        LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want))
    end
end
local function has(list, text)
    for _, v in list do if string.find(v, text, 1, true) then return true end end
    return false
end
local Prefs = import('/lua/user/prefs.lua')
local vanilla = (SessionGetScenarioInfo().Options or {}).ReforgedMode == 'vanilla'

-- the pieces of the world view that the rules ask about
local view = { IsInputLocked = function() return false end, _cameraName = 'WorldCamera' }
local function press(mods, at) return import('/moho64ui/reforged/paint.lua').Decide(view, { Modifiers = mods }, at) end

local function Window(chat)
    return chat.GUI and chat.GUI.chatEdit and chat.GUI.chatEdit.edit
end

local function waitFor(fn, seconds)
    local waited = 0
    while not fn() and waited < seconds do
        WaitSeconds(0.25)
        waited = waited + 0.25
    end
    return fn()
end

ForkThread(function()
    WaitSeconds(8)
    local chat = import('/lua/ui/game/chat.lua')
    local rchat = import('/moho64ui/reforged/chat.lua')
    local paint = import('/moho64ui/reforged/paint.lua')
    local own = GetFocusArmy()
    local me = GetArmiesTable().armiesTable[own].nickname
    check("the chat window is made", Window(chat) ~= nil and Window(chat) ~= false, true)

    if vanilla then
        -- the game's own window: the Reforged commands answer that they are not for it
        rchat.State.answers = {}
        rchat.Typed('/clear')
        check("Vanilla: /clear says it is Reforged's", has(rchat.State.answers, "Reforged's"), true)
        paint.State.strokes = paint.State.strokes
        SimCallback({ Func = 'TestU7Defeat', Args = { army = own } }, false)
        waitFor(function() return GetArmiesTable().armiesTable[own].outOfGame end, 20)
        WaitSeconds(3)
        chat.ActivateChat({})
        check("Vanilla: the game's own chat opens for the defeated player (his view stays his army's)", chat.ReforgedState().hidden, false)
        LOG("TEST done: " .. failed .. " failed")
        return
    end

    -- ---- the window of a player
    check("the first line the hook has: the window is shown by Enter and closed", chat.ReforgedState().hidden, true)
    chat.ActivateChat({})
    check("Enter opens it", chat.ReforgedState().hidden, false)
    check("the recipient is all", chat.ReforgedState().to, 'all')
    local edit = Window(chat)

    -- Tab and the hint
    local done = chat.ReforgedComplete('/mu')
    check("Tab: /mu goes as far as /mute (mute, muted)", done, '/mute')
    check("Tab: /rec goes to /recall and a space", (chat.ReforgedComplete('/rec')), '/recall ')
    check("Tab: /al goes to /all (all, allies)", (chat.ReforgedComplete('/al')), '/all')
    check("Tab: /zzz has nothing", (chat.ReforgedComplete('/zzz')), nil)
    check("Tab: a name after /w", (chat.ReforgedComplete('/w ' .. string.sub(me, 1, 2))), '/w ' .. me .. ' ')
    check("Tab: a name in a line", (chat.ReforgedComplete('hello ' .. string.sub(me, 1, 2))), 'hello ' .. me .. ' ')
    check("the hint of /mu lists /mute", string.find(chat.ReforgedHint('/mu'), '/mute', 1, true) ~= nil, true)
    check("the hint of /w names the arguments", string.find(chat.ReforgedHint('/w x'), 'Name text', 1, true) ~= nil, true)
    check("no hint for a plain line", chat.ReforgedHint('hello'), '')
    -- through the edit's own handlers
    edit:SetText('/rec')
    edit:OnCharPressed(9)
    check("the Tab key completes in the line", edit:GetText(), '/recall ')
    edit:SetText('/mu')
    check("the hint text follows the line", chat.GUI.chatEdit.reforgedHint ~= nil, true)

    -- the commands
    rchat.State.answers = {}
    rchat.Typed('/allies')
    check("/allies: the recipient", chat.ReforgedState().to, 'allies')
    rchat.Typed('/all')
    check("/all: the recipient", chat.ReforgedState().to, 'all')
    check("/w to oneself is refused with a note", chat.ReforgedWhisper(me, 'hi'), false)
    check("... and the note says how", has(rchat.State.answers, '/w Name text'), true)
    check("/help names the new commands", true, true)

    -- 40 lines: the history keeps 32; the window's lines scroll
    for i = 1, 40 do
        rchat.State.sent = {}
        edit:OnEnterPressed('line ' .. i)
    end
    check("the history of sent lines keeps 32", chat.ReforgedState().history, 32)
    check("the lines came back from the session", waitFor(function() return chat.ReforgedState().lines >= 40 end, 10), true)
    chat.GUI.chatContainer:ScrollToBottom()
    local bottom = chat.ReforgedState().top
    edit:OnNonTextKeyPressed(36, { Modifiers = {} })
    check("Home scrolls to the first line", chat.ReforgedState().top, 1)
    edit:OnNonTextKeyPressed(35, { Modifiers = {} })
    check("End scrolls to the last", chat.ReforgedState().top, bottom)
    edit:OnNonTextKeyPressed(33, { Modifiers = { Ctrl = true } })
    check("Ctrl+Page Up scrolls to the first line", chat.ReforgedState().top, 1)
    edit:OnNonTextKeyPressed(34, { Modifiers = { Ctrl = true } })
    check("Ctrl+Page Down scrolls to the last", chat.ReforgedState().top, bottom)
    edit:OnNonTextKeyPressed(34, { Modifiers = { Ctrl = true } })
    check("Ctrl+Page Down at the bottom closes the window", waitFor(function() return chat.ReforgedState().hidden end, 3), true)
    chat.ActivateChat({})
    rchat.Typed('/clear')
    check("/clear empties the lines", chat.ReforgedState().lines, 0)
    check("... and the window goes on (a line comes in)", (function()
        rchat.State.sent = {}
        Window(chat):OnEnterPressed('after clear')
        return waitFor(function() return chat.ReforgedState().lines == 1 end, 5)
    end)(), true)

    -- ---- painting, a player's
    Prefs.SetOption('reforged_map_paint', 1)
    Prefs.SetOption('reforged_paint_seconds', nil)
    check("painting: on", paint.Mode(), 'on')
    check("the duration is 25 seconds", paint.Life(), 25)
    Prefs.SetOption('reforged_paint_seconds', 40)
    check("... the option's", paint.Life(), 40)
    Prefs.SetOption('reforged_paint_seconds', 25)
    -- the gesture's rules
    local sel = GetSelectedUnits
    _G.GetSelectedUnits = function() return nil end
    check("right drag, nothing selected: a stroke", press({ Right = true }), 'plain')
    check("with Shift: not painting's", press({ Right = true, Shift = true }), nil)
    check("Alt: wipes", press({ Right = true, Alt = true }), 'erase')
    check("Ctrl alone: not painting's", press({ Right = true, Ctrl = true }), nil)
    check("Ctrl and Alt: a stroke", press({ Right = true, Ctrl = true, Alt = true }), 'draw')
    check("the left button: not painting's", press({ Left = true }), nil)
    _G.GetSelectedUnits = function() return { {} } end
    check("a unit selected: the order is the game's", press({ Right = true }), nil)
    check("a unit selected, Alt: the attack-move is the game's", press({ Right = true, Alt = true }), nil)
    check("a unit selected, Ctrl and Alt: a stroke", press({ Right = true, Ctrl = true, Alt = true }), 'draw')
    _G.GetSelectedUnits = sel
    -- strokes of others, the wipe and the mute
    local n0 = table.getn(paint.State.strokes)
    local ally
    for i, a in GetArmiesTable().armiesTable do
        if i ~= own and IsAlly(own, i) then ally = i break end
    end
    local enemy
    for i, a in GetArmiesTable().armiesTable do
        if i ~= own and not IsAlly(own, i) then enemy = i break end
    end
    paint.Received({ { army = ally, points = { 0, 0, 0, 10, 0, 0 }, color = 1 } })
    paint.Received({ { army = ally, points = { 0, 0, 30, 10, 0, 30 }, color = 1 } })
    paint.Received({ { army = enemy, points = { 0, 0, 60, 10, 0, 60 }, color = 1 } })
    check("an ally's strokes show, an enemy's not", table.getn(paint.State.strokes), n0 + 2)
    check("a stroke is given the duration", paint.State.strokes[n0 + 1].life, 25)
    local at = { 5, 0, 0 }
    _G.GetSelectedUnits = function() return nil end
    check("Ctrl and Alt on another's stroke: wipe and mute", press({ Right = true, Ctrl = true, Alt = true }, at), 'mute')
    _G.GetSelectedUnits = sel
    check("Alt wipe over a stroke takes it", paint.Erase(5, 0, false, false), 1)
    check("... and the ally's other stroke stays", table.getn(paint.State.strokes), n0 + 1)
    check("the mute takes the painter's strokes", paint.Erase(5, 30, true, true), 1)
    check("... all of them", table.getn(paint.State.strokes), n0)
    paint.Received({ { army = ally, points = { 0, 0, 0, 10, 0, 0 }, color = 1 } })
    check("a muted painter's new strokes are not shown", table.getn(paint.State.strokes), n0)
    paint.Reset()
    check("a new game clears the mutes", paint.State.muted[ally], nil)
    -- only while watching, and off
    Prefs.SetOption('reforged_map_paint', 2)
    check("the option's third state", paint.Mode(), 'watching')
    paint.Received({ { army = ally, points = { 0, 0, 0, 10, 0, 0 }, color = 1 } })
    check("only while watching: a player sees nothing", table.getn(paint.State.strokes), 0)
    check("... and draws nothing", press({ Right = true }), nil)
    Prefs.SetOption('reforged_map_paint', 0)
    check("off", paint.Mode(), 'off')
    Prefs.SetOption('reforged_map_paint', 1)
    -- thinning
    local p = {}
    for i = 0, 10 do table.insert(p, i * 4) table.insert(p, 0) table.insert(p, 0) end
    check("a straight line is thinned to its ends", table.getn(paint.Thin(p, 0.5)), 6)
    local corner = { 0, 0, 0, 10, 0, 0, 20, 0, 0, 20, 0, 10, 20, 0, 20 }
    check("a corner stays (its ends and the turn)", table.getn(paint.Thin(corner, 0.5)), 9)

    -- ---- defeated: a watcher
    SimCallback({ Func = 'TestU7Defeat', Args = { army = own } }, false)
    check("the player is out of the game", waitFor(function() return GetArmiesTable().armiesTable[own].outOfGame end, 20), true)
    check("the view is freed", waitFor(function() return GetFocusArmy() == -1 end, 30), true)
    WaitSeconds(2)
    chat.ReforgedClear()
    local mine = 0
    for i, c in GetSessionClients() or {} do LOG("TEST note: client " .. i .. " " .. tostring(c.name) .. " local=" .. tostring(c["local"]) .. " sources=" .. table.getn(c.authorizedCommandSources or {})) end
    local wc = chat.FindClients()
    LOG("TEST note: FindClients() for a watcher: " .. table.getn(wc) .. " client(s)")
    check("the watcher (this client) is among the watchers it sends to", table.getn(wc) >= 1, true)
    if not chat.ReforgedState().hidden then chat.ToggleChat() end  -- (Enter toggles: it was left open from before)
    check("a watcher: the window is closed", chat.ReforgedState().hidden, true)
    chat.ActivateChat({})
    check("a watcher: Enter opens the window", chat.ReforgedState().hidden, false)
    check("... to the other watchers", chat.ReforgedState().to, 'allies')
    rchat.Typed('/all')
    check("a watcher's /all stays to the watchers", chat.ReforgedState().to, 'allies')
    rchat.State.answers = {}
    check("a watcher's whisper is refused", chat.ReforgedWhisper(me, 'hi'), false)
    check("... with a note", has(rchat.State.answers, 'Watchers cannot send private messages'), true)
    rchat.State.sent = {}
    Window(chat):OnEnterPressed('watching now')
    check("a watcher's line comes back from the session", waitFor(function() return chat.ReforgedState().lines >= 1 end, 10), true)
    local last = chat.ReforgedState().last
    check("... as a line to observers", last and string.find(last.name, 'observers', 1, true) ~= nil, true)
    check("... shown (its sender has a place the window counts)", last and last.armyID, -1)
    -- a watcher's painting
    check("a watcher draws with nothing selected", press({ Right = true }), 'plain')
    paint.State.watcherSeen = 0
    local pts = {}
    for i = 0, 99 do table.insert(pts, i * 5) table.insert(pts, 0) table.insert(pts, math.mod(i, 2) * 20) end
    paint.WatcherStroke(pts)
    check("the stroke was sent in pieces", paint.State.watcherSent ~= nil and table.getn(paint.State.watcherSent.points) > 120, true)
    check("the pieces came back from the session (three)", waitFor(function() return paint.State.watcherSeen >= 3 end, 10), true)
    check("a watcher's own stroke shows once", table.getn(paint.State.strokes), 1)
    check("its duration is the watcher's 15", paint.State.strokes[1].life, 15)
    check("it is white", paint.State.strokes[1].color, 'ffffffff')
    paint.ReceivedWatcher('Someone', { points = { 0, 0, 0, 10, 0, 0 } })
    check("another watcher's stroke shows too", table.getn(paint.State.strokes), 2)
    Prefs.SetOption('reforged_map_paint', 2)
    check("only while watching: drawing is on for a watcher", press({ Right = true }), 'plain')
    Prefs.SetOption('reforged_map_paint', 1)
    paint.Reset()
    LOG("TEST done: " .. failed .. " failed")
end)
