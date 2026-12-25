-----------------------------------------------------------------------------------------------
-- Client Lua Script for Accountability
-- Copyright (c) NCsoft. All rights reserved
-- CREATED BY: Allie, DoctorHouse
-----------------------------------------------------------------------------------------------

require "Window"
 
-----------------------------------------------------------------------------------------------
-- Accountability Module Definition
-----------------------------------------------------------------------------------------------
local Accountability = {}

--Messages are plain strings (the client no longer sends tables):
--  "1|J"                              someone joined, please send your state
--  "1|U|classId|id,ia,ready,cd;..."   my interrupts
local ITProtocol = "1"
local ITMsg = {
	Join = "J",
	Update = "U"
}
local ITChannelName = "Accountability"

--Debugging
local AccountabilityDebug = false

-----------------------------------------------------------------------------------------------
-- Initialization
-----------------------------------------------------------------------------------------------
function Accountability:new(o)
    o = o or {}
    setmetatable(o, self)
    self.__index = self

	o.savedSettings = nil
	o.settings = {
		cdbar = false,
		viewMode = 1,
		rowHeight = 25,
		viewRowCount = 5,
		windowAnchors = {},
		windowLocked = false
	}

	o.group = {}            --Keep track of the group's interrupt
	o.myInterrupts = {}     --Keep track of your own interrupts
	o.channel = nil         --Current group channel, nil if not in a group
	o.inChannel = false     --Flag for tracking channel connection status
	o.lastSent = nil        --State we last told the group about
	o.resendAt = nil        --When to retry an update the client throttled
	o.classId = 0           --User's class ID
	o.playername = ""       --User's in-game name
	o.player = nil          --User's Player object
	o.onCooldown = false    --Used for tracking interrupt status
	o.onGroupStatus = false --Used for checking group offline/death status
	o.onLASUpdate = false   --Required to properly track LAS updates:
							--The AbilityBookChange event fires BEFORE the LAS changes internally.
							--This flag is set by the event, causing a timer to update myInterrupts
							--AFTER the LAS has been changed internally. If carbine fixes this event,
							--this will no longer be required.
	o.redrawUI = false
	o.uiSlots = {}		    --For updating the UI easily
	o.wmr = false		    --Required due to Carbine event oddities
	o.anchors = {nil}
	
	--Every interrupt in the game, minus bruiser bot (because it sucks)
	--iaTiers is the interrupt armor destroyed at each tier, from the client's spell data
	o.interruptDb = {  
		-- Warrior
		{
			[18363] = {
				name = "Grapple",
				sprite = "Icon_SkillPhysical_UI_wr_whip",
				iaTiers = {
					1, 1, 1, 1, 1, 1, 1, 1, 1
				}
			},
			
			[18547] = {
				name = "Flash Bang",
				sprite = "Icon_SkillPhysical_UI_wr_grenade",
				iaTiers = {
					1, 1, 1, 1, 1, 1, 1, 1, 1
				}	
			},
			
			[38017] = {
				name = "Kick",
				sprite = "Icon_SkillPhysical_UI_wr_punt",
				iaTiers = {
					1, 1, 1, 1, 2, 2, 2, 2, 2
				}
			},
		},
		
		-- Engineer
		{
			[25635] = {
				name = "Zap",
				sprite = "ClientSprites:Icon_SkillEngineer_Zap",
				iaTiers = {
					1, 1, 1, 1, 2, 2, 2, 2, 2
				}
			},
			
			[34176] = {
				name = "Obstruct Vision",
				sprite = "ClientSprites:Icon_SkillEngineer_Shock_Wave",
				iaTiers = {
					1, 1, 1, 1, 1, 1, 1, 1, 1
				}
			},
		},
		
		-- Esper
		{
			[19022] = {
				name = "Crush",
				sprite = "Icon_SkillMind_UI_espr_crush",
				iaTiers = {
					1, 1, 1, 1, 2, 2, 2, 2, 2
				}
			},
			
			[19355] = {
				name = "Incapacitate",
				sprite = "ClientSprites:Icon_SkillEsper_Sudden_Quiet",
				iaTiers = {
					1, 1, 1, 1, 1, 1, 1, 1, 1
				}
			},
			
			[19029] = {
				name = "Shockwave",
				sprite = "Icon_SkillMind_UI_espr_shockwave",
				iaTiers = {
					1, 1, 1, 1, 1, 1, 1, 1, 1
				}
			},
		},
		
		-- Medic
		{
			[26543] = {
				name = "Paralytic Surge",
				sprite = "ClientSprites:Icon_SkillMedic_paralyticsurge",
				iaTiers = {
					1, 1, 1, 1, 2, 2, 2, 2, 2
				}
			},
			
			[26529] = {
				name = "Magnetic Lockdown",
				sprite = "ClientSprites:Icon_SkillMedic_magneticlockdown",
				iaTiers = {
					1, 1, 1, 1, 1, 1, 1, 1, 1
				}
			},
		},
		
		-- Stalker
		{
			[23173] = {
				name = "Stagger",
				sprite = "Icon_SkillShadow_UI_stlkr_staggeringthrust",
				iaTiers = {
					1, 1, 1, 1, 2, 2, 2, 2, 2
				}
			},
			
			[23587] = {
				name = "False Retreat",
				sprite = "Icon_SkillShadow_UI_stlkr_shadowdash",
				iaTiers = {
					1, 1, 1, 1, 1, 1, 1, 1, 1
				}
			},
			
			[23705] = {
				name = "Collapse",
				sprite = "Icon_SkillShadow_UI_stlkr_ragingslash",
				iaTiers = {
					1, 1, 1, 1, 1, 1, 1, 1, 1
				}
			},
		},
		
		-- MYSTERY CLASS (deathknights!??!)
		{
		
		},
	
		-- Spellslinger
		{
			[30160] = {
				name = "Arcane Shock",
				sprite = "Icon_SkillSpellslinger_arcane_shock",
				iaTiers = {
					1, 1, 1, 1, 2, 2, 2, 2, 2
				}
			},
		
			[16454] = {
				name = "Spatial Shift",
				sprite = "Icon_SkillSpellslinger_spatial_shift",
				iaTiers = {
					1, 1, 1, 1, 1, 1, 1, 1, 1
				}
			},
			
			[20325] = {
				name = "Gate",
				sprite = "Icon_SkillSpellslinger_gate",
				iaTiers = {
					1, 1, 1, 1, 1, 1, 1, 1, 1
				}
			},
		}
	}

    return o
