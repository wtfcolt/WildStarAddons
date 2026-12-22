-----------------------------------------------------------------------------------------------
-- ChallengeIgnore
-- Ignore challenges you don't want: when one starts it is abandoned straight away, and its
-- tracker entry, popups, sounds and map icons are kept out of the way. Meant for challenges
-- that are broken on the server and keep retriggering.
-----------------------------------------------------------------------------------------------

require "Window"
require "ChallengesLib"

local ChallengeIgnore = {}

local knSaveVersion = 1
local knMaxRecent = 15
local knAbandonThrottle = 2     -- seconds between abandon requests for one challenge
local knNotifyThrottle = 60     -- seconds between chat notes for one challenge

-- Carbine handlers to skip for ignored challenges. Abandon/completed handlers are left alone
-- so Carbine's windows clean themselves up.
local ktHooks = {
	ChallengeDisplay = {
		"OnChallengeActivate", "OnChallengeUpdated", "OnChallengeTierAchieved", "OnChallengeLeftArea",
		"OnChallengeFail", "OnChallengeActivateSound", "OnChallengeAbandonSound", "OnChallengeFailSound",
		"OnChallengeTierAchievedSound",
	},
	ChallengeTracker = {
		"OnChallengeActivate", "OnChallengeAreaRestriction", "OnChallengeCooldownActive", "OnChallengeFailArea",
		"OnChallengeFailGeneric", "OnChallengeFailTime", "OnChallengeLeftArea", "OnChallengeRewardListReady",
		"OnChallengeTierAchieved", "OnChallengeTimeUpdated", "OnChallengeUpdated",
	},
	ZoneMap = { "OnAddChallengeIcon", "OnFlashChallengeIcon" },
	MiniMap = { "OnAddChallengeIcon", "OnFlashChallengeIcon" },
	HUDAlerts = { "OnChallengeUnlocked" },
}

-----------------------------------------------------------------------------------------------
-- Initialization
-----------------------------------------------------------------------------------------------
function ChallengeIgnore:new(o)
	o = o or {}
	setmetatable(o, self)
	self.__index = self

	o.tIgnored = {}           -- [idChallenge] = { strName, strZone }
	o.tSettings = { bAbandon = true, bHide = true, bNotify = true }
	o.tRecent = {}            -- { idChallenge, strName, strZone } newest first
	o.tLastAbandon = {}
	o.tLastNotify = {}
	o.tHooked = {}
	return o
end

function ChallengeIgnore:Init()
	Apollo.RegisterAddon(self, true, "Challenge Ignore", {})
end

function ChallengeIgnore:OnLoad()
	self.xmlDoc = XmlDoc.CreateFromFile("ChallengeIgnore.xml")
	self.xmlDoc:RegisterCallback("OnDocLoaded", self)

	Apollo.RegisterSlashCommand("chignore", "OnSlashCommand", self)
	Apollo.RegisterEventHandler("ChallengeActivate", "OnChallengeActivate", self)
	Apollo.RegisterEventHandler("ChallengeUpdated", "OnChallengeUpdated", self)
	Apollo.RegisterEventHandler("ChangeWorld", "OnChangeWorld", self)
	Apollo.RegisterEventHandler("InterfaceMenuListHasLoaded", "OnInterfaceMenuListHasLoaded", self)
	Apollo.RegisterEventHandler("ChallengeIgnore_Toggle", "OnToggle", self)

	-- Carbine's challenge addons may load after this one: keep trying to hook for a while.
	self.nHookTries = 0
	self.timerHook = ApolloTimer.Create(1, true, "OnHookTimer", self)
	self:InstallHooks()

	-- Catch an ignored challenge that is already running at login.
	self.timerSweep = ApolloTimer.Create(5, false, "SweepActive", self)
end

function ChallengeIgnore:OnDocLoaded()
	if not self.xmlDoc or not self.xmlDoc:IsLoaded() then return end
	self:OnInterfaceMenuListHasLoaded()
end

function ChallengeIgnore:OnInterfaceMenuListHasLoaded()
	Event_FireGenericEvent("InterfaceMenuList_NewAddOn", "Challenge Ignore",
		{"ChallengeIgnore_Toggle", "", "CRB_Basekit:kitIcon_Holo_Exclamation"})
end

function ChallengeIgnore:OnConfigure()
	self:Open()
end

