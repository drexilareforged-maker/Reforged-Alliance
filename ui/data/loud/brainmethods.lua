-- [LOUD AI port, Reforged] Methods of LOUD's AIBrain class that the AI relies on, as LOUD wrote them (LOUD AI by Sprouto
-- and the LOUD team; see CREDITS). brain.lua puts them on a LOUD army's brain.

local import = import

local SetBaseRallyPoints        = import('/moho64ui/loud/loudutilities.lua').SetBaseRallyPoints
local SetPrimaryLandAttackBase  = import('/moho64ui/loud/loudutilities.lua').SetPrimaryLandAttackBase
local SetPrimarySeaAttackBase   = import('/moho64ui/loud/loudutilities.lua').SetPrimarySeaAttackBase

--LOG('aibrain_methods.__index = ',moho.aibrain_methods.__index,' ',repr(moho.aibrain_methods))

local CreateEngineerManager         = import('/moho64ui/loud/sim/engineermanager.lua').CreateEngineerManager
local CreateFactoryBuilderManager   = import('/moho64ui/loud/sim/factorybuildermanager.lua').CreateFactoryBuilderManager
local CreatePlatoonFormManager      = import('/moho64ui/loud/sim/platoonformmanager.lua').CreatePlatoonFormManager

--local SUtils = import('/moho64ui/loud/ai/sorianutilities.lua')
--local StratManager = import('/lua/sim/StrategyManager.lua')

local LOUDGETN      = table.getn
local LOUDINSERT    = table.insert
local LOUDSTRING    = string.find

local TrashBag = TrashBag
local TrashAdd = TrashBag.Add
local unpack = unpack

local ForkThread = ForkThread
local WaitTicks = coroutine.yield

local GetBlueprint      = moho.entity_methods.GetBlueprint
local GetListOfUnits    = moho.aibrain_methods.GetListOfUnits
local GetTerrainHeight  = GetTerrainHeight

local IsPlaying = false
local CurrentVOPlaying = false

local factions = {'UEF', 'Aeon', 'Cybran', 'Seraphim'}