end

function Accountability:Init()
	local bHasConfigureFunction = false
	local strConfigureButtonText = ""
	local tDependencies = {
	}
    Apollo.RegisterAddon(self, bHasConfigureFunction, strConfigureButtonText, tDependencies)
end
 

-----------------------------------------------------------------------------------------------
-- Accountability OnLoad
-----------------------------------------------------------------------------------------------
function Accountability:OnLoad()
	self.xmlDoc = XmlDoc.CreateFromFile("Accountability.xml")
	self.xmlDoc:RegisterCallback("OnDocLoaded", self)
	debugprint("Loading...")
end

-----------------------------------------------------------------------------------------------
-- Accountability OnDocLoaded
-----------------------------------------------------------------------------------------------
function Accountability:OnDocLoaded()
	self:InitWindow()

	--Event Handlers/Timers/Slash Commands
	Apollo.RegisterEventHandler("WindowManagementReady", "OnWindowManagementReady", self)
	Apollo.RegisterEventHandler("Group_Join", "OnGroupJoin", self)
	Apollo.RegisterEventHandler("Group_Left", "OnGroupLeft", self)
	Apollo.RegisterEventHandler("Group_Add", "OnGroupAdd", self)
	Apollo.RegisterEventHandler("Group_Remove", "OnGroupRemove", self)
	Apollo.RegisterEventHandler("AbilityBookChange", "OnAbilityBookChange", self)
	
	Apollo.RegisterSlashCommand("acc", "OnAccountabilityOn", self)
	debugprint("Event/Slash handlers registered.")

	--Begin 'main loop'. It also starts the addon if WindowManagementReady fired
	--before we loaded, or before the player unit existed.
	self.halfSecTimer = ApolloTimer.Create(0.5, true, "OnHalfSecond", self)
end

