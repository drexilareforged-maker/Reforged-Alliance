-- [camp1] (2026-12-20; a player: "The mission list screen is unavailable after first mission is done. I can't start from
-- mission 2. Doesn't matter what option used at client 'continue campaign' or 'choose operation'." Another: "check if you
-- have any profile created in-game. Had the same issue, got it fixed by creating a profile.") The original game keeps its
-- campaign progress (the operations won, per campaign, operation and difficulty) in the player's current profile, and
-- Prefs.SetToCurrentProfile does nothing when there is none. The original's main menu makes a player create a profile
-- first (menus/main.lua), but the launcher's campaign buttons ("-- /campaign new | continue | select", uimain.lua) skip
-- that menu: a player who never made a profile played the first operation, the win was not written anywhere, and
-- "Continue" and "Choose an operation" found nothing won. This file gives such a start a profile.
--   Ensure()  'have'     a current profile exists: nothing is touched;
--             'chose'    profiles are listed but none is current (profile.current missing, 0 or past the end): the first
--                        becomes current, nothing else is changed;
--             'created'  there were no profiles: one named "Commander" is made through the original's own
--                        Prefs.CreateProfile (the call its Profile Manager's Create makes) and made current;
--             false      it could not be done (the log says why).
-- A profile that exists is never renamed, replaced or removed. Interface scripts only: no simulation file, same in
-- Reforged and Vanilla (a profile is the player's, not the game's).
local Prefs = import('/lua/user/prefs.lua')

DefaultName = 'Commander'  -- (the name of the profile made; a Windows user name is not known to the interface scripts)
Last = false               -- (the last answer of Ensure, for the log and the tests)

function HasCurrentProfile()
    local ok, profile = pcall(Prefs.GetCurrentProfile)
    return ok and type(profile) == 'table'
end

function Ensure(what)
    local answer = false
    local ok, why = pcall(function()
        if HasCurrentProfile() then
            answer = 'have'
            return
        end
        local profiles = GetPreference('profile.profiles')
        if type(profiles) == 'table' and table.getn(profiles) > 0 then
            SetPreference('profile.current', 1)
            SavePreferences()
            answer = HasCurrentProfile() and 'chose' or false
            return
        end
        if Prefs.CreateProfile(DefaultName) and HasCurrentProfile() then answer = 'created' end
    end)
    if not ok then WARN("Reforged: a profile for the campaign: " .. tostring(why)) end
    Last = answer
    if answer == 'created' or answer == 'chose' then
        LOG("Reforged: " .. (what or 'the campaign') .. " needs a profile and there was none to use: " .. answer ..
            (answer == 'created' and (" \"" .. DefaultName .. "\"") or " (the first)"))
    elseif not answer then
        WARN("Reforged: no profile could be made: what this start changes cannot be kept")
    end
    return answer
end