Methods = {

	OnSpawnPreBuiltUnits = function(self, multoverride)
    
        local multE, multM, engy
    
        if multoverride and multoverride <= 1.25 then
            return
        end

        -- if Pre-Built is not turned on, apply based on outnumbered
        if multoverride then
        
            LOG("     "..self.Nickname.." Pre-Built units is OFF")
            LOG("     "..self.Nickname.." Applying Outnumbered Pre-Built units - factor "..multoverride)
            
            multE   = multoverride + .2
            multM   = multoverride - .35
            engy    = multoverride - .25
            
            multE   = math.round(multE)
            multM   = math.round(multM)
            engy    = math.round(engy)
            
        -- Pre-Built is ON, outnumbered is added to base amounts
        else
        
            LOG("     "..self.Nickname.." Pre-Built units is ON")
   
            -- base amount
            multE   =  3
            multM   =  2
            engy    =  1

            local outnumberfactor = math.max(1, self.OutnumberedRatio) 
        
            LOG("     "..self.Nickname.." Applying Pre-Built units - factor "..outnumberfactor)
            
            -- if outnumbered more than 1.25
            if outnumberfactor >= 1.25 then
            
                multE   =  multE * math.round(outnumberfactor +.2)
                multM   =  multM * math.round(outnumberfactor -.35)
                engy    =  engy * math.round(outnumberfactor)
                
            end
            
            multE   = math.round(multE)
            multM   = math.round(multM)
            engy    = math.round(engy)
        end
        
        if math.max(multE,multM,engy) < 1 then
            return
        end
      
        multE = math.max(0, multE)
        multM = math.max(0, multM)
        engy = math.max(0, engy)
        
        LOG("     "..self.Nickname.." receives "..multM.." mass "..multE.." energy structures and "..engy.." engineers")

        local factionIndex = self.FactionIndex

        local resourceStructure
        local resourceStructures = {}

        local initialUnit
        local initialUnits = {}
        
        local initialengineer
        local initialengineers = {}

        local posX, posY = self:GetArmyStartPos()

        if factionIndex == 1 then
		
			resourceStructure = 'UEB1103'
			initialUnit = 'UEB1101'
            initialengineer = 'UEL0105'
			
        elseif factionIndex == 2 then
		
			resourceStructure = 'UAB1103'
			initialUnit = 'UAB1101'
            initialengineer = 'UAL0105'			

        elseif factionIndex == 3 then
		
			resourceStructure = 'URB1103'
			initialUnit = 'URB1101'
            initialengineer = 'URL0105'			

		elseif factionIndex == 4 then
		
			resourceStructure = 'XSB1103'
			initialUnit = 'XSB1101'
            initialengineer = 'XSL0105'			

        end

        if multM > 0 then
        
            for index = 1, multM do
                table.insert( resourceStructures, resourceStructure )
            end
        end
        
        if multE > 0 then
        
            for index = 1, multE do
                table.insert( initialUnits, initialUnit )
            end
        end
        
        if engy > 0 then
            
            for index = 1, engy do
                table.insert( initialengineers, initialengineer )
            end
        end

        if resourceStructures then
        
            local mult = math.max( multE, multM, engy)
		
    		-- place resource structures down
    		for _, v in resourceStructures do
			
                local unit = self:CreateResourceBuildingNearest(v, posX, posY)
				
                if unit != nil and unit:GetBlueprint().Physics.FlattenSkirt then
				
                    unit:CreateTarmac(true, true, true, false, false)
					
                end
				
				-- AI may have upgrade threads to run - delay them so they dont all happen on same tick
				if self.BrainType != 'Human' then
                
                    if unit.LaunchUpgradeThread then
				
                        unit:ForkThread( function(unit) mult = mult + 1 WaitTicks( 1 + (mult*75)) unit:LaunchUpgradeThread(self) end )
                    
                    end

				end
				
    		end
			
    	end

		if initialUnits then
		
    		-- place initial units down
    		for k, v in initialUnits do
			
                local unit = self:CreateUnitNearSpot(v, posX, posY)
				
                if unit != nil and unit:GetBlueprint().Physics.FlattenSkirt then
				
                    unit:CreateTarmac(true, true, true, false, false)
					
                end
				
    		end
			
    	end
        
        if initialengineers then
        
            for k,v in initialengineers do
            
            	local unit = self:CreateUnitNearSpot(v, posX, posY)
             
            end
            
        end

        --- record that brain had prebuilt units
		self.PreBuilt = true

    end,

    AddBuilderManagers = function(self, position, radius, baseName, useCenter, rallypointradius, countedbase, rallypointorientation )
	
		local basetype = "Land"
	
		-- this insures that the position stored for each manager has all 3 components
		position[2] = GetTerrainHeight( position[1], position[3] )
		
		-- gets the water surface as opposed to seabed for naval positions
		-- this allows us to do unique things for either Land or Naval bases
        if GetSurfaceHeight( position[1], position[3] ) > position[2] then
		
            position[2] = GetSurfaceHeight( position[1], position[3] )
			
			basetype = "Sea"
        end

		-- add the buildermanager record to this brain
        self.BuilderManagers[baseName] = {
		
			BaseName = baseName,
			BaseType = basetype,
            
            -- The CountedBase flag indicates if this base is Production Base(counted)
			CountedBase = countedbase,
			
            -- The nofactorycount value increases every 25 seconds when there are no ENGINEERS OR FACTORIES at a 'counted'(production base)
            -- This is NOT used for 'non-counted' bases ( all forms of DP) - which only die when ALL structures are destroyed --
            
			-- we set it to 2 so if the initial structures don't last we'll kill the base in about 3 minutes 
            -- otherwise a production base will last upto 4 minutes afetr all ENGINEERS & FACTORIES are destroyed
            -- in the hope that another engineer will arrive to continue the base operations
            nofactorycount = 2,						-- keeps track of how many sequential DeadBaseMonitor checks reported 'no factories'
			
            Position = table.copy(position),		-- stores the location of this base for quick reference
			
            PrimaryLandAttackBase = false,				-- a new base is never the primary until assigned
			PrimarySeaAttackBase = false,
			
			RallyPointRadius = rallypointradius or 50,
			
			Radius = radius,
		
			-- setup the 3 builders
            EngineerManager     = CreateEngineerManager(self, baseName, position, radius),
            FactoryManager      = CreateFactoryBuilderManager(self, baseName, position, basetype),
            PlatoonFormManager  = CreatePlatoonFormManager(self, baseName, position, radius),
			
        }
    
        --LoudDebug("*AI DEBUG "..self.Nickname.." Adding BuilderManagers for "..repr(baseName).." at "..repr(self:GetStartVector3f()) )
        
        if baseName == 'MAIN' then
            
            -- turn on the PrimaryLandAttackBase flag for MAIN
            self.BuilderManagers.MAIN.PrimaryLandAttackBase = true
            self.PrimaryLandAttackBase = 'MAIN'
        end

		if ScenarioInfo.BaseMonitorDialog then
            LoudDebug("*AI DEBUG "..self.Nickname.." "..repr(baseName).." Created on tick "..GetGameTick() )
        end
        
		-- increment the total number of bases used by this brain
		self.NumBases = self.NumBases + 1
        
        -- increment the base counter for production bases (those that have factories)
		if countedbase then
		
			if basetype == "Sea" then	
				self.NumBasesNaval = self.NumBasesNaval + 1
			else
				self.NumBasesLand = self.NumBasesLand + 1
			end

		end

		-- this call will calculate the Rally Point positions for this base
		-- we do it here (just after creating the BuilderManagers record) since it relies upon data from within that table (as opposed to doing it during it's creation)
		self.BuilderManagers[baseName].RallyPoints = SetBaseRallyPoints( self, baseName, basetype, rallypointradius, rallypointorientation )
		
		-- start the BaseMonitor process for this base
		self.BuilderManagers[baseName].EngineerManager:BaseMonitorSetup( self )
		
        -- check if we need to assign new primary attack bases
		SetPrimaryLandAttackBase(self, 'NewBase'..baseName)
		SetPrimarySeaAttackBase(self)
    end,

    ForkThread = function(self, fn, ...)

        local thread = ForkThread(fn, self, unpack(arg))
		
        TrashAdd( self.Trash, thread )
		
        return thread
		
    end,
    
    -- this version does NOT return the handle,

    ForkThread1 = function(self, fn)
	
        TrashAdd( self.Trash, ForkThread(fn, self))
		
    end,

    OnDestroy = function(self)
	
        if self.BuilderManagers then
		
            if self.ConditionsMonitor then self.ConditionsMonitor:Destroy() end
			
            for k,v in self.BuilderManagers do
			
				v.EngineerManager:SetEnabled(self,false)
				v.FactoryManager:SetEnabled(self,false)
				v.PlatoonFormManager:SetEnabled(self,false)
                v.FactoryManager:Destroy()
                v.PlatoonFormManager:Destroy()
                v.EngineerManager:Destroy()
                --v.StrategyManager:Destroy()
            end
			
        end
        
        if self.Trash then
		
            self.Trash:Destroy()
			
        end

    end,

	RebuildTable = function(self, oldtable)
	
		local temptable = {}
		local LOUDINSERT = table.insert
		local type = type
		
		for k,v in oldtable do
		
			if v != nil then
			
				if type(k) == 'string' then
				
					temptable[k] = v
					
				else
				
					LOUDINSERT(temptable, v)
					
				end
				
			end
			
		end
		
		return temptable
		
	end,

    TotalCheat = function(self)
        return (self.CheatValue or 1) + (self.FeedbackCheat or 0) + (self.TimeCheat or 0)
    end,

    GetStartVector3f = function(self)
	
        local startX, startZ = self:GetArmyStartPos()

        return { startX, GetTerrainHeight( startX, startZ ), startZ }
    end,

}