-----------------------------------------------------------------------------------------------
-- Accountability Functions
-----------------------------------------------------------------------------------------------
function Accountability:OnWindowManagementReady()
	debugprint("Window Management Ready...")
	if self.wmr then return end

	--Variables are set here to avoid nil index errors
	self.player = GameLib.GetPlayerUnit()
	if not self.player or not self.wndMain then return end
	self.classId = self.player:GetClassId()
	self.playername = self.player:GetName()

	--This flag lets the rest of the addon know that WindowManagementReady has been called
	--and resources in GroupLib/GameLib should be available, i.e. not nil
	self.wmr = true

	if self.savedSettings then
		self.settings = self.savedSettings
		self.savedSettings = nil
		self:ApplySettings()
	end
	
	self:UpdateMyInterrupts()
	self:UpdateUI()
	
	--In case you log on into a group
	if GroupLib.GetMemberCount() > 0 then
		debugprint("Group detected, attempting to join.")
		self:OnGroupJoin()
	end
	
	self.wndMain:Invoke()
	debugprint("WMR Successful!")
end

function Accountability:OnSave(eType)
	if eType ~= GameLib.CodeEnumAddonSaveLevel.Character then
        return nil
    end

	--Never got as far as applying the saved settings: keep them as they were
	if self.savedSettings or not self.wndMain then
		return self.savedSettings and {tSettings = self.savedSettings} or nil
	end

	self.settings.windowAnchors = {self.wndMain:GetAnchorOffsets()}

	local tSave = {
		tSettings = self.settings
	}
	
	return tSave
end

function Accountability:OnRestore(eType, tSave)
	if eType ~= GameLib.CodeEnumAddonSaveLevel.Character then
        return nil
    end

	if tSave.tSettings then
		self.savedSettings = tSave.tSettings
	end
end

function Accountability:ApplySettings()
	debugprint("Applying settings...")

	--Move window
	local anchors = self.settings.windowAnchors
	if not anchors or not anchors[4] then anchors = {19, 550, 259, 714} end
	local hfoffset = self.wndMain:FindChild("Header"):GetHeight() + self.wndMain:FindChild("Footer"):GetHeight()

	--If we dont remove the event handler, the window will do all kinds of funny stuff
	self.wndMain:RemoveEventHandler("WindowSizeChanged")
	self.wndMain:SetAnchorOffsets(anchors[1], anchors[2], anchors[3], anchors[2] + hfoffset + self.settings.viewRowCount * self.settings.rowHeight)
	self.wndMain:AddEventHandler("WindowSizeChanged", "OnWindowSizeChanged", self)
	
	--Change lock icon color
	if self.settings.windowLocked then
		self.wndMain:FindChild("Header"):FindChild("LockButton"):SetSprite("CRB_Basekit:kitIcon_Holo_LockDisabled")
		self.wndMain:SetStyle("Sizable", false)
	else
		self.wndMain:FindChild("Header"):FindChild("LockButton"):SetSprite("CRB_Basekit:kitIcon_Holo_Lock")
		self.wndMain:SetStyle("Sizable", true)
	end

	debugprint("Settings applied!")
end

function Accountability:OnGroupJoin()
	if not self.wmr then return end

	--Create Entries for everyone in the group when we accept an invite
	local count = GroupLib.GetMemberCount()
	
	debugprint("Detected "  .. count .. " group members.")
	for i = 1, count, 1 do
		local player = GroupLib.GetGroupMember(i)
		
		if player and not self.group[player.strCharacterName] then
			debugprint("Adding " .. player.strCharacterName .. " to group.")
			self.group[player.strCharacterName] = {}
			self.group[player.strCharacterName].classId = player.eClassId
			self.group[player.strCharacterName].spells = {}
		end
	end
	
	--Start the channel timer (see OnCheckInChannel() for an explanation)
	self:LeaveChannel()
	self.channelTimer = ApolloTimer.Create(1, true, "OnCheckInChannel", self)

	self.wndMain:Invoke()
	self:UpdateUI()
end

function Accountability:LeaveChannel()
	if self.channelTimer then
		self.channelTimer:Stop()
		self.channelTimer = nil
	end
	self.channel = nil
	self.channelTries = 0
	self.inChannel = false
	self.lastSent = nil
	self.resendAt = nil
end

function Accountability:OnGroupLeft()
	debugprint("You have left the group.")
	if not self.wmr then return end

	--Clear all values
	self:LeaveChannel()
	self.group = {}
	
	--Empty Windows are still bad
	self:UpdateMyInterrupts()
	self.wndMain:Show(false)
	
	--In case you exit from an instance group into a normal group
	--NOTE: MIGHT BE BUGGY
	if GroupLib.GetMemberCount() > 0 then
		debugprint("You have left an INSTANCE group, attempting to join old group...")
		self:OnGroupJoin()
		self.wndMain:Invoke()
	end
	
	self:UpdateUI()
