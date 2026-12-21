-- [LOUD AI port, Reforged] Two functions of LOUD's scenariotriggers.lua that the LOUD AI uses (LOUD AI by Sprouto
-- and the LOUD team; see CREDITS). The rest of that file is the original game's and is not copied.
local AreaToRect = import('/lua/sim/scenarioutilities.lua').AreaToRect
local MarkerToPosition = import('/lua/sim/scenarioutilities.lua').MarkerToPosition
local ForkThread = ForkThread
local GetUnitsInRect = GetUnitsInRect
local type = type
local WaitTicks = coroutine.yield

local GetPlatoonPosition = moho.platoon_methods.GetPlatoonPosition
local GetPlatoonUnits = moho.platoon_methods.GetPlatoonUnits
local GetPosition = moho.entity_methods.GetPosition
local PlatoonExists = moho.aibrain_methods.PlatoonExists

function CreatePlatoonToPositionDistanceTrigger( callbackFunction, platoon, marker, distance )
	
	return platoon:ForkThread( PlatoonToPositionDistanceTriggerThread, callbackFunction, marker, distance)
	
end

function PlatoonToPositionDistanceTriggerThread( platoon, callbackfunction, marker, triggerdistance, name )

	local aiBrain = platoon:GetBrain()
    
	local GetPlatoonPosition    = GetPlatoonPosition
	local GetPlatoonUnits       = GetPlatoonUnits
	local GetPosition           = GetPosition
    local IsUnitState           = moho.unit_methods.IsUnitState
	local PlatoonExists         = PlatoonExists

    local RandomLocation = import('/moho64ui/loud/ai/aiutilities.lua').RandomLocation
    
    local LOUDFLOOR     = math.floor
    local MATHMAX       = math.max
	local VDist3        = VDist3

    if type(marker) == 'string' then

        marker = MarkerToPosition(marker)
		
    end
    
    if type(marker) != 'table' then
    
        LoudDebug("*AI DEBUG "..aiBrain.Nickname.." "..repr(platoon.BuilderName).." marker is "..repr(marker) )
        
        return
    
    end
    
    triggerdistance = MATHMAX( 10, triggerdistance )
    
    -- hmm..ok - this initial wait really impairs resolving the end of platoon moves
    -- most notably engineers starting another base
    -- mostly related to Naval Areas that are VERY close to the start base especially --

    local delay = 10
    
	WaitTicks( delay )
    
    local dialog = "*AI DEBUG "..aiBrain.Nickname.." "..repr(platoon.BuilderName).." "..repr(platoon.BuilderInstance).." MTWayPt"
--[[
    if platoon.MovingToWaypoint then
        LOG( dialog.." begins watching for "..repr(marker).." on tick "..GetGameTick() )
    else
        LOG( dialog.." FAILS - NO MovingToWaypoint THREAD " )
    end
--]]
	local count = 1
    
    local distance, position, unitpos
    
    while PlatoonExists( aiBrain, platoon) do
    
        --LOG( dialog.." cycle "..count.." - thread flag is "..repr(platoon.MovingToWaypoint).." on tick "..GetGameTick() )
	
        if not platoon.MovingToWaypoint then
        
            LOG( dialog.." cycle "..count.." thread exits - flag is "..repr(platoon.MovingToWaypoint).." on tick "..GetGameTick() )
		
            return
			
        else
		
            position = GetPlatoonPosition(platoon) or false
			
			if not position then
				return
			else
                distance = VDist3( position, marker )
            end

            if distance <= triggerdistance or count > 80 then
            
                if count > 80 then
                
                    --LOG( dialog.." cycle "..count.." reached - invoking trigger on tick "..GetGameTick() )

                    platoon.MovingToWaypoint = false
                    platoon.WaypointCallback = nil
                    
                    return
                end
            
                --LOG( dialog.." cycle "..count.." at marker "..repr(marker).." distance "..distance.." on tick "..GetGameTick() )

                if name then
                    callbackfunction( TriggerManager, name, platoon )
                    return
                else
                    callbackfunction( platoon, marker )
                    return
                end
				
            end
        
            -- delay of 3 seconds for each multiple of the trigger distance
            delay = MATHMAX( 8, (LOUDFLOOR(( (distance-(triggerdistance/1.5)) / triggerdistance )* 31) ) )

			if count > 20 and (distance/triggerdistance) < 2.25 then

                --LOG( dialog.." cycle "..count.."  Distance "..distance.."  trigger "..triggerdistance.."  delay "..delay.." ticks on game tick "..GetGameTick() )            

                platoon:Stop()
			
				for _,u in GetPlatoonUnits(platoon) do
				
					if not u.Dead then
					
						position = GetPosition(u) or false

						if position then
			
							IssueMove( {u}, RandomLocation( marker[1], marker[3], 12 ) )

                        end
					end
					
				end

                delay = delay + 8 -- increase the delay temporarily to avoid overtriggering this

            end

            --LOG( dialog.." cycle "..count.."  Distance "..distance.."  trigger "..triggerdistance.."  delay "..delay.." ticks on tick "..GetGameTick() )

            if count > 24 then
                triggerdistance = triggerdistance + 1
            end
        end
        
        count = count + 1
		
        WaitTicks(delay)
		
    end
end
