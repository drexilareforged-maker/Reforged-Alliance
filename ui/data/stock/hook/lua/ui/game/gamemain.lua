-- FA Remastered: the first-start graphics check (requested: "if the PC can't hold 60 fps, turn ray tracing
-- off first, then step the preset down, and say so once"; "Make sure it does a pop up asking if the player wants to
-- lower settings"). This program's own, not the original's (this file is a hook: the program reads it after the
-- game's /lua/ui/game/gamemain.lua, which stays as it is). Every remastered look starts on at its highest; once per
-- profile, in the player's first game (not a replay), when the game has settled, the graphics card's time per frame
-- of the world's picture is measured (the host's moho64ui_MeasureFrameCost: the median of 120 frames, the card's own
-- time, not the frame interval that vertical sync holds at the screen's rate). Above 16.7 ms (60 frames a second) a
-- dialog asks whether to lower the settings. Only on "Lower settings": Ray Tracing goes first, then the Remastered
-- Preset one level at a time (options.lua's RemasterLowerStep), measured again after each step, until the card keeps
-- up or Low is reached (never Off, the original's look); then one note says what was changed. The changes go in as the
-- Options dialog's OK puts them in (optionslogic SetCurrent: each option's own `set`, the remaster_* console commands,
-- and the profile's options saved), so they stand as the player's own choice. Either way the profile's options then
-- hold remaster_first_start_check = 1 and the check never runs again for that profile. Without the host's measurement
-- (another program) nothing runs; a run without a window never finishes one (the card draws no frames), so it never
-- asks.
local RemasterUIUtil = import("/lua/ui/uiutil.lua")

-- What the check is doing and what it showed, for the tests: state 'waiting', 'measuring', 'asking', 'lowering',
-- 'fast' (no question), 'nothing' (slow, but nothing left to lower: no question), 'kept', 'lowered'; ms (the first
-- measurement), question and note (the dialogs' texts), dialog and noteDialog (the popups), steps (each step's
-- changes and the time measured after it).
RemasterFirstStart = { state = 'off', steps = {} }

local remasterCheckKey = 'remaster_first_start_check'
local remasterBudgetMs = 1000 / 60
local remasterLevelNames = { [0] = "Off", "Low", "Medium", "High", "Ultra", "Custom" }

local function RemasterLog(text)
    LOG("FA Remastered: the first-start graphics check: " .. text)
end

-- The check has run for this profile: noted in its options (beside the Options menu's own keys; the menu's Reset
-- drops it with the rest, and the check then runs once more).
local function RemasterCheckDone()
    local Prefs = import("/lua/user/prefs.lua")
    local profileOptions = Prefs.GetFromCurrentProfile('options') or {}
    profileOptions[remasterCheckKey] = 1
    Prefs.SetToCurrentProfile('options', profileOptions)
    SavePreferences()
end

-- The card's milliseconds a frame: a new measurement, waited for (the host's frames give it).
local function RemasterMeasure()
    RemasterFirstStart.state = 'measuring'
    moho64ui_MeasureFrameCost()
    local ms
    repeat
        WaitSeconds(0.1)
        ms = moho64ui_FrameCost()
    until ms
    return ms
end

-- Ray Tracing off first, then the Remastered Preset a level at a time, measured after each step; then the note.
local function RemasterLower(ms)
    local logic = import("/lua/options/optionslogic.lua")
    local looks = import("/lua/options/options.lua")
    RemasterFirstStart.state = 'lowering'
    local rayTracingOff, level = false, nil
    while ms > remasterBudgetMs do
        local current = logic.GetCurrent()
        local changes, stepLevel = looks.RemasterLowerStep(current)
        if not changes then break end
        for key, value in changes do current[key] = value end
        logic.SetCurrent(current)  -- (the Options dialog's OK: each changed option's `set`, then the profile saved)
        if changes.remaster_ray_tracing == 0 then rayTracingOff = true end
        level = stepLevel or level
        ms = RemasterMeasure()
        table.insert(RemasterFirstStart.steps, { changes = changes, ms = ms })
        RemasterLog(string.format("%s; the card now takes %.2f ms a frame",
            stepLevel and ("the Remastered Preset lowered to " .. remasterLevelNames[stepLevel]) or "Ray Tracing turned off", ms))
    end
    local named = logic.GetCurrent().remaster_preset
    local changed = {}
    if rayTracingOff then table.insert(changed, "Ray Tracing is now off") end
    if level then
        if named == level then
            table.insert(changed, "the Remastered Preset is at " .. remasterLevelNames[level])
        else
            table.insert(changed, "the remastered looks are lowered to the " .. remasterLevelNames[level] .. " level")
        end
    end
    local text = "To keep the game smooth, " .. table.concat(changed, " and ") .. ". "
    if ms > remasterBudgetMs then
        text = text .. string.format("Your graphics card still takes %.0f ms a frame: Render Scale in Options > Remastered can make it faster. ", ms)
    else
        text = text .. string.format("Your graphics card now takes %.0f ms a frame. ", ms)
    end
    text = text .. "Options > Remastered changes it back."
    RemasterFirstStart.note = text
    RemasterFirstStart.state = 'lowered'
    RemasterLog(text)
    RemasterFirstStart.noteDialog = RemasterUIUtil.ShowInfoDialog(GetFrame(0), text, "<LOC _Ok>")
end

function RemasterFirstStartCheck()
    if not moho64ui_MeasureFrameCost or SessionIsReplay() then return end
    if (import("/lua/user/prefs.lua").GetFromCurrentProfile('options') or {})[remasterCheckKey] then return end
    -- (settled: the loading screen is gone when the game's first frame runs this; the opening camera glide to the
    -- commander, StartupSequence above, is over after 2.5 s; and no cinematic shows)
    RemasterFirstStart.state = 'waiting'
    while GetGameTimeSeconds() < 5 or IsNISMode() do WaitSeconds(0.5) end
    local ms = RemasterMeasure()
    RemasterFirstStart.ms = ms
    if ms <= remasterBudgetMs then
        RemasterLog(string.format("the card takes %.2f ms a frame: fast enough for 60 frames a second", ms))
        RemasterCheckDone()
        RemasterFirstStart.state = 'fast'
        return
    end
    local logic = import("/lua/options/optionslogic.lua")
    if not import("/lua/options/options.lua").RemasterLowerStep(logic.GetCurrent()) then
        RemasterLog(string.format("the card takes %.2f ms a frame, but the remastered looks are as low as they go: no question", ms))
        RemasterCheckDone()
        RemasterFirstStart.state = 'nothing'
        return
    end
    while IsNISMode() do WaitSeconds(0.5) end
    local text = string.format("Your graphics card takes %.0f ms a frame; 60 frames a second need under 16.7. Lowering the settings keeps the game smooth: Ray Tracing goes first, then the Remastered Preset one level at a time.", ms)
    RemasterFirstStart.question = text
    RemasterFirstStart.state = 'asking'
    RemasterLog(string.format("the card takes %.2f ms a frame: asking", ms))
    -- (the game runs on behind it, as behind the game's own dialogs; Enter lowers, Escape keeps)
    RemasterFirstStart.dialog = RemasterUIUtil.QuickDialog(GetFrame(0), text,
        "Lower settings", function()
            RemasterLog("the player chose to lower the settings")
            RemasterCheckDone()
            ForkThread(RemasterLower, ms)
        end,
        "Keep", function()
            RemasterLog("the player kept the settings")
            RemasterCheckDone()
            RemasterFirstStart.state = 'kept'
        end,
        nil, nil, true, { escapeButton = 2, enterButton = 1, worldCover = false })
end

-- FA Remastered: a game whose first beats ran behind the loading screen (the host sets moho64ui_aheadTick, the tick
-- the game's screen came at: 2026-10-28, "move the AI's work into the load"; ui/app/game_session.h Aheadable).
-- FAF's StartupSequence (the rumble, a second's look at the start, the camera's one-second glide to the commander,
-- then tries to select it until game tick 50) was made for a screen at tick 1, its glide over before the commander
-- warps in at tick 30. Here it starts at once: the rumble and the glide as the screen comes, so the glide ends as the
-- warp-in begins, and the tries to select the commander go on until 50 ticks after the screen came. Ours; any other
-- game keeps FAF's own.
-- [supcom-fork] (the original game's own gamemain.lua has no StartupSequence: its opening glide is part of its
-- OnFirstUpdate, and stays as it is. SupCom 64 step 7, 2026-11-30.)
if rawget(getfenv(1), 'StartupSequence') then
local RemasterGameStartupSequence = StartupSequence
StartupSequence = function(avatars)
    local from = rawget(_G, 'moho64ui_aheadTick')
    if not from then return RemasterGameStartupSequence(avatars) end
    PlaySound(Sound { Bank = "AmbientTest", Cue = "AMB_Planet_Rumble_zoom" })
    UIZoomTo(avatars, 1)
    WaitSeconds(1.5)
    while true do
        WaitSeconds(0.1)
        if not gameUIHidden then
            SelectUnits(avatars)
            if not table.empty(GetSelectedUnits() or {}) then return end
        end
        if GameTick() > from + 50 then return end
    end
end
end

-- FA Remastered: the replay timeline (ours: /moho64ui/lua/timeline.lua), made while a replay plays once the game's
-- screen is there (also after the timeline's jump back, which makes the interface anew).
-- [supcom-fork] A saved game continued (SupCom 64, the replay route, 2026-11-29: the host plays the save's own orders
-- as fast as they go, then the game is the player's): a line at the screen's top while it catches up, as the player's
-- orders meanwhile are not taken. It goes once the game has caught up.
-- [net1] A player coming back into a battle under way (game session's rejoin: moho64ui_SavedGameInfo().rejoin): a line and a
-- bar at the screen's top while the game catches up with the others' replay, as fast as the PC goes (nothing is drawn
-- meanwhile). Fast rejoin (the lobby option, on in a Reforged game): the others play on until this game is nearly
-- there; the line says so, and when the way back is asked for, that they wait a moment. How far: the beats played of the
-- replay's beats so far (they grow as the others play), and the game time of both.
function SC64RejoinNote()
    local UIUtil = import('/lua/ui/uiutil.lua')
    local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
    local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
    local Tr = function(t) return import('/moho64ui/reforged/playerlines.lua').Tr(t) end
    local frame = GetFrame(0)
    local top = frame:GetTopmostDepth() + 10  -- (once: a lazy GetTopmostDepth of the frame holding the control is circular)
    -- (a panel in the middle of the screen, a little over a third of the way down: clear of the economy panel, the top-centre
    -- buttons, the score board on the right and the command bar below; about 40% of the screen's width, the text wrapped in it)
    local width = math.max(400, math.min(760, math.floor(frame.Width() * 0.4)))
    local rowHeight, rowsMax = 22, 6
    local panel = Bitmap(frame)
    panel:SetSolidColor('d0000000')
    panel.Width:Set(width)
    panel.Height:Set(rowHeight + 30)
    panel:DisableHitTest()
    panel.Depth:Set(top)
    LayoutHelpers.AtHorizontalCenterIn(panel, frame)
    LayoutHelpers.AtTopIn(panel, frame, math.floor(frame.Height() * 0.38))
    local rows = {}
    for i = 1, rowsMax do
        local row = UIUtil.CreateText(panel, "", 17, UIUtil.bodyFont)
        row:SetColor('FFE8C048')
        row:SetDropShadow(true)
        row:DisableHitTest()
        row.Depth:Set(top + 1)
        local at = 8 + (i - 1) * rowHeight
        row.Left:Set(function() return panel.Left() + 12 end)
        row.Top:Set(function() return panel.Top() + at end)
        rows[i] = row
    end
    local back = Bitmap(panel)
    back:SetSolidColor('ff30302a')
    back.Width:Set(width - 24)
    back.Height:Set(10)
    back:DisableHitTest()
    back.Depth:Set(top + 1)
    local fill = Bitmap(back)
    fill:SetSolidColor('ffe8c048')
    fill.Height:Set(10)
    fill.Width:Set(0)
    fill:DisableHitTest()
    fill.Depth:Set(top + 2)
    LayoutHelpers.AtLeftTopIn(fill, back, 0, 0)
    local function clock(beats)
        local s = math.floor(beats / 10)
        return string.format("%d:%02d", math.floor(s / 60), math.mod(s, 60))
    end
    local shown = nil
    local function Show(text)
        if text == shown then return end
        shown = text
        local wrapped = import('/lua/maui/text.lua').WrapText(text, width - 24, function(t) return rows[1]:GetStringAdvance(t) end)
        local n = 0
        for i = 1, rowsMax do
            local w = wrapped[i]
            rows[i]:SetText(w or "")
            if w then n = i end
        end
        local barAt = 8 + n * rowHeight + 4
        back.Left:Set(function() return panel.Left() + 12 end)
        back.Top:Set(function() return panel.Top() + barAt end)
        panel.Height:Set(barAt + 10 + 10)
    end
    -- [backin] (2026-12-28) This game does not come back into the battle (the engine gave it up and left in order, the others
    -- play on): why, and whom it could not reach; then it closes.
    local function GaveUp(back)
        local text
        if back.gaveUp == 'reach' then
            text = Tr("Could not reach %s, so you cannot come back into the battle now. The others play on. This game closes in %d s; you can try again from the launcher.")
            text = string.gsub(text, "%%s", function() return back.gaveUpNames or "" end, 1)
        elseif back.gaveUp == 'record' then
            text = Tr("The rest of the battle did not arrive, so you cannot come back into it now. The others play on. This game closes in %d s; you can try again from the launcher.")
        else
            text = Tr("Nobody is left in the battle. This game closes in %d s.")
        end
        LOG("SupCom 64: the rejoining game gave up (" .. tostring(back.gaveUp) .. "): " .. tostring(back.gaveUpNames))
        panel:Show()
        local closes = CurrentTime() + 20
        while CurrentTime() < closes do
            Show((string.gsub(text, "%%d", tostring(math.ceil(closes - CurrentTime())))))
            WaitSeconds(0.25)
        end
        ExitApplication()
    end
    LOG("SupCom 64: the rejoining game catches up")
    local started = CurrentTime()
    while moho64ui_SavedGameCatchingUp() do
        local info = moho64ui_SavedGameInfo()
        if info and info.rejoin and info.rejoin.gaveUp then return GaveUp(info.rejoin) end
        if info and info.beats and info.beats > 0 then
            local at = math.min(info.at or 0, info.beats)
            local percent = math.floor(100 * at / info.beats)
            local text
            if info.rejoin and info.rejoin.waitsFor and info.rejoin.waitsFor ~= "" then  -- [backin]
                text = string.format(Tr("Rejoining the battle: waiting for a connection to %s. The others play on. This game gives up in %d s."),
                    info.rejoin.waitsFor, info.rejoin.waitLeft or 0)
            elseif info.rejoin and info.rejoin.asked and info.rejoin.fast then
                text = Tr("Rejoining the battle: you have caught up. Joining the game now, the others wait a moment.")
            elseif info.rejoin and info.rejoin.fast then
                text = string.format(Tr("Rejoining the battle: catching up with the game, %d%% (%s of %s). The others play on; you join when you have caught up."),
                    percent, clock(at), clock(info.beats))
            else
                text = string.format(Tr("Rejoining the battle: catching up with the game, %d%% (%s of %s). The others wait for you."),
                    percent, clock(at), clock(info.beats))
            end
            Show(text)
            fill.Width:Set(math.floor((width - 24) * at / info.beats))
        end
        WaitSeconds(0.25)
    end
    LOG(string.format("SupCom 64: the rejoining game's catch-up took %.1f s", CurrentTime() - started))
    -- [backin] (a link can still end at the way back: the engine then gives up within half a minute)
    panel:Hide()
    local watched = CurrentTime() + 40
    while CurrentTime() < watched do
        local info = moho64ui_SavedGameInfo()
        if info and info.rejoin and info.rejoin.gaveUp then return GaveUp(info.rejoin) end
        WaitSeconds(0.5)
    end
    panel:Destroy()
end

function SC64SavedGameNote()
    if not rawget(_G, 'moho64ui_SavedGameCatchingUp') or not moho64ui_SavedGameCatchingUp() then return end
    local UIUtil = import('/lua/ui/uiutil.lua')
    local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
    local first = rawget(_G, 'moho64ui_SavedGameInfo') and moho64ui_SavedGameInfo()
    if first and first.rejoin then return SC64RejoinNote() end  -- ([net1] a player coming back into a battle under way)
    local line = UIUtil.CreateText(GetFrame(0), "Loading the saved game: catching up with it. Your orders count once it has.", 18, UIUtil.bodyFont)
    line:SetColor('FFE8C048')
    line:SetDropShadow(true)
    line:DisableHitTest()
    line.Depth:Set(function() return GetFrame(0):GetTopmostDepth() + 10 end)
    LayoutHelpers.AtHorizontalCenterIn(line, GetFrame(0))
    LayoutHelpers.AtTopIn(line, GetFrame(0), 90)
    LOG("SupCom 64: the saved game catches up")
    -- ([campsave] 2026-12-14, PR-68: how far, from the host's count of the save's beats: moho64ui_SavedGameInfo)
    local started = CurrentTime()
    while moho64ui_SavedGameCatchingUp() do
        local info = rawget(_G, 'moho64ui_SavedGameInfo') and moho64ui_SavedGameInfo()
        if info and info.beats and info.beats > 0 then
            line:SetText(string.format("Loading the saved game: catching up with it, %d%%. Your orders count once it has.",
                math.floor(100 * math.min(info.at or 0, info.beats) / info.beats)))
        end
        WaitSeconds(0.25)
    end
    LOG(string.format("SupCom 64: the catch-up took %.1f s", CurrentTime() - started))
    line:Destroy()
    LOG("SupCom 64: the saved game has caught up at tick " .. tostring(GameTick()))
end

-- [supcom-fork] Spectating (SupCom 64, requested: a spectate option to watch every army with
-- everything visible, and a player picked in the game to see only what that player sees): a game the player
-- watches from its start (the launcher's skirmish with no slot of his, or FAF's lobby's Go Observer) shows the whole
-- map; the score list then gives each army's view (a click on its name: the console's SetFocusArmy) and the whole
-- map again (its Observer line): FAF's list did it, on the original's scripts our hook of score.lua (2026-12-08). Said once as the game comes up, as players may not know the score list does it.
-- Not in a replay (its own army list says so).
SC64Spectating = { told = false }
function SC64SpectatorNote()
    if SessionIsReplay() or not IsObserver() then return end
    WaitSeconds(3)  -- (after the opening glide)
    if SessionIsGameOver() then return end
    SC64Spectating.told = true
    LOG("SupCom 64: the player watches the game as an observer")
    -- (the announcement grows out of the score panel and goes back into it: the original's needs a control there; with
    -- none, as FAF's allowed, it failed at every frame of its opening, 2026-12-08. The lines answer clicks: our hook of
    -- score.lua)
    local panel = import("/lua/ui/game/score.lua").controls
    local goal = panel and panel.bgTop
    local announced = goal and pcall(function()
        import("/lua/ui/game/announcement.lua").CreateAnnouncement(
            "You are spectating: you see the whole map",
            goal,
            "Click a player's name in the score list to see only what they see. Click Observer to see everything again.")
    end)
    if not announced then print("You are spectating. Click a player's name in the score list to see only what they see.") end
end

-- [supcom-fork] The commander's build menu at the start (reported: at the start the commander was
-- selected but showed nothing to build until clicked off and on again). The original's
-- OnFirstUpdate selects the commander once, three seconds after the first frame. Here the first frame and the warp-in
-- do not keep the original's pace: the commander may still be warping in then (unselectable, busy, its orders blocked
-- for its first 2.1 s), so the one selection is refused, or made before the panels can show what it builds, and nothing
-- makes them again. So once the warp-in is over (game tick 25) and while the player has picked nothing else, the
-- selection is made anew, as a click off and back on would: the orders and construction panels are made from it.
function ReforgedStartSelect()
    if SessionIsReplay() or (IsObserver and IsObserver()) then return end
    WaitSeconds(3.2)   -- (after the original's own selection)
    for i = 1, 150 do
        local avatars = GetArmyAvatars() or {}
        if avatars[1] and GameTick() >= 25 and not gameUIHidden then
            local mine = {}
            for _, a in avatars do mine[a:GetEntityId()] = true end
            for _, u in (GetSelectedUnits() or {}) do
                if not mine[u:GetEntityId()] then return end   -- (the player has picked something else)
            end
            SelectUnits({})
            SelectUnits(avatars)
            if (GetSelectedUnits() or {})[1] then
                LOG(string.format("Reforged: the commander selected anew at game tick %d, its build menu made", GameTick()))
                return
            end
        end
        WaitSeconds(0.1)
    end
end

local RemasterGameOnFirstUpdate = OnFirstUpdate
function OnFirstUpdate()
    RemasterGameOnFirstUpdate()
    -- [keypage] the launcher's Hotkeys page: its changes taken over, the list of the keys left for it
    local okPage, whyPage = pcall(function() import('/moho64ui/reforged/keyfile.lua').Start() end)
    if not okPage then WARN("Reforged hotkeys: the launcher's page: " .. tostring(whyPage)) end
    -- [cheats] the debug keys with cheats on (/moho64ui/reforged/hotkeys.lua GameStart; a Vanilla game's keys too)
    local okKeys, whyKeys = pcall(function() import('/moho64ui/reforged/hotkeys.lua').GameStart() end)
    if not okKeys then WARN("Reforged hotkeys: the game's start: " .. tostring(whyKeys)) end
    ForkThread(ReforgedStartSelect)
    ForkThread(RemasterFirstStartCheck)
    ForkThread(SC64SavedGameNote)  -- [supcom-fork]
    ForkThread(SC64SpectatorNote)  -- [supcom-fork]
    if SessionIsReplay() and rawget(_G, 'moho64ui_ReplayTimeline') then
        import("/moho64ui/lua/timeline.lua").Create()
    end
end

-- [supcom-fork] Reforged's in-game information (ours, 2026-12-01: the score board, the economy panel, the stall warning,
-- Notify, the notices; /moho64ui/reforged/hud.lua), made once the game's own interface is up.
do
    local OnFirstUpdateBeforeHud = OnFirstUpdate
    function OnFirstUpdate()
        OnFirstUpdateBeforeHud()
        -- (not in a Vanilla game: /moho64ui/reforged/mode.lua)
        local ok, why = pcall(function() if not import('/moho64ui/reforged/mode.lua').Vanilla() then import('/moho64ui/reforged/hud.lua').Create() end end)
        if not ok then WARN("Reforged in-game information: " .. tostring(why)) end
    end
end

-- The game's other layouts (Alt-Up, Alt-Down: the console's UI_RotateLayout; bottom, left, right): our own parts follow the
-- game's panels (/moho64ui/reforged/hud.lua LayoutChanged, /moho64ui/reforged/buildrows.lua Layout).
do
    local SetLayoutBeforeOurs = SetLayout
    function SetLayout(layout)
        import('/moho64ui/reforged/buildrows.lua').Layout:Set(RemasterUIUtil.currentLayout)
        SetLayoutBeforeOurs(layout)
        local ok, why = pcall(function() import('/moho64ui/reforged/hud.lua').LayoutChanged() end)
        if not ok then WARN("Reforged: the layout's change: " .. tostring(why)) end
    end
end

-- [panelsaway] (2026-12-23, TODO 44) Reforged's own panels go and come with the game's (HideGameUI: the photo mode, a cinematic,
-- the player's key), at once, a paused game's too.
do
    local HideGameUIBeforeOurs = HideGameUI
    function HideGameUI(state)
        HideGameUIBeforeOurs(state)
        local ok, why = pcall(function()
            if import('/moho64ui/reforged/mode.lua').Vanilla() then return end
            for _, name in { 'hud', 'survival', 'rsurv' } do import('/moho64ui/reforged/' .. name .. '.lua').PanelsChanged() end
        end)
        if not ok then WARN("Reforged panels put away: " .. tostring(why)) end
    end
end

-- [ui8cmd] (2026-12-19) The console variables of Reforged's placing rings, row spacing and order lines put as this game has them
-- (/moho64ui/reforged/placerings.lua SessionStart): all off in a Vanilla game, the Options' for a Reforged one.
do
    local OnFirstUpdateBeforeCmd = OnFirstUpdate
    function OnFirstUpdate()
        OnFirstUpdateBeforeCmd()
        local ok, why = pcall(function() import('/moho64ui/reforged/placerings.lua').SessionStart() end)
        if not ok then WARN("Reforged placing rings: " .. tostring(why)) end
    end
end

-- [ui8] (2026-12-20) The pause icon's size, the dimmed unfinished symbols, the drone display and the projectile marks' size put as this
-- game has them (/moho64ui/reforged/lookopts.lua): the Options' for a Reforged game, the original's for a Vanilla one.
do
    local OnFirstUpdateBeforeLooks = OnFirstUpdate
    function OnFirstUpdate()
        OnFirstUpdateBeforeLooks()
        local ok, why = pcall(function() import('/moho64ui/reforged/lookopts.lua').SessionStart() end)
        if not ok then WARN("Reforged symbol looks: " .. tostring(why)) end
    end
end

-- [selectthreshold] How far from a unit a click still selects it, for this game (ours, 2026-12-11;
-- /moho64ui/reforged/selectthreshold.lua): the Options' rows in a Reforged game, the engine's own 10 in a Vanilla one.
do
    local OnFirstUpdateBeforeThreshold = OnFirstUpdate
    function OnFirstUpdate()
        OnFirstUpdateBeforeThreshold()
        local ok, why = pcall(function() import('/moho64ui/reforged/selectthreshold.lua').Start() end)
        if not ok then WARN("Selection threshold: " .. tostring(why)) end
    end
end

-- [birdsgrass] Birds and Grass (the Options' Remastered tab, ui/data/stock/hook/lua/options/options.lua) at each game's
-- start: Off in a Vanilla game (/moho64ui/reforged/mode.lua), whatever the profile says (the rows turn them on again for
-- that game); in the others as the player's profile has them, On where it has none. (The front end writes every row's
-- value into the profile at its start, before any game is known, so a Vanilla default could not live in the row. The
-- program keeps its looks from one game to the next: a Vanilla game's Off is put back for the next one.)
do
    local OnFirstUpdateBeforeBirdsGrass = OnFirstUpdate
    function OnFirstUpdate()
        local ok, why = pcall(function()
            local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
            local kept = import('/lua/user/prefs.lua').GetFromCurrentProfile('options') or {}
            for _, key in {'remaster_birds', 'remaster_grass'} do
                local value = kept[key]
                if value ~= 0 and value ~= 1 then value = 1 end
                if vanilla then value = 0 end
                ConExecute(key .. " " .. tostring(value))
            end
        end)
        if not ok then WARN("Birds and Grass: " .. tostring(why)) end
        OnFirstUpdateBeforeBirdsGrass()
    end
end

-- [cmdring] (ours, 2026-12-11) Commander Highlight (the Options' row, options.lua hook) at each game's start: Off in a
-- Vanilla game whatever the profile says; in the others as the profile has it, Icon where it has none (as Birds and
-- Grass above: the program keeps its looks from one game to the next).
do
    local OnFirstUpdateBeforeCommanderHighlight = OnFirstUpdate
    function OnFirstUpdate()
        local ok, why = pcall(function()
            local value = (import('/lua/user/prefs.lua').GetFromCurrentProfile('options') or {}).reforged_commander_highlight
            if value ~= 0 and value ~= 1 and value ~= 2 then value = 1 end
            if import('/moho64ui/reforged/mode.lua').Vanilla() then value = 0 end
            ConExecute("ui_CommanderHighlight " .. tostring(value))
            -- [glassicons] (ours, TODO 363) the game's own symbols; the mod "Reforged Icons" puts its set on after this
            ConExecute("ui_IconSet 0")
            ConExecute("ui_UnitHolograms 0")
            ConExecute("ui_InterfaceLook 0")
            ConExecute("ui_BattlefieldLook 0")
        end)
        if not ok then WARN("Commander Highlight: " .. tostring(why)) end
        OnFirstUpdateBeforeCommanderHighlight()
    end
end

-- [supcom-fork] Reforged's chat rules for what comes in (ours, 2026-12-01; /moho64ui/reforged/chat.lua): a muted
-- player's chat and taunts, and lines faster than the chat's cooldown, are not shown. The engine hands every message
-- to this module's ReceiveChat (ui/user/session_bindings.cpp), which the game's own hands on by its tag.
do
    local ReceiveChatBeforeReforged = ReceiveChat
    function ReceiveChat(sender, data)
        -- ([U7] 2026-12-11: a watcher's stroke on the map, from another watcher; not a chat line)
        if type(data) == 'table' and data.ReforgedPaint then
            local ok, why = pcall(function()
                if not import('/moho64ui/reforged/mode.lua').Vanilla() then
                    import('/moho64ui/reforged/paint.lua').ReceivedWatcher(sender, data.ReforgedPaint)
                end
            end)
            if not ok then WARN("Reforged map painting: " .. tostring(why)) end
            return
        end
        local hidden = false
        local ok, why = pcall(function() hidden = import('/moho64ui/reforged/chat.lua').Hidden(sender, data) end)
        if not ok then WARN("Reforged chat: " .. tostring(why)) end
        if hidden then return end
        return ReceiveChatBeforeReforged(sender, data)
    end
end

-- [supcom-fork] (2026-12-11, builder fact) Mobile factories (/moho64ui/reforged/mobilefactories.lua): a Fatboy's,
-- carrier's, Atlantis', Tempest's or CZAR's build orders, queue and repeat go to its own factory (not in a Vanilla game).
do
    local OnFirstUpdateBeforeMobileFactories = OnFirstUpdate
    function OnFirstUpdate()
        OnFirstUpdateBeforeMobileFactories()
        local ok, why = pcall(function() import('/moho64ui/reforged/mobilefactories.lua').Start() end)
        if not ok then WARN("Reforged mobile factories: " .. tostring(why)) end
    end
end

-- [U3] (bugs1, 2026-12-11; F-ui-125) Revealed start positions: with the launcher's revealed spawn values, every army's
-- name over its start for the battle's first minute (/moho64ui/reforged/revealstarts.lua; Reforged games only).
do
    local OnFirstUpdateBeforeReveal = OnFirstUpdate
    function OnFirstUpdate()
        OnFirstUpdateBeforeReveal()
        local ok, why = pcall(function() import('/moho64ui/reforged/revealstarts.lua').Show() end)
        if not ok then WARN("Revealed starts: " .. tostring(why)) end
    end
end

-- [ui3] (ours, 2026-12-11; ui.md F-ui-089) Pause and resume rules in a multiplayer game, in a Reforged game
-- (/moho64ui/reforged/pauserules.lua): the player who paused may resume at any time, another only after 10 seconds, and
-- before that the chat is told so and nothing else happens. The program's pause comes to the interface by OnPause
-- and OnResume; the resume itself is the global SessionResume, which every button and key that resumes calls, so that
-- is where the rule stands (once: a state reading this file again does not put a second one over it).
do
    local OnPauseBeforeRules = OnPause
    function OnPause(pausedBy, timeoutsRemaining)
        if type(pausedBy) == 'number' then
            pcall(function() import('/moho64ui/reforged/pauserules.lua').Paused(pausedBy) end)
        end
        return OnPauseBeforeRules(pausedBy, timeoutsRemaining)
    end

    local OnResumeBeforeRules = OnResume
    function OnResume()
        pcall(function() import('/moho64ui/reforged/pauserules.lua').Resumed() end)
        return OnResumeBeforeRules()
    end

    local G = getfenv(0)
    -- (the game traps a read of a global nobody has set: rawget; the mark says the wrapper stands, whatever the load order)
    if not rawget(G, 'ReforgedSessionResume') then
        local Engine = G.SessionResume
        rawset(G, 'ReforgedSessionResume', Engine)
        G.SessionResume = function()
            local ok, may, left = pcall(function() return import('/moho64ui/reforged/pauserules.lua').MayResume() end)
            if ok and not may then
                pcall(function() import('/moho64ui/reforged/pauserules.lua').Denied(left) end)
                return
            end
            return Engine()
        end
    end

    -- [surv-timer] (2026-12-21) No pausing in a Ranked Reforged Survival run (/moho64ui/reforged/rsurv.lua, PauseDenied): every way to pause
    -- (the Pause key, the pause button, the chat, the console) calls the global SessionRequestPause, so it is refused here, with a short note;
    -- in every other game this is the program's own call, unchanged. (Marked as the resume wrapper is: a state that reads this file again does
    -- not put a second one over it.)
    if not rawget(G, 'ReforgedSessionRequestPause') then
        local EnginePause = G.SessionRequestPause
        rawset(G, 'ReforgedSessionRequestPause', EnginePause)
        G.SessionRequestPause = function()
            -- (only a Reforged Survival game looks any further: every other game's pause is the program's own, with nothing loaded)
            local ok, denied = pcall(function()
                if SessionGetScenarioInfo().Options.ReforgedRSurvival ~= 'on' then return false end
                return import('/moho64ui/reforged/rsurv.lua').PauseDenied()
            end)
            if ok and denied then return end
            return EnginePause()
        end
    end
end

-- [ui3] (ours, 2026-12-11; ui.md F-ui-148) Watchers see the players' cursors (/moho64ui/reforged/cursors.lua): the line that
-- sends a client's own cursor to the watchers starts with the first update (Reforged games only), and the messages come
-- in through ReceiveChat. They are no chat lines.
do
    local ReceiveChatBeforeCursors = ReceiveChat
    function ReceiveChat(sender, data)
        if type(data) == 'table' and data.ReforgedCursor then
            local ok, why = pcall(function()
                import('/moho64ui/reforged/cursors.lua').Received(sender, data.ReforgedCursor)
            end)
            if not ok then WARN("Reforged cursors: " .. tostring(why)) end
            return
        end
        return ReceiveChatBeforeCursors(sender, data)
    end

    local OnFirstUpdateBeforeCursors = OnFirstUpdate
    function OnFirstUpdate()
        local ok, why = pcall(function()
            if not import('/moho64ui/reforged/mode.lua').Vanilla() then import('/moho64ui/reforged/cursors.lua').Start() end
        end)
        if not ok then WARN("Reforged cursors: " .. tostring(why)) end
        OnFirstUpdateBeforeCursors()
    end
end

-- [camp2] (2026-12-13, players' report PR-68: saving in the campaign fails) A saved game here is the game's replay so far
-- (special_files.cpp InternalSaveGame). An operation makes no replay (as in the original game), so Save Game and Quick Save
-- in a campaign mission found none to keep: an error, or the last game's old replay saved under the new name. Until a
-- campaign mission can be carried over in full, both say plainly that it cannot be saved, and write nothing. Both modes.
local SC64InternalSaveGame = _G.InternalSaveGame
-- [campsave] (2026-12-14, PR-68 second part) An operation now writes its replay (our hook of /lua/singleplayerlaunch.lua),
-- the same in its replay as in the game (the engine: sim.h scriptsAsRecorded), and its save continues with the waiting
-- transmissions and camera moves given anew (/moho64ui/lua/campaign_load.lua). The missions whose saving and loading were
-- proven are saved as any game; every other keeps the plain answer.
SC64SavableOperations = { X1CA_001 = true, X1CA_002 = true, X1CA_003 = true, X1CA_004 = true, X1CA_005 = true, X1CA_006 = true }
function SC64OperationKey()
    local scenario = SessionGetScenarioInfo and SessionGetScenarioInfo() or {}
    local key = scenario.campaignInfo and scenario.campaignInfo.opKey
    if not key and type(scenario.map) == 'string' then key = string.gsub(scenario.map, '^.*/([^/]+)%.scmap$', '%1') end
    return type(key) == 'string' and string.upper(key) or nil
end
_G.InternalSaveGame = function(file, name, callback)
    local info = (SessionGetScenarioInfo and SessionGetScenarioInfo() or {}).campaignInfo
    if info and not SessionIsMultiplayer() and not SessionIsReplay() and not SC64SavableOperations[SC64OperationKey() or ''] then
        if callback then
            callback(false, "This mission cannot be saved: a campaign mission can't be saved yet. Play it to the end, or start it again from the Campaign menu.")
        end
        return
    end
    -- [fix-camp2] (2026-12-21, PR-68 left over) A save made inside a cutscene or while a transmission plays came back with
    -- that transmission played again from its start (a movie and its voice cannot be taken up half way), and the mission
    -- went on later than in the game that was saved. Such a save now waits: the player is told so, writes nothing, and saves
    -- again a few seconds on. Campaign missions only, both modes; a save at any other moment is as before.
    if info and not SessionIsMultiplayer() and not SessionIsReplay() and SC64CutsceneBusy() then
        LOG("Reforged: a campaign save refused (cutscene " .. tostring(IsNISMode()) .. ", or a transmission on screen)")  -- [campload] (for reports)
        if callback then
            callback(false, "This mission cannot be saved during a cutscene or a transmission. Wait until it ends, then save again.")
        end
        return
    end
    return SC64InternalSaveGame(file, name, callback)
end

-- true while the operation shows a cinematic or a transmission (a campaign save made then would play it again at the load)
function SC64CutsceneBusy()
    local ok, busy = pcall(function()
        return IsNISMode() or import('/lua/ui/game/missiontext.lua').IsHeadPlaying()
    end)
    return ok and busy and true or false
end

-- [targetmenu] (2026-12-24) The Target Priority Menu (/moho64ui/reforged/targetmenu/main.lua): a small button with the
-- selection's present target priority, and its menu. Reforged games only.
do
    local OnFirstUpdateBeforeTargetMenu = OnFirstUpdate
    function OnFirstUpdate()
        OnFirstUpdateBeforeTargetMenu()
        local ok, why = pcall(function() import('/moho64ui/reforged/targetmenu/main.lua').Start() end)
        if not ok then WARN("Target Priority Menu: " .. tostring(why)) end
    end
end

-- (ours, 2027-01-01; TODO 350) the label of units locked together in formation (/moho64ui/reforged/formlock.lua)
do
    local OnFirstUpdateBeforeFormLock = OnFirstUpdate
    function OnFirstUpdate()
        OnFirstUpdateBeforeFormLock()
        local ok, why = pcall(function() import('/moho64ui/reforged/formlock.lua').Start() end)
        if not ok then WARN("Formation lock: " .. tostring(why)) end
    end
end

-- (ours, 2026-12-29; TODO 250) The commander's name. The game's OnFirstUpdate gives the player's commander the player's name; a name the
-- player gave it before (a saved game, a rejoined one) stays. And the enemies' names as "Show Player Names" has them
-- (/moho64ui/reforged/armynames.lua; not in a Vanilla game, which has no such option).
do
    local OnFirstUpdateBeforeNames = OnFirstUpdate
    function OnFirstUpdate()
        local cdr = (GetArmyAvatars() or {})[1]
        local name = cdr and cdr:IsInCategory('COMMAND') and cdr:GetCustomName()
        OnFirstUpdateBeforeNames()
        local ok, why = pcall(function()
            if name and cdr:GetCustomName() ~= name then cdr:SetCustomName(name) end
            if not import('/moho64ui/reforged/mode.lua').Vanilla() then import('/moho64ui/reforged/armynames.lua').Start() end
        end)
        if not ok then WARN("Reforged commander names: " .. tostring(why)) end
    end
end