end

function Accountability:OnGroupAdd(strNewGroupMember)
	--NOTE: This function only adds new members if they don't send their initial 
	--join/update message. The OnITChannelMessage will *usually* handle adding new group members first,
	--and as such this function is only included for people who do not have the addon.
	if not self.wmr then return end
	debugprint("New party member detected.")
	if not self.group[strNewGroupMember] then
		debugprint("No message recieved from " .. strNewGroupMember .. ". Creating dummy slot.")
		self.group[strNewGroupMember] = {}
		self.group[strNewGroupMember].spells = {}
		
		local count =  GroupLib.GetMemberCount()
		
		for i = 1, count, 1 do
			local player = GroupLib.GetGroupMember(i)
			
			if player and player.strCharacterName == strNewGroupMember then
				self.group[strNewGroupMember].classId = player.eClassId
				debugprint(self.group[strNewGroupMember].classId)
				break
			end
		end
	end
	self:UpdateUI();
end

function Accountability:OnGroupRemove(playerName)
	debugprint("Removing " .. playerName .. " from group table.")
	if not self.wmr or playerName == self.playername then return end
	self.group[playerName] = nil

	self:UpdateUI();
end

function Accountability:OnAbilityBookChange()
	--The logic for this flag/event is handled in the CheckLAS() function.
	--An explanation for why it is handled this way can also be found there as well as in
	--the Init() function.
	self.onLASUpdate = true
	debugprint("LAS Change detected.")
end

function Accountability:OnITChannelMessage(channel, strMsg, strSender)
	--Only listen to people in our group. The rest of the message is checked too, as
	--anything unexpected in it would otherwise break the display.
	if type(strMsg) ~= "string" or not strSender or strSender == self.playername then return end
	if not self.group[strSender] then return end
	debugprint("Message Recieved from " .. strSender .. ".")

	local strProtocol, strType, strBody = strMsg:match("^(%d+)|(%a)|?(.*)$")
	if strProtocol ~= ITProtocol then return end

	if strType == ITMsg.Join then
		debugprint("Join message recieved. Sending update.")
		self:SendUpdate()
	elseif strType == ITMsg.Update then
		debugprint("Update recieved. Updating group table.")
		self:UpdateGroup(strSender, strBody)
	end
end

function Accountability:SendMessage(strType, strBody)
	if self.channel and self.inChannel then
		self.channel:SendMessage(ITProtocol .. "|" .. strType .. (strBody and "|" .. strBody or ""))
	end
end

function Accountability:OnMessageThrottled()
	--Too many messages: try again shortly instead of losing the update
	self.resendAt = GameLib.GetGameTime() + 2
end

function Accountability:SendUpdate()
	debugprint("Attempting to send update....")
	self:RefreshMySpells()

	local me = self.group[self.playername]
	if not me then return end

	--It is possible (and most likely) that when a new person joins a group, they will send their
	--join/update message before the Group_Add event is handled. Because of this, the message must
	--contain the persons class ID.
	local spells = {}
	for i, spell in ipairs(me.spells) do
		spells[i] = string.format("%d,%d,%d,%d", spell.id, spell.ia, spell.ready, math.ceil(spell.cd))
	end

	self.resendAt = nil
	self.lastSent = self:GetMyState()
	self:SendMessage(ITMsg.Update, self.classId .. "|" .. table.concat(spells, ";"))
end

function Accountability:UpdateGroup(name, strBody)
	--Add/Update their group table entry
	debugprint("Updating " .. name .. "'s group table entry.")
	local strClass, strSpells = strBody:match("^(%d+)|(.*)$")
	local classId = tonumber(strClass)
	local db = classId and self.interruptDb[classId]
	if not db then return end

	local spells = {}
	local now = GameLib.GetGameTime()
	for id, ia, ready, cd in strSpells:gmatch("(%d+),(%d+),(%d+),(%d+)") do
		id, ia, ready, cd = tonumber(id), tonumber(ia), tonumber(ready), tonumber(cd)
		if db[id] and #spells < 5 then
			table.insert(spells, {
				id = id,
				ia = math.min(ia, 2),
				ready = math.min(ready, 2),
				cd = math.min(cd, 120),
				expires = now + math.min(cd, 120)
			})
		end
	end

	self.group[name] = {classId = classId, spells = spells}
	self:UpdateTotalIA(name)
	
	self:UpdateUI()
