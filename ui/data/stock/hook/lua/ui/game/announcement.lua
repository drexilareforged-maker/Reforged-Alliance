
-- [announceplace] (2026-12-27, TODO 145) A mission that adds an objective during a cutscene announces it before its picture has a place
-- on the screen (objectives2.lua lays the pictures out after the cutscene only), and the announcement, which slides out of that
-- picture, asked for the place on every frame: "circular dependency in lazy evaluation" 23 times, and no slide. Such an
-- announcement now slides from the top of the screen, where the objectives are.
do
    local CreateBefore = CreateAnnouncement
    local top = false
    function CreateAnnouncement(text, goalControl, secondaryText, onFinished)
        if goalControl and not pcall(function() return goalControl.Top() + goalControl.Left() + goalControl.Right() + goalControl.Bottom() end) then
            if not top or IsDestroyed(top) then
                top = Group(GetFrame(0))
                top.Width:Set(48)
                top.Height:Set(48)
                LayoutHelpers.AtTopIn(top, GetFrame(0), 2)
                LayoutHelpers.AtHorizontalCenterIn(top, GetFrame(0))
                top:DisableHitTest()
            end
            goalControl = top
        end
        return CreateBefore(text, goalControl, secondaryText, onFinished)
    end
end