-----------------------------------------------------------------------------------------------
-- Helpers
-----------------------------------------------------------------------------------------------
local function ChallengeId(arg)
	if type(arg) == "number" then return arg end
	if type(arg) == "userdata" or type(arg) == "table" then
		local bOk, id = pcall(function() return arg:GetId() end)
		if bOk and type(id) == "number" then return id end
	end
	return nil
end

local function FindChallenge(idChallenge)
	local tList = ChallengesLib.GetActiveChallengeList()
	if not tList then return nil end
	for _, clg in pairs(tList) do
		if clg:GetId() == idChallenge then return clg end
	end
	return nil
end

local function Describe(clg)
	local strZone = ""
	local tZone = clg.GetZoneInfo and clg:GetZoneInfo()
	if type(tZone) == "table" and tZone.strZoneName then strZone = tZone.strZoneName end
	return clg:GetName() or ("Challenge " .. clg:GetId()), strZone
end

function ChallengeIgnore:Print(str)
	ChatSystemLib.PostOnChannel(ChatSystemLib.ChatChannel_System, str, "ChallengeIgnore")
end

function ChallengeIgnore:IsIgnored(idChallenge)
	return idChallenge ~= nil and self.tIgnored[idChallenge] ~= nil
end

function ChallengeIgnore:Abandon(idChallenge)
	if not self.tSettings.bAbandon then return end
	local fNow = os.clock()
	if self.tLastAbandon[idChallenge] and fNow - self.tLastAbandon[idChallenge] < knAbandonThrottle then return end
	self.tLastAbandon[idChallenge] = fNow

	ChallengesLib.AbandonChallenge(idChallenge)

	if self.tSettings.bNotify then
		local nLast = self.tLastNotify[idChallenge]
		if not nLast or fNow - nLast > knNotifyThrottle then
			self.tLastNotify[idChallenge] = fNow
			self:Print(string.format("Abandoned ignored challenge: %s", self.tIgnored[idChallenge].strName))
		end
	end
end

function ChallengeIgnore:RememberRecent(clg)
	local id = clg:GetId()
	local strName, strZone = Describe(clg)
	for idx = #self.tRecent, 1, -1 do
		if self.tRecent[idx].id == id then table.remove(self.tRecent, idx) end
	end
	table.insert(self.tRecent, 1, { id = id, strName = strName, strZone = strZone })
	while #self.tRecent > knMaxRecent do table.remove(self.tRecent) end
end

-----------------------------------------------------------------------------------------------
-- Events
-----------------------------------------------------------------------------------------------
function ChallengeIgnore:OnChallengeActivate(clg)
	local id = ChallengeId(clg)
	if not id then return end
	if type(clg) ~= "number" then self:RememberRecent(clg) end
	if self:IsIgnored(id) then
		self:Abandon(id)
	end
	self:RefreshIfShown()
end

function ChallengeIgnore:OnChallengeUpdated(idChallenge)
	if not self:IsIgnored(idChallenge) then return end
	local clg = FindChallenge(idChallenge)
	if clg and clg:IsActivated() then
		self:Abandon(idChallenge)
	end
end

function ChallengeIgnore:OnChangeWorld()
	self.timerSweep = ApolloTimer.Create(5, false, "SweepActive", self)
end

function ChallengeIgnore:SweepActive()
	local tList = ChallengesLib.GetActiveChallengeList()
	if not tList then return end
	for _, clg in pairs(tList) do
		local id = clg:GetId()
		if self:IsIgnored(id) and clg:IsActivated() then
			self:Abandon(id)
		end
	end
end

-----------------------------------------------------------------------------------------------
-- Hooks into Carbine's challenge UI
-----------------------------------------------------------------------------------------------
function ChallengeIgnore:InstallHooks()
	local bAll = true
	for strAddon, arHandlers in pairs(ktHooks) do
		if not self.tHooked[strAddon] then
			local addon = Apollo.GetAddon(strAddon)
			if addon then
				for _, strHandler in ipairs(arHandlers) do
					local fnOrig = addon[strHandler]
					if type(fnOrig) == "function" then
						addon[strHandler] = function(this, arg1, ...)
							if self.tSettings.bHide and self:IsIgnored(ChallengeId(arg1)) then
								return
							end
							return fnOrig(this, arg1, ...)
						end
					end
				end
				self.tHooked[strAddon] = true
			else
				bAll = false
			end
		end
	end
	return bAll
end

function ChallengeIgnore:OnHookTimer()
	self.nHookTries = self.nHookTries + 1
	-- Not every UI replacement has all of these addons, so give up after a minute.
	if self:InstallHooks() or self.nHookTries >= 60 then
		self.timerHook:Stop()
	end
