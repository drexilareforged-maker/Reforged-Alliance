-- Reforged Battlefield: the mouse pointers in the look, and everything in the light of the player's faction (ui_BattlefieldLook).
do
    local Pictures = '/mods/Reforged-Battlefield/textures/pointers/'
    -- (the game's name for a pointer: our picture, and where its point is)
    local Ours = {
        DEFAULT = { 'plain' }, BUILD = { 'build' }, RULEUCC_Invalid = { 'invalid' }, MESSAGE = { 'message' },
        HOVERCOMMAND = { 'waypoint' }, DRAGCOMMAND = { 'drag' }, MOVE2PATROLCOMMAND = { 'patrol' }, MOVE_WINDOW = { 'drag' },
        RULEUCC_Attack = { 'attack' }, RULEUCC_SpecialAction = { 'attack' }, RULEUCC_Script = { 'attack' }, COORDINATED_ATTACK = { 'attack' },
        RULEUCC_Move = { 'move' }, RULEUCC_Patrol = { 'patrol' }, RULEUCC_Guard = { 'guard' }, RULEUCC_Ferry = { 'ferry' }, RULEUCC_Teleport = { 'teleport' },
        RULEUCC_CallTransport = { 'load' }, RULEUCC_Transport = { 'unload' }, RULEUCC_Capture = { 'capture' }, RULEUCC_Reclaim = { 'reclaim' },
        RULEUCC_Repair = { 'repair' }, RULEUCC_Sacrifice = { 'sacrifice' }, RULEUCC_Nuke = { 'nuke' }, RULEUCC_Tactical = { 'missile' },
        RULEUCC_Overcharge = { 'overcharge' }, NE_SW = { 'nesw', 16 }, NW_SE = { 'nwse', 16 }, N_S = { 'ns', 16 }, W_E = { 'we', 16 },
    }
    local Skins = { uef = true, aeon = true, cybran = true, seraphim = true }

    function ReforgedBattlefieldSkin()
        local skin = currentSkin() or 'uef'
        return Skins[skin] and skin or 'uef'
    end

    function ReforgedBattlefieldPointer(name)
        return Pictures .. ReforgedBattlefieldSkin() .. '/' .. name .. '.dds'
    end

    local GetCursorBeforeReforgedBattlefield = GetCursor
    function GetCursor(id)
        local ours = Ours[id]
        if not ours then return GetCursorBeforeReforgedBattlefield(id) end
        return ReforgedBattlefieldPointer(ours[1]), ours[2] or 2, ours[2] or 2
    end

    -- the growing rings of pings seen from far, and a player's own marker
    local Pings = '/mods/Reforged-Battlefield/textures/pings/'
    local Files = {
        ['/game/marker/ring_yellow02-blur.dds'] = Pings .. 'ring_alert.dds', ['/game/marker/ring_blue02-blur.dds'] = Pings .. 'ring_move.dds',
        ['/game/marker/ring_red02-blur.dds'] = Pings .. 'ring_attack.dds', ['/game/ping_marker/ping_marker-01.dds'] = Pings .. 'marker.dds',
    }
    local UIFileBeforeReforgedBattlefield = UIFile
    function UIFile(filespec)
        return Files[filespec] or UIFileBeforeReforgedBattlefield(filespec)
    end

    -- the look on, in the faction's light; the pointer at rest is the one the game made before it knew the faction
    function ReforgedBattlefieldOn()
        local ok, why = pcall(function()
            ConExecute("ui_BattlefieldLook " .. ReforgedBattlefieldSkin())
            import('/moho64ui/reforged/cursorrings.lua').UsePictures('/mods/Reforged-Battlefield/textures/landing/', ReforgedBattlefieldPointer)
            local pointer = rawget(_G, 'GetCursor') and _G.GetCursor()
            if pointer and pointer.SetDefaultTexture then
                local picture, x, y = GetCursor('DEFAULT')
                pointer:SetDefaultTexture(picture, x, y)
                pointer:ResetToDefault()
            end
        end)
        if not ok then WARN("Reforged Battlefield: " .. tostring(why)) end
    end

    local SetCurrentSkinBeforeReforgedBattlefield = SetCurrentSkin
    function SetCurrentSkin(skin)
        SetCurrentSkinBeforeReforgedBattlefield(skin)
        ReforgedBattlefieldOn()
    end
end
