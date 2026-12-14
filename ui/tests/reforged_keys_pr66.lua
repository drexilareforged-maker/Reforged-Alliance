-- (PR-66a) a profile whose saved key map has no Self-Destruct key (a map saved before, or the original game's): is Ctrl-K bound?
ForkThread(function()
WaitSeconds(4)
local failed = 0
local function check(what, got, want)
    if got == want then LOG("TEST ok   " .. what) else failed = failed + 1; LOG("TEST FAIL " .. what .. ": got " .. tostring(got) .. ", want " .. tostring(want)) end
end
local ok, err = pcall(function()
    local KM = import('/lua/keymap/keymapper.lua')
    local Prefs = import('/lua/user/prefs.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local function engineAction(key)
        local e = KM.GetKeyMappings()[key]
        return e and e.action or nil
    end
    local want = 'UI_Lua import("/lua/ui/game/confirmunitdestroy.lua").ConfirmUnitDestruction()'
    check("fresh profile: Ctrl-K is Self-Destruct", KM.GetCurrentKeyMap()['Ctrl-K'], 'suicide')
    -- a saved map without it, as an older profile has
    local saved = {}
    for k, v in KM.GetCurrentKeyMap() do
        if v ~= 'suicide' then saved[k] = v end
    end
    Prefs.SetToCurrentProfile('UserKeyMap', saved); HK.Changed()
    Prefs.SetToCurrentProfile('UserKeyMapRemasterActions', nil)
    HK.Changed()
    check("saved map without it: Ctrl-K is Self-Destruct", KM.GetCurrentKeyMap()['Ctrl-K'], 'suicide')
    check("saved map without it: the engine's Ctrl-K", engineAction('Ctrl-K'), want)
    -- a saved map where the player put another order on Ctrl-K: kept
    saved['Ctrl-K'] = 'patrol'
    Prefs.SetToCurrentProfile('UserKeyMap', saved); HK.Changed()
    check("player's own Ctrl-K kept", KM.GetCurrentKeyMap()['Ctrl-K'], 'patrol')
    check("and Self-Destruct stays unbound then", KM.GetCurrentKeyBinding('suicide'), false)
    -- a map the player saved with the key unbound after the actions list was noted: stays unbound
    saved['Ctrl-K'] = nil
    Prefs.SetToCurrentProfile('UserKeyMap', saved); HK.Changed()
    local seen = {}
    for _, own in KM.RemasterOwnKeys do table.insert(seen, own.action) end
    Prefs.SetToCurrentProfile('UserKeyMapRemasterActions', seen); HK.Changed()
    check("player unbound it on purpose: stays unbound", KM.GetCurrentKeyMap()['Ctrl-K'], nil)
    Prefs.SetToCurrentProfile('UserKeyMap', nil)
    Prefs.SetToCurrentProfile('UserKeyMapRemasterActions', nil)
end)
if not ok then failed = failed + 1; LOG("TEST FAIL error " .. tostring(err)) end
LOG("TEST done: " .. failed .. " failed")
end)
