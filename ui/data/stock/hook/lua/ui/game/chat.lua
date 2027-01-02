-- [U7] (2026-12-11) The chat window of Reforged games (ours; ui.md F-ui-143): watchers and defeated players can chat (to the
-- other watchers only), the history of sent lines is kept to 32, Ctrl+Page Up / Page Down, Home and End scroll the lines,
-- Tab completes a command or a player's name with a hint of the matching commands, and the commands /all, /allies,
-- /whisper (/w, /pm) and /clear (/moho64ui/reforged/chat.lua). This file is a hook: the program reads it after the game's
-- own /lua/ui/game/chat.lua as one chunk, so it sees that file's local tables (GUI, ChatTo, chatHistory, commandHistory,
-- ToStrings, ChatOptions). A Vanilla game keeps the game's window as it is.
local function ReforgedGame()
    local ok, vanilla = pcall(function() return import('/moho64ui/reforged/mode.lua').Vanilla() end)
    return ok and not vanilla
end

-- [m28] (2026-12-29) the built-in M28 plays in this game
local function M28InGame()
    for _, m in rawget(_G, '__active_mods') or {} do
        if m.uid == '7b0d2c54-1f7e-4c1b-9a35-m28reforged332' then return true end
    end
    return false
end

-- a watcher of the game (not of a replay: the game's window stays closed there)
local function Watching()
    return GetFocusArmy() == -1 and ReforgedGame() and not SessionIsReplay()
end

-- [replay chat] (ours; TODO 357) a replay in the Reforged interface: the window opens there too, to read only
local function Reading()
    return SessionIsReplay() and ReforgedGame()
end

local function Say(text)
    pcall(function() import('/moho64ui/reforged/chat.lua').Say(text) end)
end

-- [ui5] (2026-12-19, PR-113) The kind of line /moho64ui/reforged/playerlines.lua posts (a player left, rejoined, an army taken over): the
-- player's name in his colour, then the words, no "to all:" between (the entry's name is the sender and the empty text of its kind).
ToStrings.reforgedline = { text = '', caps = '', colorkey = 'all_color' }

-- the label of "to allies" is "to observers" for a watcher (their lines reach the other watchers only)
local AlliesTextU7, AlliesCapsU7 = ToStrings.allies.text, ToStrings.allies.caps
local function Labels()
    if Watching() then
        ToStrings.allies.text = '<LOC chat_u7_0000>to observers:'
        ToStrings.allies.caps = '<LOC chat_u7_0001>To Observers:'
    else
        ToStrings.allies.text, ToStrings.allies.caps = AlliesTextU7, AlliesCapsU7
    end
end

-- A watcher's lines come from a name that is no army: given a plain colour and a place that no line counts as the
-- player's own, so that none of the window's army lookups fails.
local GetArmyDataBeforeU7 = GetArmyData
function GetArmyData(army)
    local data = GetArmyDataBeforeU7(army)
    if data == nil and type(army) == 'string' and ReforgedGame() then
        if GetFocusArmy() == -1 then ChatOptions[-1] = true end
        return { nickname = army, color = 'ffffffff', faction = 0, ArmyID = (GetFocusArmy() == -1) and -1 or nil }
    end
    return data
end

-- The clients a watcher's line goes to: the other watchers. The game's list holds the clients that command no army; a
-- player whose army is out of the game and who watches now is a watcher too (the session still lists his seat), so
-- every client whose armies are all out of the game counts, and none that has an army in it.
local FindClientsBeforeU7 = FindClients
function FindClients(id)
    if id == nil and GetFocusArmy() == -1 and ReforgedGame() then
        local alive = {}
        for _, info in GetArmiesTable().armiesTable do
            if not info.outOfGame then
                for _, src in info.authorizedCommandSources or {} do alive[src] = true end
            end
        end
        local out = {}
        for index, client in GetSessionClients() do
            local live = false
            for _, src in client.authorizedCommandSources or {} do
                if alive[src] then live = true end
            end
            if not live then table.insert(out, index) end
        end
        return out
    end
    return FindClientsBeforeU7(id)
end

