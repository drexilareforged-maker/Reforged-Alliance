-- [campload] (2026-12-23, a player's report, TODO 65: a campaign mission saved, and the Load window empty) In a campaign the
-- game's Save and Load windows ask for files of the kind "CampaignSave". A saved game here is the game's replay so far, a
-- campaign mission's too, and always written as the kind "SaveGame" (special_files.cpp InternalSaveGame): so the Load window
-- looked for files nobody writes, and the Save window did not ask before one was written over. Both windows, in a mission and
-- in the Campaign menu, now use the kind that is written. Missions saved before this show up too. Both modes.
do
    local CreateSaveDialogBefore, CreateLoadDialogBefore = CreateSaveDialog, CreateLoadDialog
    local function Kind(fileType)
        if fileType == 'CampaignSave' then return 'SaveGame' end
        return fileType
    end
    function CreateSaveDialog(parent, exitBehavior, fileType)
        return CreateSaveDialogBefore(parent, exitBehavior, Kind(fileType))
    end
    function CreateLoadDialog(parent, exitBehavior, fileType)
        return CreateLoadDialogBefore(parent, exitBehavior, Kind(fileType))
    end
end
