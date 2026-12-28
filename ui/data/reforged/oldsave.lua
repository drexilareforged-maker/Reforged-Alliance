-- [oldsave] (ours, 2026-12-27, TODO 183; two players: "Loading an old campaign save with the latest game update causes a desync") A
-- saved game is the game's record so far, played again when it is loaded, so it needs the rules it was played with. A save that an
-- older version with other rules wrote is not simply loaded any more: this asks first. With the launcher open it is continued with
-- the version that wrote it (the launcher gets that version and starts it with the save); it can still be loaded here. Both modes.

function Ask(file, parent, load)
    local v = rawget(_G, 'moho64ui_SavedGameVersion') and moho64ui_SavedGameVersion(file)
    if not v then
        load()
        return false
    end
    local UIUtil = import('/lua/ui/uiutil.lua')
    local why = "This game was saved with version " .. v.save .. ". The rules changed since then: in " .. v.own ..
        " it can go another way than you played it."
    local options = { worldCover = true, enterButton = 1, escapeButton = v.launcher and 3 or 2 }
    if v.launcher then
        Dialog = UIUtil.QuickDialog(parent or GetFrame(0), why .. " Open it with " .. v.save .. "?",
            "Use " .. v.save, function()
                if moho64ui_ReopenSavedGame(file) then ExitApplication() else load() end
            end,
            "Load here", load, "<LOC _Cancel>", nil, true, options)
    else
        Dialog = UIUtil.QuickDialog(parent or GetFrame(0), why .. " Press Continue on the launcher's Replays page to play it with " .. v.save .. ".",
            "Load here", load, "<LOC _Cancel>", nil, nil, nil, true, options)
    end
    return true
end