-- the window opened for a watcher: what the game's ToggleChat does for a player
local ToggleChatBeforeU7 = ToggleChat
function ToggleChat()
    if GUI.bg:IsHidden() and (Watching() or Reading()) then
        Labels()
        ChatOptions[-1] = true
        GUI.bg:Show()
        GUI.chatEdit.edit:AcquireFocus()
        if not GUI.bg.pinned then
            GUI.bg:SetNeedsFrameUpdate(true)
            GUI.bg.curTime = 0
        end
        for i, v in GUI.chatLines do
            v:SetNeedsFrameUpdate(false)
            v:Show()
            v.OnFrame = nil
        end
        return
    end
    return ToggleChatBeforeU7()
end

local ActivateChatBeforeU7 = ActivateChat
function ActivateChat(modifiers)
    if Reading() then return ToggleChat() end
    if Watching() then
        ChatTo:Set('allies')
        ToggleChat()
        return
    end
    Labels()
    return ActivateChatBeforeU7(modifiers)
end

-- a watcher sends no private message (it would reach the player's client, which no watcher's line does)
local CreateChatListBeforeU7 = CreateChatList
function CreateChatList(parent)
    if Watching() then
        Say("Watchers cannot send private messages")
        local none = Group(GUI.chatEdit)
        none:DisableHitTest()
        none.Width:Set(1)
        none.Height:Set(1)
        return none
    end
    return CreateChatListBeforeU7(parent)
end

-- ---- what the commands do (called from /moho64ui/reforged/chat.lua)

