-----------------------------------------------------------------------------------------------
-- Client Lua Script for AmpClassIcons
-- Copyright (c) NCsoft. All rights reserved
-----------------------------------------------------------------------------------------------
 
require "Window"
 
-----------------------------------------------------------------------------------------------
-- AmpClassIcons Module Definition
-----------------------------------------------------------------------------------------------
local AmpClassIcons = {} 
 
-----------------------------------------------------------------------------------------------
-- Constants
-----------------------------------------------------------------------------------------------
-- Item types from the client's Item2Type table. These are the same in every
-- language, unlike the type names.
local ktAmpSprites = {
	[394] = "NewSprite:AMP_Class_Icon_Warrior",
	[395] = "NewSprite:AMP_Class_Icon_Engineer",
	[396] = "NewSprite:AMP_Class_Icon_Medic",
	[397] = "NewSprite:AMP_Class_Icon_Stalker",
	[398] = "NewSprite:AMP_Class_Icon_Esper",
	[399] = "NewSprite:AMP_Class_Icon_Spellslinger",
}
 
-----------------------------------------------------------------------------------------------
-- Initialization
-----------------------------------------------------------------------------------------------
function AmpClassIcons:new(o)
    o = o or {}
    setmetatable(o, self)
    self.__index = self 

    -- initialize variables here

    return o
end

function AmpClassIcons:Init()
	local bHasConfigureFunction = false
	local strConfigureButtonText = ""
	local tDependencies = {
		"GuildBank",
	}
    Apollo.RegisterAddon(self, bHasConfigureFunction, strConfigureButtonText, tDependencies)
end
 

-----------------------------------------------------------------------------------------------
-- AmpClassIcons OnLoad
-----------------------------------------------------------------------------------------------
function AmpClassIcons:OnLoad()
    -- load our form file
	self.xmlDoc = XmlDoc.CreateFromFile("AmpClassIcons.xml")
	self.xmlDoc:RegisterCallback("OnDocLoaded", self)
	
	-- loads the custom created sprites for the addon
	Apollo.LoadSprites("NewSprite.xml")
	
	self:HookGuildBank()
end

-----------------------------------------------------------------------------------------------
-- AmpClassIcons OnDocLoaded
-----------------------------------------------------------------------------------------------
function AmpClassIcons:OnDocLoaded()

	if self.xmlDoc ~= nil and self.xmlDoc:IsLoaded() then
	    self.wndMain = Apollo.LoadForm(self.xmlDoc, "AmpClassIconsForm", nil, self)
		if self.wndMain == nil then
			Apollo.AddAddonErrorText(self, "Could not load the main window for some reason.")
			return
		end
		
	    self.wndMain:Show(false, true)

		-- if the xmlDoc is no longer needed, you should set it to nil
		-- self.xmlDoc = nil
		
		-- Register handlers for events, slash commands and timer, etc.
		-- e.g. Apollo.RegisterEventHandler("KeyDown", "OnKeyDown", self)
		--Apollo.RegisterEventHandler("GuildBankTab", "OnBankTab", self)

		-- Do additional Addon initialization here
	end
end

-----------------------------------------------------------------------------------------------
-- AmpClassIcons Functions
-----------------------------------------------------------------------------------------------
-- Define general functions here

--Let the Guild Bank draw each item itself, then swap the icon if it is a class AMP
function AmpClassIcons:HookGuildBank()
	local gbAddon = Apollo.GetAddon("GuildBank")
	if not gbAddon or not gbAddon.HelperDrawBankItem then
		return
	end

	local fnDrawBankItem = gbAddon.HelperDrawBankItem
	gbAddon.HelperDrawBankItem = function(tBank, itemDrawing, nTab, nInventorySlot, ...)
		fnDrawBankItem(tBank, itemDrawing, nTab, nInventorySlot, ...)

		local strSprite = itemDrawing and ktAmpSprites[itemDrawing:GetItemType()]
		local tSlots = tBank.tWndRefs and tBank.tWndRefs.tBankItemSlots
		local wndBankSlot = tSlots and tSlots[nInventorySlot]
		if strSprite and wndBankSlot then
			wndBankSlot:FindChild("BankItemIcon"):SetSprite(strSprite)
		end
	end
end

-----------------------------------------------------------------------------------------------
-- AmpClassIconsForm Functions
-----------------------------------------------------------------------------------------------
-- when the OK button is clicked
function AmpClassIcons:OnOK()
	self.wndMain:Close() -- hide the window
end

-- when the Cancel button is clicked
function AmpClassIcons:OnCancel()
	self.wndMain:Close() -- hide the window
end


-----------------------------------------------------------------------------------------------
-- AmpClassIcons Instance
-----------------------------------------------------------------------------------------------
local AmpClassIconsInst = AmpClassIcons:new()
AmpClassIconsInst:Init()
