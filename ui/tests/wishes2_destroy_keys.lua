-- [wishes2, PR-66b] "Destroy at once": the key action that kills the selected units with no countdown (the key action
-- 'reforged_self_destruct_instant', reforged_selfdestruct.lua), in Key Bindings:
--   1. a Reforged game lists it (under the game's Orders heading, marked Reforged only) with a text that says "Destroy at once",
--      on no key in the Reforged (Alt) preset (not bound at first); a Vanilla game does not list it (no key action there);
--   2. the Hotbuild preset puts it on Ctrl-Shift-K, the engine's key map runs the action's script there.
-- (reforged_selfdestruct.lua tests what it does: the units die at once, Share on Defeat's commander rule, the campaign.)
-- Run by run_test60.ps1 -ThreeArmies -Callbacks, once as it is and once with -Options ReforgedMode=vanilla. Every check logs
-- "TEST ok ..." or "TEST FAIL ..."; the last line is "TEST done: <n> failed".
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
    WaitSeconds(5)
    local KM = import('/lua/keymap/keymapper.lua')
    local HK = import('/moho64ui/reforged/hotkeys.lua')
    local descriptions = import('/lua/keymap/keydescriptions.lua').keyDescriptions
    local vanilla = import('/moho64ui/reforged/mode.lua').Vanilla()
    local actions = KM.GetKeyActions(false)
    if vanilla then
        check("Vanilla: no Destroy at once in Key Bindings", actions['reforged_self_destruct_instant'], nil)
        check("Vanilla: the game's own Self-Destruct is there", actions['suicide'] ~= nil, true)
        LOG("TEST done: " .. failed .. " failed")
        return
    end
    local d = actions['reforged_self_destruct_instant']
    check("Destroy at once: the action, Reforged only", d ~= nil and d.category == 'orders' and d.reforgedOnly == true, true)
    check("Destroy at once: its text says it", string.find(descriptions['reforged_self_destruct_instant'] or '', 'Destroy at once', 1, true) ~= nil, true)
    check("Destroy at once: on no key in Reforged (Alt)", table.getn(HK.KeysOf('reforged_self_destruct_instant')), 0)
    check("the game's own Self-Destruct stays on Ctrl-K", HK.Current(false).orders['Ctrl-K'], 'suicide')
    local before = HK.Preset()
    HK.SetPreset('hotbuild')
    WaitSeconds(1)
    check("Hotbuild: Ctrl-Shift-K is Destroy at once", HK.Current(false).orders['Ctrl-Shift-K'], 'reforged_self_destruct_instant')
    check("the engine: Ctrl-Shift-K runs its script", string.find(moho64ui_KeyMapAction('Ctrl-Shift-K') or '', 'selfdestruct.lua', 1, true) ~= nil, true)
    HK.SetPreset(before)
    LOG("TEST done: " .. failed .. " failed")
end)