-- 'all' or 'allies' as the recipient (a watcher's lines go to the watchers either way)
function ReforgedSetRecipient(to)
    if not GUI.chatEdit then return false end
    Labels()
    if GetFocusArmy() == -1 then to = 'allies' end
    ChatTo:Set(to)
    if GUI.bg:IsHidden() then ToggleChat() end
    return true
end

local function ArmyOf(name)
    local n = tonumber(name)
    local armies = GetArmiesTable().armiesTable
    if n and armies[n] then return n end
    local key = string.lower(tostring(name))
    for i, a in armies do
        if a.human and string.lower(a.nickname or '') == key then return i end
    end
end

-- A private line, or only the private recipient when there is no text: true when it was done.
function ReforgedWhisper(name, text)
    if GetFocusArmy() == -1 then
        Say("Watchers cannot send private messages")
        return false
    end
    local to = ArmyOf(name)
    if not to or to == GetFocusArmy() then
        Say("/w Name text: the name of another player of this game (or the army number)")
        return false
    end
    if text == nil or text == '' then
        ChatTo:Set(to)
        if GUI.bg:IsHidden() then ToggleChat() end
        return true
    end
    local msg = { to = to, Chat = true, text = text }
    SessionSendChatMessage(FindClients(to), msg)
    msg.echo = true
    ReceiveChat(GetArmyData(to).nickname, msg)
    return true
end

-- the lines on screen gone
function ReforgedClear()
    for i = table.getn(chatHistory), 1, -1 do table.remove(chatHistory, i) end
    if GUI.chatContainer then
        GUI.chatContainer.prevtabsize = -1
        GUI.chatContainer.top = 1
        GUI.chatContainer:CalcVisible()
    end
end

-- ---- Tab: a command, or a player's name

-- the words that begin like `word` (case ignored), sorted
local function Matching(list, word)
    local out = {}
    local key = string.lower(word)
    local seen = {}
    for _, w in list do
        if string.lower(string.sub(w, 1, string.len(key))) == key and not seen[w] then
            seen[w] = true
            table.insert(out, w)
        end
    end
    table.sort(out)
    return out
end

-- the longest start that all of them share
local function Common(list)
    local first = list[1]
    local n = string.len(first)
    for _, w in list do
        local i = 1
        while i <= n and i <= string.len(w) and string.lower(string.sub(w, i, i)) == string.lower(string.sub(first, i, i)) do i = i + 1 end
        n = i - 1
    end
    return string.sub(first, 1, n)
end

local function Players()
    local out = {}
    for _, a in GetArmiesTable().armiesTable do
        if a.human and a.nickname then table.insert(out, a.nickname) end
    end
    for _, c in GetSessionClients() or {} do
        if c.name then table.insert(out, c.name) end
    end
    return out
end

local function Names()
    local ok, list = pcall(function() return import('/moho64ui/reforged/chat.lua').CommandNames() end)
    return ok and list or {}
end

-- What Tab does to `text`: the new text (nil: nothing to complete) and the matches it saw.
function ReforgedComplete(text)
    local _, _, slash, word = string.find(text, '^(/)(%a*)$')
    if slash then
        local list = Matching(Names(), word)
        if not list[1] then return nil, list end
        local done = '/' .. Common(list)
        if table.getn(list) == 1 then done = done .. ' ' end
        if done == text then return nil, list end
        return done, list
    end
    local _, _, before, last = string.find(text, '^(.*%s)(%S+)$')
    if not before then
        before, last = '', text
        if last == '' then return nil, {} end
    end
    local list = Matching(Players(), last)
    if not list[1] then return nil, list end
    local done = Common(list)
    if table.getn(list) == 1 then done = done .. ' ' end
    if done == last then return nil, list end
    return before .. done, list
end

-- the commands that begin as the line does, with their arguments, for the hint
function ReforgedHint(text)
    local _, _, word = string.find(text, '^/(%a*)$')
    if not word then
        local _, _, first = string.find(text, '^/(%a+)%s')
        if not first then return '' end
        local ok, usage = pcall(function() return import('/moho64ui/reforged/chat.lua').Usage(first) end)
        return ok and usage or ''
    end
    local list = Matching(Names(), word)
    local parts = {}
    for i, w in list do
        if i > 8 then table.insert(parts, '...') break end
        table.insert(parts, '/' .. w)
    end
    return table.concat(parts, '  ')
end

-- ---- the edit line

local CreateChatEditBeforeU7 = CreateChatEdit
function CreateChatEdit()
    local group = CreateChatEditBeforeU7()
    local ok, why = pcall(function()
        local edit = group.edit

        -- the hint above the line
        local hint = UIUtil.CreateText(group, '', 12, UIUtil.bodyFont)
        hint:SetColor('ffb8d8e8')
        hint:SetDropShadow(true)
        hint:DisableHitTest()
        hint.Left:Set(function() return group.Left() + 35 end)
        hint.Bottom:Set(function() return group.Top() - 1 end)
        hint.Depth:Set(function() return edit.Depth() + 1 end)
        group.reforgedHint = hint
        edit.OnTextChanged = function(self, new, old)
            local text = ''
            if ReforgedGame() then text = ReforgedHint(new or '') end
            hint:SetText(text)
        end

        -- Tab, and the other keys
        local CharBefore = edit.OnCharPressed
        edit.OnCharPressed = function(self, charcode)
            if charcode == 9 and ReforgedGame() then
                local done, list = ReforgedComplete(self:GetText())
                if done then
                    self:SetText(done)
                    self:SetCaretPosition(string.len(done))
                elseif list and table.getn(list) > 1 then
                    hint:SetText(table.concat(list, '  '))
                end
                GUI.bg.curTime = 0
                return true
            end
            return CharBefore(self, charcode)
        end

        local KeyBefore = edit.OnNonTextKeyPressed
        edit.OnNonTextKeyPressed = function(self, charcode, event)
            if ReforgedGame() then
                local ctrl = event.Modifiers and event.Modifiers.Ctrl
                local up = charcode == 36 or (ctrl and charcode == 33)       -- Home, Ctrl+Page Up
                local down = charcode == 35 or (ctrl and charcode == 34)     -- End, Ctrl+Page Down
                if up or down then
                    GUI.bg.curTime = 0
                    local before = GUI.chatContainer.top
                    if up then
                        GUI.chatContainer:ScrollSetTop(nil, 1)
                    else
                        GUI.chatContainer:ScrollToBottom()
                        -- (Ctrl+Page Down with the lines already at the bottom: the window closes)
                        if ctrl and charcode == 34 and before == GUI.chatContainer.top then
                            ForkThread(function() ToggleChat() end)
                        end
                    end
                    return true
                end
            end
            return KeyBefore(self, charcode, event)
        end

        -- a watcher's line to a private recipient is not sent; the history keeps its last 32 lines
        local EnterBefore = edit.OnEnterPressed
        edit.OnEnterPressed = function(self, text)
            if ReforgedGame() and GetFocusArmy() == -1 and type(ChatTo()) == 'number' then
                ChatTo:Set('allies')
                Say("Watchers cannot send private messages")
                return
            end
            EnterBefore(self, text)
            if ReforgedGame() then
                while table.getn(commandHistory) > 32 do table.remove(commandHistory, 1) end
            end
        end
    end)
    if not ok then WARN("Reforged chat window: " .. tostring(why)) end
    return group
end

-- what the window holds, for the tests
function ReforgedState()
    local state = { to = ChatTo(), lines = table.getn(chatHistory), history = table.getn(commandHistory),
                    top = GUI.chatContainer and GUI.chatContainer.top or false, hidden = true,
                    last = chatHistory[table.getn(chatHistory)] }
    if GUI.bg then state.hidden = GUI.bg:IsHidden() and true or false end
    return state
end

-- ---- [ui3] (2026-12-11, F-ui-144) The chat options window of Reforged games: the colours of the lines to all, to allies,
-- private, camera links and notices (eight colours), the font size (12-18), the fade time (5-30 s), the window's opacity
-- (20-100 %), a dark bar behind the lines while the window is closed, Enter to allies (Shift+Enter to all), camera links
-- shown, "units given" and "resources given" lines hidden, a reset, and the players' own filters. Saved in the profile's
-- "chatoptions" (/moho64ui/reforged/chat.lua Option reads it); the lines change when Ok is pressed. A Vanilla game keeps the
-- game's window.
local function RChat() return import('/moho64ui/reforged/chat.lua') end

local function ChatOption(key)
    local ok, v = pcall(function() return RChat().Option(key) end)
    return ok and v or nil
end

-- Enter and Shift+Enter swapped by the option
local ActivateChatBeforeUI3 = ActivateChat
function ActivateChat(modifiers)
    if ReforgedGame() and ChatOption('enter_allies') then
        local swapped = {}
        for k, v in modifiers or {} do swapped[k] = v end
        swapped.Shift = not swapped.Shift
        modifiers = swapped
    end
    return ActivateChatBeforeUI3(modifiers)
end

-- the dark bar behind the lines of the feed (the window closed); ReforgedBars counts the lines given one, for the tests
ReforgedBars = 0
local SetupChatScrollBeforeUI3 = SetupChatScroll
function SetupChatScroll()
    SetupChatScrollBeforeUI3()
    local calc = GUI.chatContainer.CalcVisible
    GUI.chatContainer.CalcVisible = function(self)
        calc(self)
        if GUI.bg and GUI.bg:IsHidden() and ReforgedGame() and ChatOption('feed_bar') then
            for _, line in GUI.chatLines do
                if line.text:GetText() ~= '' then
                    ReforgedBars = ReforgedBars + 1
                    line.textBG:SetSolidColor('aa000000')
                    line.nameBG:SetSolidColor('aa000000')
                end
            end
        end
    end
end

-- what the window holds now, and what its buttons do, for the tests: Config.set(key, value), Config.ok(), Config.reset(),
-- Config.cancel(), Config.temp (the changes not yet kept), Config.keys (the settings the window has controls for)
ReforgedConfig = false

function ReforgedConfigOptions() return ChatOptions end

local function ReforgedConfigWindow()
    import('/lua/ui/game/multifunction.lua').CloseMapDialog()
    local rchat = RChat()
    for i, c in rchat.Colors do chatColors[i] = c end
    local windowTextures = {
        tl = UIUtil.SkinnableFile('/game/panel/panel_brd_ul.dds'),
        tr = UIUtil.SkinnableFile('/game/panel/panel_brd_ur.dds'),
        tm = UIUtil.SkinnableFile('/game/panel/panel_brd_horz_um.dds'),
        ml = UIUtil.SkinnableFile('/game/panel/panel_brd_vert_l.dds'),
        m = UIUtil.SkinnableFile('/game/panel/panel_brd_m.dds'),
        mr = UIUtil.SkinnableFile('/game/panel/panel_brd_vert_r.dds'),
        bl = UIUtil.SkinnableFile('/game/panel/panel_brd_ll.dds'),
        bm = UIUtil.SkinnableFile('/game/panel/panel_brd_lm.dds'),
        br = UIUtil.SkinnableFile('/game/panel/panel_brd_lr.dds'),
        borderColor = 'ff415055',
    }
    GUI.config = Window(GetFrame(0), '<LOC chat_0008>Chat Options', nil, nil, nil, true, true, 'chat_config', nil, windowTextures)
    GUI.config.Depth:Set(GetFrame(0):GetTopmostDepth() + 1)
    Tooltip.AddButtonTooltip(GUI.config._closeBtn, 'chat_close')
    GUI.config.Top:Set(function() return math.max(GetFrame(0).Top() + 10, GetFrame(0).Bottom() - 700) end)
    GUI.config.Width:Set(360)
    LayoutHelpers.AtHorizontalCenterIn(GUI.config, GetFrame(0))
    LayoutHelpers.ResetRight(GUI.config)
    GUI.config.OnClose = function(self)
        GUI.config:Destroy()
        GUI.config = false
        ReforgedConfig = false
    end

    local group = Group(GUI.config:GetClientGroup())
    LayoutHelpers.FillParent(group, GUI.config:GetClientGroup())
    local temp = {}
    local controls = {}      -- [key] = { kind, control }
    local keys = {}
    local function Held(key)  -- what the setting is now (a change not yet kept first)
        if temp[key] ~= nil then return temp[key] end
        local v = ChatOptions[key]
        if v == nil then v = rchat.Defaults[key] end
        return v
    end
    local function Set(key, value)
        temp[key] = value
    end
    local function Label(text, x, y, bold)
        local t = UIUtil.CreateText(group, text, 14, bold and "Arial Bold" or "Arial")
        LayoutHelpers.AtLeftTopIn(t, group, x, y)
        return t
    end

    local y = 5
    Label('<LOC chat_0013>Message Colors', 5, y, true)
    y = y + 24
    local colorRows = {
        { 'all_color', 'All', 'allies_color', 'Allies' },
        { 'priv_color', 'Private', 'link_color', 'Camera Links' },
        { 'notify_color', 'Notices' },
    }
    for _, row in colorRows do
        for i = 1, 3, 2 do
            local key, name = row[i], row[i + 1]
            if key then
                local x = (i == 1) and 5 or 180
                local combo = BitmapCombo(group, chatColors, tonumber(Held(key)) or rchat.Defaults[key], true, nil, "UI_Tab_Rollover_01", "UI_Tab_Click_01")
                LayoutHelpers.AtLeftTopIn(combo, group, x, y)
                combo.Width:Set(55)
                combo.key = key
                combo.OnClick = function(self, index) Set(self.key, index) end
                Label(name, x + 62, y + 3)
                controls[key] = { 'color', combo }
                table.insert(keys, key)
            end
        end
        y = y + 30
    end
    y = y + 6

    local function Slider(key, name, min, max, scale)
        Label(name, 5, y)
        local slider = IntegerSlider(group, false, min, max, 1, UIUtil.SkinnableFile('/slider02/slider_btn_up.dds'),
            UIUtil.SkinnableFile('/slider02/slider_btn_over.dds'), UIUtil.SkinnableFile('/slider02/slider_btn_down.dds'),
            UIUtil.SkinnableFile('/dialogs/options-02/slider-back_bmp.dds'))
        LayoutHelpers.AtLeftTopIn(slider, group, 5, y + 20)
        slider.Width:Set(240)
        local value = UIUtil.CreateText(group, '', 14, "Arial")
        LayoutHelpers.AtLeftTopIn(value, group, 255, y + 20)
        slider.key = key
        slider.scale = scale
        slider.OnValueSet = function(self, v) Set(self.key, v / self.scale) end
        slider.OnValueChanged = function(self, v) value:SetText(string.format('%3d', v)) end
        slider:SetValue(math.floor((tonumber(Held(key)) or rchat.Defaults[key]) * scale + 0.5))
        controls[key] = { 'slider', slider }
        table.insert(keys, key)
        y = y + 54
    end
    Slider('font_size', 'Chat Font Size', 12, 18, 1)
    Slider('fade_time', 'Window Fade Time (seconds)', 5, 30, 1)
    Slider('win_alpha', 'Window Opacity (%)', 20, 100, 100)

    local function Check(key, name, x)
        local box = UIUtil.CreateCheckboxStd(group, '/dialogs/check-box_btn/radio')
        LayoutHelpers.AtLeftTopIn(box, group, x or 5, y)
        local t = UIUtil.CreateText(group, name, 14, "Arial")
        LayoutHelpers.RightOf(t, box, 4)
        LayoutHelpers.AtVerticalCenterIn(t, box)
        box.key = key
        box.OnCheck = function(self, checked) Set(self.key, checked and true or false) end
        box:SetCheck(Held(key) and true or false, true)
        controls[key] = { 'check', box }
        table.insert(keys, key)
        y = y + 26
    end
    Check('feed_bar', 'Dark bar behind the lines of the feed')
    Check('enter_allies', 'Enter sends to allies (Shift+Enter to all)')
    Check('links', 'Show camera links')
    Check('hide_units_given', 'Hide "units given" lines')
    Check('hide_resources_given', 'Hide "resources given" notices')
    y = y + 6

    Label('<LOC chat_0012>Message Filters', 5, y, true)
    y = y + 24
    local players = {}
    local m28 = M28InGame()  -- (it talks: its armies' lines can be switched off too)
    for i, v in GetArmiesTable().armiesTable do
        if v.human or (m28 and not v.civilian) then table.insert(players, { i, v.nickname }) end
    end
    local filterKeys = {}
    for n, p in players do
        local box = UIUtil.CreateCheckboxStd(group, '/dialogs/check-box_btn/radio')
        local x = (math.mod(n, 2) == 1) and 5 or 180
        LayoutHelpers.AtLeftTopIn(box, group, x, y)
        local t = UIUtil.CreateText(group, p[2], 14, "Arial")
        LayoutHelpers.RightOf(t, box, 4)
        LayoutHelpers.AtVerticalCenterIn(t, box)
        box.key = p[1]
        box.OnCheck = function(self, checked) Set(self.key, checked and true or false) end
        box:SetCheck(ChatOptions[p[1]] and true or false, true)
        controls[p[1]] = { 'check', box }
        table.insert(filterKeys, p[1])
        if math.mod(n, 2) == 0 or n == table.getn(players) then y = y + 26 end
    end
    y = y + 8

    local function Reset()
        for key, c in controls do
            local default = rchat.Defaults[key]
            if default == nil and c[1] == 'check' then default = true end  -- (a player's lines shown)
            if default ~= nil then
                if c[1] == 'slider' then
                    c[2]:SetValue(math.floor(default * c[2].scale + 0.5))
                elseif c[1] == 'color' then
                    c[2]:SetItem(default)
                else
                    c[2]:SetCheck(default and true or false, true)
                end
                Set(key, default)
            end
        end
    end

    local resetBtn = UIUtil.CreateButtonStd(group, '/widgets02/small', '<LOC _Reset>', 16)
    LayoutHelpers.AtLeftTopIn(resetBtn, group, 5, y)
    LayoutHelpers.AtHorizontalCenterIn(resetBtn, group)
    resetBtn.OnClick = function(self) Reset() end

    local function Ok()
        ChatOptions = table.merged(ChatOptions, temp)
        Prefs.SetToCurrentProfile("chatoptions", ChatOptions)
        GUI.bg:OnOptionsSet()
        GUI.config:Destroy()
        GUI.config = false
        ReforgedConfig = false
    end
    local function Cancel()
        GUI.config:Destroy()
        GUI.config = false
        ReforgedConfig = false
    end
    local okBtn = UIUtil.CreateButtonStd(group, '/widgets02/small', '<LOC _Ok>', 16)
    LayoutHelpers.Below(okBtn, resetBtn, 4)
    LayoutHelpers.AtLeftIn(okBtn, group)
    okBtn.OnClick = function(self) Ok() end
    local cancelBtn = UIUtil.CreateButtonStd(group, '/widgets02/small', '<LOC _Cancel>', 16)
    LayoutHelpers.Below(cancelBtn, resetBtn, 4)
    LayoutHelpers.AtRightIn(cancelBtn, group)
    LayoutHelpers.ResetLeft(cancelBtn)
    cancelBtn.OnClick = function(self) Cancel() end
    GUI.config.Bottom:Set(function() return okBtn.Bottom() + 5 end)

    ReforgedConfig = { temp = temp, keys = keys, filters = filterKeys, controls = controls, set = Set, ok = Ok, reset = Reset, cancel = Cancel }
end

local CreateConfigWindowBeforeUI3 = CreateConfigWindow
function CreateConfigWindow()
    if not ReforgedGame() then return CreateConfigWindowBeforeUI3() end
    local ok, why = pcall(ReforgedConfigWindow)
    if not ok then
        WARN("Reforged chat options: " .. tostring(why))
        if GUI.config then pcall(function() GUI.config:Destroy() end) GUI.config = false end
        ReforgedConfig = false
        return CreateConfigWindowBeforeUI3()
    end
end

-- ---- [ui3] (2026-12-11, F-ui-091) Show Player Names "Allies Only": an enemy player's lines come from "Player <n>"; the
-- window's lookups of the army (colour, faction) still find the real one.
local ReforgedNameAlias = {}
local GetArmyDataBeforeNames = GetArmyData
function GetArmyData(army)
    if type(army) == 'string' and ReforgedNameAlias[army] then army = ReforgedNameAlias[army] end
    return GetArmyDataBeforeNames(army)
end

local ReceiveChatBeforeNames = ReceiveChat
function ReceiveChat(sender, msg)
    if ReforgedGame() and type(sender) == 'string' and type(msg) == 'table' then
        local ok, why = pcall(function()
            for index, a in GetArmiesTable().armiesTable do
                if a.nickname == sender then
                    local shown = RChat().ShownName(index, sender)
                    if shown ~= sender then
                        ReforgedNameAlias[shown] = sender
                        sender = shown
                    end
                    break
                end
            end
        end)
        if not ok then WARN("Reforged player names: " .. tostring(why)) end
    end
    return ReceiveChatBeforeNames(sender, msg)
end

-- [m28] (2026-12-29) The AIs' lines are seen. The game's window shows the lines of the armies marked in ChatOptions, and its CreateChat
-- marks the human ones alone: a line of an AI (M28's words, Reforged's own AIs when they are out or take over an army) went into
-- the history and was shown nowhere. Here the AIs' armies are marked as well, in a Reforged game and in any game with the built-in M28.
local CreateChatBeforeAIs = CreateChat
function CreateChat()
    if ReforgedGame() or M28InGame() then
        for i, v in GetArmiesTable().armiesTable do
            if not v.human and not v.civilian then ChatOptions[i] = true end
        end
    end
    return CreateChatBeforeAIs()
end

-- [m28] What `say` receives comes from army `army`: the window looks a sender up by the nickname, and two AIs may have the same one
-- (the first's colour, faction and filter would be taken for both).
local FromArmy = false
local GetArmyDataBeforeFrom = GetArmyData
function GetArmyData(army)
    local data = FromArmy and type(army) == 'string' and GetArmiesTable().armiesTable[FromArmy]
    if data then
        data.ArmyID = FromArmy
        return data
    end
    return GetArmyDataBeforeFrom(army)
end
function ReforgedFromArmy(army, say)
    FromArmy = army
    local ok, why = pcall(say)
    FromArmy = false
    if not ok then error(why, 0) end
end

-- the lines kept, for the tests
function ReforgedHistory() return chatHistory end

-- [wireup] (ours, 2026-12-12; ui.md F-ui-143) A click on a message in the open chat window copies the message's text to the
-- system clipboard (moho64ui_CopyToClipboard, engine 2026-12-12; nothing is read back). A line that carries a camera link
-- keeps the game's own click (it moves the camera). While the window is closed the lines of the feed take no click. Reforged
-- games only.
ReforgedCopies = 0   -- (for the tests: how many lines were copied)
ReforgedCopied = false -- (for the tests: the text of the last one)
local function LinesTakeClicks()
    if not GUI.chatLines or not ReforgedGame() or not moho64ui_CopyToClipboard then return end
    local open = GUI.bg and not GUI.bg:IsHidden()
    for _, line in GUI.chatLines do
        local mine = line
        local entry = line.EntryID and chatHistory[line.EntryID]
        if entry and line.text:GetText() ~= '' then
            if not line.reforgedCopy then
                line.reforgedCopy = true
                local before = line.textBG.HandleEvent
                mine.textBG.HandleEvent = function(self, event)
                    if event.Type == 'ButtonPress' and mine.EntryID then
                        local e = chatHistory[mine.EntryID]
                        local mods = event.Modifiers or {}
                        if e and not e.camera and not mods.Right and not mods.Middle and type(e.text) == 'string' then
                            ReforgedCopies = ReforgedCopies + 1
                            ReforgedCopied = e.text
                            pcall(moho64ui_CopyToClipboard, e.text)
                            return true
                        end
                    end
                    return before(self, event)
                end
            end
            if open then
                line.textBG:Enable()
            elseif not entry.camera then
                line.textBG:Disable()
            end
        end
    end
end

local SetupChatScrollBeforeCopy = SetupChatScroll
function SetupChatScroll()
    SetupChatScrollBeforeCopy()
    local calc = GUI.chatContainer.CalcVisible
    GUI.chatContainer.CalcVisible = function(self)
        calc(self)
        LinesTakeClicks()
    end
end

local ToggleChatBeforeCopy = ToggleChat
function ToggleChat()
    ToggleChatBeforeCopy()
    LinesTakeClicks()
end

-- [replay chat] (ours; TODO 357) The chat of a replay. A replay holds the players' orders, not their chat, which goes from one
-- client to another: so the lines this player is shown are kept in a small file beside the game's replay, on this PC only
-- (moho64ui_KeepChatLine: ui/user/replay_timeline.h), and come again at their time when the replay is watched. The AIs' lines
-- come with the replay's own simulation and are not kept. Enter opens the window in a replay as in a game: it takes no keys and
-- stays until it is closed, and in place of the edit line it says that it is for reading.
local Row = '^(%d+)\t(%w+)\t(%d)\t([^\t]*)\t(.*)$'
local Away = { '<LOC chat_ro_0000>A replay: the chat can be read, not written.', '<LOC chat_ro_0001>A replay. The players\' chat is not kept with this one.' }

local function Keep(sender, msg)
    if SessionIsReplay() or FromArmy or not rawget(_G, 'moho64ui_KeepChatLine') or not ReforgedGame() then return end
    if type(sender) ~= 'string' or type(msg) ~= 'table' or not msg.Chat or msg.ReforgedGift or type(msg.text) ~= 'string' then return end
    if msg.to ~= 'all' and msg.to ~= 'allies' and type(msg.to) ~= 'number' then return end
    for _, a in GetArmiesTable().armiesTable do
        if a.nickname == sender and not a.human then return end
    end
    moho64ui_KeepChatLine(string.format('%d\t%s\t%d\t%s\t%s', GameTick(), tostring(msg.to), msg.echo and 1 or 0,
        (string.gsub(sender, '%c', ' ')), (string.gsub(msg.text, '%c', ' '))))
end

local ReceiveChatBeforeKeep = ReceiveChat
function ReceiveChat(sender, msg)
    local ok, why = pcall(Keep, sender, msg)
    if not ok then WARN("Reforged chat: a line was not kept for the replay: " .. tostring(why)) end
    return ReceiveChatBeforeKeep(sender, msg)
end

-- the kept lines of this replay: { tick, to, echo, sender, text }, nil without a file
local function Kept()
    local all = rawget(_G, 'moho64ui_ReplayChat') and moho64ui_ReplayChat()
    if not all then return nil end
    local rows = {}
    for line in string.gfind(all, '[^\r\n]+') do
        local _, _, tick, to, echo, sender, text = string.find(line, Row)
        if tick then table.insert(rows, { tick = tonumber(tick), to = tonumber(to) or to, echo = echo == '1' or nil, sender = sender, text = text }) end
    end
    return rows
end

local rows, nextRow, lastTick = nil, 1, 0
local function ReplayBeat()
    local now = GameTick()
    if now < lastTick then   -- (the replay went back)
        ReforgedClear()
        nextRow = 1
    end
    lastTick = now
    while rows[nextRow] and rows[nextRow].tick <= now do
        local r = rows[nextRow]
        nextRow = nextRow + 1
        local ok, why = pcall(ReceiveChat, r.sender, { Chat = true, to = r.to, echo = r.echo, text = r.text })
        if not ok then WARN("Reforged chat: a replay's line: " .. tostring(why)) end
    end
end

local CreateChatBeforeReading = CreateChat
function CreateChat()
    CreateChatBeforeReading()
    if not Reading() then return end
    local group = GUI.chatEdit
    group.edit.AcquireFocus = function() end
    group.edit:AbandonFocus()
    group.OnHide = function(self, hidden) return not hidden end
    group:Hide()
    GUI.bg.OnFrame = function(self) self:SetNeedsFrameUpdate(false) end
    local note = UIUtil.CreateText(GUI.bg:GetClientGroup(), '', 13, UIUtil.bodyFont)
    note:SetColor('ffb8d8e8')
    note:SetDropShadow(true)
    note:DisableHitTest()
    note.Left:Set(function() return group.Left() + 8 end)
    note.Bottom:Set(function() return group.Bottom() - 1 end)
    note:SetText(LOC(Away[1]))
    if GUI.bg:IsHidden() then note:Hide() end
    GUI.bg.ReforgedNote = note
    -- (the replay's file is known once it plays)
    ForkThread(function()
        while GameTick() < 1 do WaitSeconds(0.1) end
        rows = Kept()
        if rows then import('/lua/ui/game/gamemain.lua').AddBeatFunction(ReplayBeat) else note:SetText(LOC(Away[2])) end
    end)
end
