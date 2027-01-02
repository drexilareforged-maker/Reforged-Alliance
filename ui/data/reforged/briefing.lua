-- [briefing] (ours, TODO 340, 2027-01-01; players' wish: the film and the briefing before a co-op mission) The program started with
-- --briefing X1CA_00n [--briefing-faction 1|2|3] shows that mission's briefing and nothing else: before mission 1 the campaign's
-- opening film first. The screens are the game's own (/lua/ui/campaign/campaignmovies.lua, operationbriefing.lua). Called from our
-- hook of /lua/ui/uimain.lua.
--   Launch and Back both close the program (the mission itself is started from the launcher's lobby).
--   Esc skips a film: the opening one, the briefing's own (its text then stands whole); Esc once more closes.
--   Nothing is written to the player's profile: this start neither counts as playing nor changes what was chosen before.
--   The briefing's choices of faction and difficulty are not shown: the lobby has them.

local factions = {'uef', 'aeon', 'cybran'}

State = false  -- ('film', 'briefing', 'closing': for the log and the test)
Buttons = {}   -- (the briefing's own, for the test: Launch, Back, Skip)

function Asked()
    local mission = GetCommandLineArg('/briefing', 1)
    return mission and string.upper(mission[1]) or nil
end

local function Close(why)
    if State == 'closing' then return end
    State = 'closing'
    LOG('Reforged: the briefing is closed (' .. why .. ')')
    ExitApplication()
end

local function Briefing(mission)
    State = 'briefing'
    LOG('Reforged: the briefing of ' .. mission)
    local UIUtil = import('/lua/ui/uiutil.lua')
    local Screen = import('/lua/ui/campaign/operationbriefing.lua')
    local data = import('/maps/' .. mission .. '/' .. mission .. '_operation.lua').operationData
    local MakeButton, MakeChoice = UIUtil.CreateButtonStd, Screen.CreateOptionGroup
    UIUtil.CreateButtonStd = function(parent, file, label, ...)
        local button = MakeButton(parent, file, label, unpack(arg))
        if label == '<LOC opbrief_0003>Launch' then Buttons.Launch = button
        elseif label == '<LOC opbrief_0002>Back' then Buttons.Back = button
        elseif file == '/dialogs/movie-control/nav-end' then Buttons.Skip = button end
        return button
    end
    Screen.CreateOptionGroup = function(parent, label, choices, default, disabled)
        local group = MakeChoice(parent, label, choices, default, disabled)
        group:Hide()
        return group
    end
    local ok, why = pcall(Screen.CreateUI, mission, data)
    UIUtil.CreateButtonStd, Screen.CreateOptionGroup = MakeButton, MakeChoice
    if not ok then
        WARN('Reforged: the briefing could not be shown: ' .. tostring(why))
        return Close('an error')
    end
    Buttons.Launch.OnClick = function() Close('Launch') end
    Buttons.Back.OnClick = function() Close('Back') end
    local skipped = false
    local SkipFilm = Buttons.Skip.OnClick
    Buttons.Skip.OnClick = function(self, modifiers)
        skipped = true
        return SkipFilm(self, modifiers)
    end
    import('/lua/ui/uimain.lua').SetEscapeHandler(function()
        if skipped then return Close('Esc') end
        LOG('Reforged: the briefing\'s film is skipped')
        Buttons.Skip.OnClick(Buttons.Skip)
    end)
end

function Show()
    local mission = Asked()
    rawset(_G, 'SetPreference', function() end)
    rawset(_G, 'SavePreferences', function() end)
    local faction = GetCommandLineArg('/briefingfaction', 1)
    faction = factions[faction and tonumber(faction[1]) or 0]
    if faction then import('/lua/ui/uiutil.lua').SetCurrentSkin(faction) end
    if mission ~= 'X1CA_001' then return Briefing(mission) end
    State = 'film'
    LOG('Reforged: the campaign\'s opening film')
    local ok, why = pcall(function()
        import('/lua/ui/campaign/campaignmovies.lua').PlayCampaignMovie('FMV_SCX_Intro', GetFrame(0),
            function() Briefing(mission) end, 'X_FMV_Intro', 'SCX_INTRO_VO')
    end)
    if not ok then
        WARN('Reforged: the opening film could not be shown: ' .. tostring(why))
        Briefing(mission)
    end
end