end

function Accountability:UpdateTotalIA(name)
	--Calculates total interrupt armor based on tiers and available casts
	if not self.group[name] then return end
	local total = 0
	
	for i, spell in ipairs(self.group[name].spells) do
		total = total + spell.ia * spell.ready
	end
	
	self.group[name].totalIA = total
end

function Accountability:UpdateMyInterrupts()
	--Updates our own group table entry with current spells/cooldowns
	self.myInterrupts = {}
	local abilities = AbilityBook.GetAbilitiesList()
	local las = ActionSetLib.GetCurrentActionSet()
	local db = self.interruptDb[self.classId]
	
	--If this is called before ActionSetLib resources are available, this will be nil
	if not las or not abilities or not db then
		self.onLASUpdate = db ~= nil --Try again on the next tick
		return
	end
	debugprint("Updating interrupts on self.")
	for i, ability in ipairs(las) do
		--Check for what current interrupts we have on our LAS
		if db[ability] then
			for j, data in ipairs(abilities) do
				if data.nId == ability then
					local tier = data.tTiers and data.tTiers[data.nCurrentTier]
					if tier and tier.splObject then
						self.myInterrupts[ability] = {
							spell = tier.splObject,
							ia = db[ability].iaTiers[data.nCurrentTier] or 1
						}
					end
					break
				end
			end
		end
	end

	--Rebuild our group table entry
	self:RefreshMySpells()
end

function Accountability:RefreshMySpells()
	local spells = {}
	for abilityId, interrupt in pairs(self.myInterrupts) do
		local ready, cd = GetSpellReadiness(interrupt.spell)
		table.insert(spells, {id = abilityId, ia = interrupt.ia, ready = ready, cd = cd})
	end
	table.sort(spells, function(a, b) return a.id < b.id end)

	self.group[self.playername] = {classId = self.classId, spells = spells}
	self:UpdateTotalIA(self.playername)
end

function Accountability:GetMyState()
	--Changes only when an interrupt is used or comes back, not every time a cooldown ticks
	local state = {}
	for i, spell in ipairs(self.group[self.playername].spells) do
		state[i] = spell.id .. ":" .. spell.ia .. ":" .. spell.ready .. ":" .. (spell.cd > 0 and "1" or "0")
	end
	return table.concat(state, ";")
end

function Accountability:OnCheckInChannel()
	--A channel is not ready to use as soon as it is created, so this timer keeps checking.
	--Once it is ready we announce ourselves, which makes everyone else send their interrupts.
	if self.inChannel then return end
	debugprint("Attempting to join channel.")

	--Ask for the channel again now and then in case the first request was lost
	if not self.channel or self.channelTries >= 10 then
		self.channelTries = 0
		self.channel = ICCommLib.JoinChannel(ITChannelName, ICCommLib.CodeEnumICCommChannelType.Group)
	end
	self.channelTries = self.channelTries + 1

	if self.channel and self.channel:IsReady() then
		self.channel:SetReceivedMessageFunction("OnITChannelMessage", self)
		self.channel:SetThrottledFunction("OnMessageThrottled", self)
		self.inChannel = true
		self.channelTimer:Stop()
		self.channelTimer = nil
		self:SendMessage(ITMsg.Join)
		self:SendUpdate()
		debugprint("Channel joined!")
	end
end

function Accountability:CheckLAS()
	--This is due to Carbines wonkiness. You would think an AbilityBookChange event would be
	--fired only when the LAS is actually changed, but NOOOOO, whenever someome switches to a different
	--instance (continent to continent, house to house, anywhere to instance, etc.) Carbines event system
	--fires off TEN BILLION AbilityBookChange events before the UI has had time to load resources for
	--GameLib, ActionSetLib, GroupLib.....you'll notice all the funtions contained in the following if-statement 
	--use ALL of those (This kills the addon). Instead we use a flag and let our 'main loop'  continuously 
	--check if an AbilityBookChange event has been recieved AND WindowManagementReady() has been called.
	-- This *should* gaurantee that nothing breaks (at least it seems to).
	if self.onLASUpdate and self.wmr then
		self.onLASUpdate = false
		self:UpdateMyInterrupts()
		self:SendUpdate()
		self.redrawUI = true
		debugprint("LAS updated.")
	end	