end

-----------------------------------------------------------------------------------------------
-- Ignore list
-----------------------------------------------------------------------------------------------
function ChallengeIgnore:Ignore(id, strName, strZone)
	if not id then return end
	self.tIgnored[id] = { strName = strName or ("Challenge " .. id), strZone = strZone or "" }
	self:Print(string.format("Ignoring challenge: %s", self.tIgnored[id].strName))
	local clg = FindChallenge(id)
	if clg and clg:IsActivated() then
		self.tLastAbandon[id] = nil
		self:Abandon(id)
	end
	self:RefreshIfShown()
end

function ChallengeIgnore:Unignore(id)
	local tEntry = self.tIgnored[id]
	if not tEntry then return end
	self.tIgnored[id] = nil
	self:Print(string.format("No longer ignoring challenge: %s", tEntry.strName))
	self:RefreshIfShown()
end

function ChallengeIgnore:OnSlashCommand(strCmd, strArgs)
	local strArg = (strArgs or ""):match("^%s*(.-)%s*$"):lower()
	if strArg == "last" then
		local tLast = self.tRecent[1]
		if tLast then
			self:Ignore(tLast.id, tLast.strName, tLast.strZone)
		else
			self:Print("No challenge has started this session.")
		end
	elseif strArg == "list" then
		local nCount = 0
		for id, tEntry in pairs(self.tIgnored) do
			nCount = nCount + 1
			self:Print(string.format("%d: %s%s", id, tEntry.strName, tEntry.strZone ~= "" and (" (" .. tEntry.strZone .. ")") or ""))
		end
		if nCount == 0 then self:Print("No challenges are ignored.") end
	elseif strArg:match("^remove%s+%d+$") then
		self:Unignore(tonumber(strArg:match("%d+")))
	elseif strArg == "" then
		self:Open()
	else
		self:Print("/chignore - open the window; /chignore last - ignore the challenge that started last; /chignore list; /chignore remove <id>")
	end
end

-----------------------------------------------------------------------------------------------
-- Window
-----------------------------------------------------------------------------------------------
function ChallengeIgnore:OnToggle()
	if self.wndMain and self.wndMain:IsValid() and self.wndMain:IsShown() then
		self.wndMain:Close()
	else
		self:Open()
	end
end

function ChallengeIgnore:Open()
	if not self.xmlDoc or not self.xmlDoc:IsLoaded() then return end
	if not self.wndMain or not self.wndMain:IsValid() then
		self.wndMain = Apollo.LoadForm(self.xmlDoc, "ChallengeIgnoreForm", nil, self)
		self.wndMain:FindChild("SearchBox"):SetPrompt("Search challenges by name or zone")
		-- Restore only the position, so a layout change never brings back an old size.
		local tPos = self.tSettings.tPos
		if type(tPos) == "table" and tPos.nLeft and tPos.nTop then
			local nL, nT, nR, nB = self.wndMain:GetAnchorOffsets()
			self.wndMain:SetAnchorOffsets(tPos.nLeft, tPos.nTop, tPos.nLeft + nR - nL, tPos.nTop + nB - nT)
		end
	end
	self.wndMain:FindChild("AbandonBtn"):SetCheck(self.tSettings.bAbandon)
	self.wndMain:FindChild("HideBtn"):SetCheck(self.tSettings.bHide)
	self.wndMain:FindChild("NotifyBtn"):SetCheck(self.tSettings.bNotify)
	self.wndMain:Invoke()
	self:Refresh()
end

function ChallengeIgnore:RefreshIfShown()
	if self.wndMain and self.wndMain:IsValid() and self.wndMain:IsShown() then
		self:Refresh()
	end
end

function ChallengeIgnore:AddRow(wndList, id, strName, strZone, strBtn, strHandler)
	local wndRow = Apollo.LoadForm(self.xmlDoc, "ChallengeRow", wndList, self)
	wndRow:FindChild("Name"):SetText(strName)
	wndRow:FindChild("Zone"):SetText(strZone ~= "" and strZone or ("id " .. id))
	local wndBtn = wndRow:FindChild("RowBtn")
	wndBtn:SetText(strBtn)
	wndBtn:SetData({ id = id, strName = strName, strZone = strZone, strHandler = strHandler })
end

function ChallengeIgnore:Refresh()
	local wndFound = self.wndMain:FindChild("FoundList")
	local wndIgnored = self.wndMain:FindChild("IgnoredList")
	wndFound:DestroyChildren()
	wndIgnored:DestroyChildren()

	-- Top list: search results if there is a search, otherwise this session's challenges.
	local strSearch = self.wndMain:FindChild("SearchBox"):GetText():lower()
	local nFound = 0
	if strSearch ~= "" then
		self.wndMain:FindChild("FoundLabel"):SetText("Matching challenges")
		local arMatches = {}
		for _, clg in pairs(ChallengesLib.GetActiveChallengeList() or {}) do
			local strName, strZone = Describe(clg)
			if strName:lower():find(strSearch, 1, true) or strZone:lower():find(strSearch, 1, true) then
				table.insert(arMatches, { id = clg:GetId(), strName = strName, strZone = strZone })
			end
		end
		table.sort(arMatches, function(a, b) return a.strName < b.strName end)
		for _, t in ipairs(arMatches) do
			if not self:IsIgnored(t.id) then
				self:AddRow(wndFound, t.id, t.strName, t.strZone, "Ignore", "ignore")
				nFound = nFound + 1
			end
		end
	else
		self.wndMain:FindChild("FoundLabel"):SetText("Started this session")
		for _, t in ipairs(self.tRecent) do
			if not self:IsIgnored(t.id) then
				self:AddRow(wndFound, t.id, t.strName, t.strZone, "Ignore", "ignore")
				nFound = nFound + 1
			end
		end
	end
	wndFound:ArrangeChildrenVert(0)
	self.wndMain:FindChild("FoundEmpty"):Show(nFound == 0)

	local arIgnored = {}
	for id, t in pairs(self.tIgnored) do
		table.insert(arIgnored, { id = id, strName = t.strName, strZone = t.strZone })
	end
	table.sort(arIgnored, function(a, b) return a.strName < b.strName end)
	for _, t in ipairs(arIgnored) do
		self:AddRow(wndIgnored, t.id, t.strName, t.strZone, "Remove", "unignore")
	end
	wndIgnored:ArrangeChildrenVert(0)
	self.wndMain:FindChild("IgnoredEmpty"):Show(#arIgnored == 0)
end

function ChallengeIgnore:OnRowBtn(wndHandler, wndControl)
	local t = wndHandler:GetData()
	if not t then return end
	if t.strHandler == "ignore" then
		self:Ignore(t.id, t.strName, t.strZone)
	else
		self:Unignore(t.id)
	end
end

function ChallengeIgnore:OnSearchChanged()
	self:Refresh()
end

function ChallengeIgnore:OnOptionToggle(wndHandler, wndControl)
	local strName = wndHandler:GetName()
	local bChecked = wndHandler:IsChecked()
	if strName == "AbandonBtn" then
		self.tSettings.bAbandon = bChecked
	elseif strName == "HideBtn" then
		self.tSettings.bHide = bChecked
	elseif strName == "NotifyBtn" then
		self.tSettings.bNotify = bChecked
	end
end

function ChallengeIgnore:OnCloseBtn()
	self.wndMain:Close()
end

function ChallengeIgnore:OnWindowClosed()
	if self.wndMain and self.wndMain:IsValid() then
		local nL, nT = self.wndMain:GetAnchorOffsets()
		self.tSettings.tPos = { nLeft = nL, nTop = nT }
	end
end

-----------------------------------------------------------------------------------------------
-- Save / restore (account wide: challenge ids are the same on every character)
-----------------------------------------------------------------------------------------------
function ChallengeIgnore:OnSave(eType)
	if eType ~= GameLib.CodeEnumAddonSaveLevel.Account then return end
	return { nVersion = knSaveVersion, tIgnored = self.tIgnored, tSettings = self.tSettings }
end

function ChallengeIgnore:OnRestore(eType, tData)
	if eType ~= GameLib.CodeEnumAddonSaveLevel.Account or type(tData) ~= "table" then return end
	if type(tData.tIgnored) == "table" then
		for id, t in pairs(tData.tIgnored) do
			if type(id) == "number" and type(t) == "table" then
				self.tIgnored[id] = { strName = t.strName or ("Challenge " .. id), strZone = t.strZone or "" }
			end
		end
	end
	if type(tData.tSettings) == "table" then
		for k, v in pairs(tData.tSettings) do self.tSettings[k] = v end
		self.tSettings.tLoc = nil -- 1.0 saved the whole rect, which held the old, too-small size
	end
end

local ChallengeIgnoreInst = ChallengeIgnore:new()
ChallengeIgnoreInst:Init()