end

function Accountability:CheckGroupStatus()
	--Check if a party member has been killed or gone offline
	for name in pairs(self.group) do
		if not IsAlive(name) or not IsOnline(name) then
			debugprint("Dead/Offline player detected (" .. name .. ").")
			self.redrawUI = true
			self.onGroupStatus = true
			return
		end
	end
	
	--We will only reach here if a group member was dead or offline previously but now no one is
	if self.onGroupStatus then
		self.redrawUI = true
		self.onGroupStatus = false
	end
end

function Accountability:CheckMyCooldowns()
	--Tell the group when an interrupt is used or comes back. Everyone counts the
	--cooldown down themselves, so there is no need to send it twice a second.
	self:RefreshMySpells()

	local cooling = false
	for i, spell in ipairs(self.group[self.playername].spells) do
		cooling = cooling or spell.cd > 0
	end
	--One extra redraw after the last cooldown ends, to clear the timer text
	if cooling or self.onCooldown then
		self.redrawUI = true
	end
	self.onCooldown = cooling

	if self:GetMyState() ~= self.lastSent or (self.resendAt and GameLib.GetGameTime() >= self.resendAt) then
		self:SendUpdate()
		self.redrawUI = true
	end
end

function Accountability:CheckGroupCooldowns()
	--Count down the cooldowns other people told us about
	local now = GameLib.GetGameTime()
	for name, player in pairs(self.group) do
		for i, spell in ipairs(player.spells) do
			if spell.expires then
				spell.cd = math.max(0, spell.expires - now)
				if spell.cd == 0 then
					spell.expires = nil
					spell.ready = math.max(spell.ready, 1)
					self:UpdateTotalIA(name)
				end
				self.redrawUI = true
			end
		end
	end
end

function Accountability:OnHalfSecond()
	--Every half second we check if we have changed our LAS, if a group member has died or gone offline,
	--or if we have used a cooldown.
	if not self.wmr then
		self:OnWindowManagementReady()
		return
	end

	self:CheckLAS() 
	self:CheckGroupStatus()
	self:CheckMyCooldowns()
	self:CheckGroupCooldowns()
	
	--If any check function has found an update, we will redraw the UI.
	if self.redrawUI then
		self.redrawUI = false
		self:UpdateUI()
	end
end

function Accountability:OnAccountabilityOn()
	if self.wndMain:IsVisible() then
		self.wndMain:Close()
	else
	    self.wndMain:Invoke()
	end
end


--Utilities

--Returns how many times the spell can be cast right now, and the seconds until the next
--cast comes back. Grapple and Gate hold two charges at higher tiers.
function GetSpellReadiness(spell)
	local cd = spell:GetCooldownRemaining() or 0
	local charges = spell:GetAbilityCharges()

	if charges and (charges.nChargesMax or 0) > 1 then
		local ready = charges.nChargesRemaining or 0
		if ready >= charges.nChargesMax then
			return ready, 0
		end
		local left = charges.fRechargePercentRemaining or 0
		if left > 1 then left = left / 100 end
		return ready, math.max(left * (charges.fRechargeTime or 0), 0.1)
	end

	return cd > 0 and 0 or 1, cd
end

function IsOnline(strPlayerName)
	local player = GameLib.GetPlayerUnit()
	
	if player and strPlayerName == player:GetName() then
		return true
	end

	local count = GroupLib.GetMemberCount()
	if count > 0 then
		for i = 1, count, 1 do
			local player = GroupLib.GetGroupMember(i)
			
			if player and player.strCharacterName == strPlayerName then
				return player.bIsOnline
			end
		end
	end
	return false
end	

function IsAlive(strPlayerName)
	local player = GameLib.GetPlayerUnit()
	
	if player and strPlayerName == player:GetName() then
		return not player:IsDead()
	end

	local count = GroupLib.GetMemberCount()
	if count > 0 then
		for i = 1, count, 1 do
			local player = GroupLib.GetGroupMember(i)
			
			if player and player.strCharacterName == strPlayerName then
				return player.nHealth > 0
			end
		end
	end
	return false
end

function debugprint(str) 
	if AccountabilityDebug then
		Print(str)
	end
end


-----------------------------------------------------------------------------------------------
-- Accountability Instance
-----------------------------------------------------------------------------------------------
local AccountabilityInst = Accountability:new()
AccountabilityInst:Init()
