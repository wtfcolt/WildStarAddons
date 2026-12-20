-----------------------------------------------------------------------------------------------
-- Virag's Auto Circuit, rewritten for the API 16 crafting system.
--
-- The original addon drove the old microchip circuit boards, which the client no longer has.
-- Circuit crafting is now deterministic: a power core, one property per socket with a charge
-- level, and an AP/SP split. So this version records the craft you make with the normal
-- crafting window and repeats it, alone or from a saved queue.
-----------------------------------------------------------------------------------------------

require "Window"
require "CraftingLib"

local ViragsAutoCircuit = {}

local knSaveVersion = 2
local kfStartTimeout = 5      -- seconds to wait for a started craft to show up
local kfCompleteTimeout = 20  -- seconds to wait for a completed craft to be confirmed
local kfBetweenCrafts = 1.0   -- pause between crafts

-- runner states
local ksIdle, ksWaitStart, ksWaitComplete, ksPause = "idle", "start", "complete", "pause"

-----------------------------------------------------------------------------------------------
-- Initialization
-----------------------------------------------------------------------------------------------
function ViragsAutoCircuit:new(o)
	o = o or {}
	setmetatable(o, self)
	self.__index = self
	o.tRecorded = nil   -- { idSchematic, strName, bIsUniversal, idPowerCore, nApSpSplitDelta, arStats }
	o.tQueue = {}       -- { { tCraft = <recorded>, nCount = n } }
	o.nCount = 1
	o.bAutoShow = true
	o.tRun = nil
	o.strState = ksIdle
	return o
end

function ViragsAutoCircuit:Init()
	Apollo.RegisterAddon(self, true, "Auto Circuit", {})
end

function ViragsAutoCircuit:OnLoad()
	self.xmlDoc = XmlDoc.CreateFromFile("ViragsAutoCircuit.xml")
	self.xmlDoc:RegisterCallback("OnDocLoaded", self)
end

function ViragsAutoCircuit:OnDocLoaded()
	if not self.xmlDoc or not self.xmlDoc:IsLoaded() then return end
	self.wndMain = Apollo.LoadForm(self.xmlDoc, "AutoCircuitForm", nil, self)
	if not self.wndMain then
		Apollo.AddAddonErrorText(self, "Could not load the Auto Circuit window.")
		return
	end
	self.wndMain:Show(false, true)
	self.wndMain:FindChild("CountBox"):SetText(tostring(self.nCount))
	self.wndMain:FindChild("AutoShowBtn"):SetCheck(self.bAutoShow)

	Apollo.RegisterSlashCommand("vac", "OnSlashCommand", self)
	Apollo.RegisterEventHandler("GenericEvent_StartCircuitCraft", "OnStartCircuitCraft", self)
	Apollo.RegisterEventHandler("CraftingUpdateCurrent", "OnCraftingUpdateCurrent", self)
	Apollo.RegisterEventHandler("CraftingSchematicComplete", "OnCraftingSchematicComplete", self)
	Apollo.RegisterEventHandler("CraftingInterrupted", "OnCraftingInterrupted", self)
	Apollo.RegisterEventHandler("CraftingStationClose", "OnCraftingStationClose", self)
	Apollo.RegisterEventHandler("UpdateInventory", "OnUpdateInventory", self)

	self.timerStep = ApolloTimer.Create(kfBetweenCrafts, false, "OnStepTimer", self)
	self.timerStep:Stop()
	self.timerWatchdog = ApolloTimer.Create(kfCompleteTimeout, false, "OnWatchdog", self)
	self.timerWatchdog:Stop()

	self:HookCrafting()
	self:Redraw()
end

function ViragsAutoCircuit:OnConfigure()
	self:Toggle(true)
end

function ViragsAutoCircuit:OnSlashCommand(strCmd, strArg)
	strArg = string.lower(strArg or "")
	if strArg == "stop" then
		self:Stop("Stopped.")
	else
		self:Toggle()
	end
end

-----------------------------------------------------------------------------------------------
-- Saved data (ids only: item objects cannot be saved)
-----------------------------------------------------------------------------------------------
function ViragsAutoCircuit:OnSave(eType)
	if eType ~= GameLib.CodeEnumAddonSaveLevel.Character then return end
	return {
		nVersion = knSaveVersion,
		tRecorded = self.tRecorded,
		tQueue = self.tQueue,
		nCount = self.nCount,
		bAutoShow = self.bAutoShow,
	}
end

function ViragsAutoCircuit:OnRestore(eType, tData)
	if eType ~= GameLib.CodeEnumAddonSaveLevel.Character or type(tData) ~= "table" then return end
	if tData.nVersion ~= knSaveVersion then return end -- settings from the old microchip version don't apply
	self.tRecorded = tData.tRecorded
	self.tQueue = tData.tQueue or {}
	self.nCount = tonumber(tData.nCount) or 1
	if tData.bAutoShow ~= nil then self.bAutoShow = tData.bAutoShow end
	if self.wndMain then -- restore can arrive after the window was built
		self.wndMain:FindChild("CountBox"):SetText(tostring(self.nCount))
		self.wndMain:FindChild("AutoShowBtn"):SetCheck(self.bAutoShow)
		self:Redraw()
	end
end

-----------------------------------------------------------------------------------------------
-- Recording: wrap Carbine's Craft button so the craft you make by hand becomes the recording
-----------------------------------------------------------------------------------------------
function ViragsAutoCircuit:HookCrafting()
	local addonCrafting = Apollo.GetAddon("Crafting")
	if not addonCrafting or addonCrafting.bAutoCircuitHooked or type(addonCrafting.OnCraftBtnClicked) ~= "function" then
		return
	end
	local fnOriginal = addonCrafting.OnCraftBtnClicked
	local vac = self
	addonCrafting.OnCraftBtnClicked = function(luaCrafting, ...)
		vac:Record(luaCrafting)
		return fnOriginal(luaCrafting, ...)
	end
	addonCrafting.bAutoCircuitHooked = true
end

function ViragsAutoCircuit:Record(luaCrafting)
	if self.strState ~= ksIdle then return end -- our own crafts don't go through the button
	local tSchematic = luaCrafting.tSchematicInfo
	local tSocketInfo = luaCrafting.tSocketInfo
	if not tSchematic or not tSocketInfo then return end

	local tRecorded = {
		idSchematic = tSchematic.nSchematicId,
		strName = tSchematic.strName or (tSchematic.itemOutput and tSchematic.itemOutput:GetName()) or tostring(tSchematic.nSchematicId),
		bIsUniversal = tSchematic.bIsUniversal and true or false,
		idPowerCore = (not tSchematic.bIsUniversal and tSocketInfo.itemPowerCore) and tSocketInfo.itemPowerCore:GetItemId() or nil,
		nApSpSplitDelta = tSocketInfo.nApSpSplitDelta or 0,
		arStats = {},
	}
	for idx, tStat in pairs(tSocketInfo.arStats or {}) do
		tRecorded.arStats[idx] = { eProperty = tStat.eProperty, eCraftingGroup = tStat.eCraftingGroup, nChargeDelta = tStat.nChargeDelta or 0 }
	end
	self.tRecorded = tRecorded
	self:Redraw()
end

-----------------------------------------------------------------------------------------------
-- Window
-----------------------------------------------------------------------------------------------
function ViragsAutoCircuit:Toggle(bShow)
	if not self.wndMain then return end
	if bShow == nil then bShow = not self.wndMain:IsShown() end
	self.wndMain:Show(bShow)
	if bShow then
		self.wndMain:ToFront()
		self:Redraw()
	end
end

function ViragsAutoCircuit:OnStartCircuitCraft(idSchematic)
	self:HookCrafting() -- in case Crafting loaded after us
	if self.bAutoShow and self.strState == ksIdle then
		self:Toggle(true)
	end
end

function ViragsAutoCircuit:OnUpdateInventory()
	if self.wndMain and self.wndMain:IsShown() and self.strState == ksIdle then
		self:RedrawMaterials()
	end
end

function ViragsAutoCircuit:OnCloseBtn()
	self.wndMain:Show(false)
end

function ViragsAutoCircuit:OnCountChanged(wndHandler, wndControl, strText)
	local n = tonumber(strText)
	if n and n >= 1 then
		self.nCount = math.floor(n)
		self:RedrawMaterials()
	end
end

function ViragsAutoCircuit:OnAutoShowToggle(wndHandler, wndControl)
	self.bAutoShow = wndHandler:IsChecked()
end

function ViragsAutoCircuit:OnCraftBtn()
	if not self.tRecorded then
		self:Print("Make one craft with the crafting window first; Auto Circuit records it.")
		return
	end
	self:Start({ { tCraft = self.tRecorded, nRemaining = self.nCount } })
end

function ViragsAutoCircuit:OnAddToQueueBtn()
	if not self.tRecorded then
		self:Print("Nothing recorded yet.")
		return
	end
	table.insert(self.tQueue, { tCraft = self.tRecorded, nCount = self.nCount })
	self:Redraw()
end

function ViragsAutoCircuit:OnRunQueueBtn()
	if #self.tQueue == 0 then
		self:Print("The queue is empty.")
		return
	end
	local arJobs = {}
	for idx, tEntry in ipairs(self.tQueue) do
		arJobs[idx] = { tCraft = tEntry.tCraft, nRemaining = tEntry.nCount, nQueueIdx = idx }
	end
	self:Start(arJobs)
end

function ViragsAutoCircuit:OnClearQueueBtn()
	if self.strState ~= ksIdle and self.tRun and self.tRun.bFromQueue then return end
	self.tQueue = {}
	self:Redraw()
end

function ViragsAutoCircuit:OnStopBtn()
	self:Stop("Stopped.")
end

function ViragsAutoCircuit:DescribeCraft(tCraft)
	local arParts = {}
	if tCraft.idPowerCore then
		local itemCore = Item.GetDataFromId(tCraft.idPowerCore)
		table.insert(arParts, "Core: " .. (itemCore and itemCore:GetName() or tostring(tCraft.idPowerCore)))
	end
	for idx = 1, #tCraft.arStats do
		local tStat = tCraft.arStats[idx]
		local strName = tStat.eProperty and Item.GetPropertyName(tStat.eProperty) or "?"
		local strCharge = (tStat.nChargeDelta or 0) ~= 0 and string.format(" (%+d)", tStat.nChargeDelta) or ""
		table.insert(arParts, strName .. strCharge)
	end
	if (tCraft.nApSpSplitDelta or 0) ~= 0 then
		table.insert(arParts, "AP/SP split " .. tCraft.nApSpSplitDelta)
	end
	return table.concat(arParts, ", ")
end

function ViragsAutoCircuit:Redraw()
	if not self.wndMain then return end
	local bIdle = self.strState == ksIdle

	local strRecorded = "Nothing recorded yet. Make one craft with the crafting window and it is recorded here."
	if self.tRecorded then
		strRecorded = self.tRecorded.strName .. "\n" .. self:DescribeCraft(self.tRecorded)
	end
	self.wndMain:FindChild("RecordedText"):SetText(strRecorded)

	local arLines = {}
	for idx, tEntry in ipairs(self.tQueue) do
		local strDone = ""
		if self.tRun and self.tRun.bFromQueue then
			for _, tJob in ipairs(self.tRun.arJobs) do
				if tJob.nQueueIdx == idx then
					strDone = string.format("  [%d left]", tJob.nRemaining)
				end
			end
		end
		table.insert(arLines, string.format("%d. %dx %s%s", idx, tEntry.nCount, tEntry.tCraft.strName, strDone))
	end
	self.wndMain:FindChild("QueueText"):SetText(#arLines > 0 and table.concat(arLines, "\n") or "Queue is empty.")

	self.wndMain:FindChild("CraftBtn"):Enable(bIdle and self.tRecorded ~= nil)
	self.wndMain:FindChild("AddToQueueBtn"):Enable(bIdle and self.tRecorded ~= nil)
	self.wndMain:FindChild("RunQueueBtn"):Enable(bIdle and #self.tQueue > 0)
	self.wndMain:FindChild("ClearQueueBtn"):Enable(bIdle and #self.tQueue > 0)
	self.wndMain:FindChild("StopBtn"):Enable(not bIdle)

	self:RedrawMaterials()
end

function ViragsAutoCircuit:RedrawMaterials()
	if not self.wndMain then return end
	local wndText = self.wndMain:FindChild("MaterialsText")
	if not self.tRecorded then
		wndText:SetText("")
		return
	end
	local tInfo = CraftingLib.GetSchematicInfo(self.tRecorded.idSchematic)
	if not tInfo then
		wndText:SetText("Schematic not available.")
		return
	end
	local arLines = { string.format("Needed for %d:", self.nCount) }
	for _, tMat in pairs(tInfo.arMaterials or {}) do
		local strName = tMat.itemMaterial and tMat.itemMaterial:GetName() or "?"
		table.insert(arLines, string.format("%s  %d / %d", strName, tMat.nOwned or 0, (tMat.nNeeded or 0) * self.nCount))
	end
	if self.tRecorded.idPowerCore then
		local nCores, strCore = self:CountPowerCores(self.tRecorded)
		table.insert(arLines, string.format("%s  %d / %d", strCore, nCores, self.nCount))
	end
	wndText:SetText(table.concat(arLines, "\n"))
end

function ViragsAutoCircuit:SetStatus(strText)
	if self.wndMain then
		self.wndMain:FindChild("StatusText"):SetText(strText or "")
	end
end

function ViragsAutoCircuit:Print(strText)
	ChatSystemLib.PostOnChannel(ChatSystemLib.ChatChannel_System, strText, "Auto Circuit")
	self:SetStatus(strText)
end

-----------------------------------------------------------------------------------------------
-- Helpers
-----------------------------------------------------------------------------------------------
function ViragsAutoCircuit:FindPowerCore(tCraft)
	for _, itemCore in pairs(CraftingLib.GetAvailablePowerCores(tCraft.idSchematic) or {}) do
		if itemCore:GetItemId() == tCraft.idPowerCore and itemCore:GetStackCount() > 0 then
			return itemCore
		end
	end
	return nil
end

function ViragsAutoCircuit:CountPowerCores(tCraft)
	local nCount = 0
	local itemCore = Item.GetDataFromId(tCraft.idPowerCore)
	for _, itemAvailable in pairs(CraftingLib.GetAvailablePowerCores(tCraft.idSchematic) or {}) do
		if itemAvailable:GetItemId() == tCraft.idPowerCore then
			nCount = nCount + itemAvailable:GetStackCount()
		end
	end
	return nCount, itemCore and itemCore:GetName() or "Power core"
end

-- Returns nil if one more craft can be started, otherwise the reason it can't.
function ViragsAutoCircuit:CheckCanCraft(tCraft)
	local tInfo = CraftingLib.GetSchematicInfo(tCraft.idSchematic)
	if not tInfo then
		return "the schematic is not available"
	end
	if not tInfo.bIsKnown and not tInfo.bIsOneUse then
		return "you don't know " .. tCraft.strName
	end
	if not CraftingLib.IsAtCraftingStation() and not (tInfo.bIsUniversal and CraftingLib.IsAtMasterCraftsman()) then
		return "you are not at a crafting station"
	end
	for _, tMat in pairs(tInfo.arMaterials or {}) do
		if (tMat.nOwned or 0) < (tMat.nNeeded or 0) then
			return "out of " .. (tMat.itemMaterial and tMat.itemMaterial:GetName() or "materials")
		end
	end
	if tCraft.idPowerCore and not self:FindPowerCore(tCraft) then
		local _, strCore = self:CountPowerCores(tCraft)
		return "out of " .. strCore
	end
	if tInfo.monMaxCraftingCost and GameLib.GetPlayerCurrency():GetAmount() < tInfo.monMaxCraftingCost:GetAmount() then
		return "not enough money"
	end
	if GameLib.GetEmptyInventorySlots() < 1 then
		return "your bags are full"
	end
	return nil
end

-----------------------------------------------------------------------------------------------
-- Runner
-----------------------------------------------------------------------------------------------
function ViragsAutoCircuit:Start(arJobs)
	if self.strState ~= ksIdle then return end
	local tCurrent = CraftingLib.GetCurrentCraft()
	if tCurrent and tCurrent.nSchematicId and tCurrent.nSchematicId ~= 0 then
		self:Print("Finish or cancel the craft in progress first.")
		return
	end
	self.tRun = { arJobs = arJobs, nJob = 1, nMade = 0, nFailed = 0, bFromQueue = arJobs[1].nQueueIdx ~= nil }
	self.strState = ksPause
	self:Redraw()
	self:StartNextCraft()
end

function ViragsAutoCircuit:CurrentJob()
	local tRun = self.tRun
	if not tRun then return nil end
	while tRun.arJobs[tRun.nJob] and tRun.arJobs[tRun.nJob].nRemaining <= 0 do
		tRun.nJob = tRun.nJob + 1
	end
	return tRun.arJobs[tRun.nJob]
end

function ViragsAutoCircuit:StartNextCraft()
	if self.strState ~= ksPause then return end
	local tJob = self:CurrentJob()
	if not tJob then
		self:Finish()
		return
	end
	local strProblem = self:CheckCanCraft(tJob.tCraft)
	if strProblem then
		self:Stop("Stopped: " .. strProblem .. ".")
		return
	end
	self.strState = ksWaitStart
	self:SetStatus(string.format("Crafting %s (%d left)...", tJob.tCraft.strName, tJob.nRemaining))
	self.timerWatchdog:Set(kfStartTimeout, false)
	self.timerWatchdog:Start()
	CraftingLib.CraftItem(tJob.tCraft.idSchematic)
end

function ViragsAutoCircuit:BuildSocketInfo(tCraft, tCurrent)
	local tSocketInfo = {
		nApSpSplitDelta = tCraft.nApSpSplitDelta or 0,
		itemPowerCore = nil,
		arStats = {},
	}
	if tCraft.bIsUniversal then
		tSocketInfo.itemPowerCore = tCurrent.itemPowerCore
	else
		tSocketInfo.itemPowerCore = self:FindPowerCore(tCraft)
	end
	for idx, tStat in pairs(tCraft.arStats) do
		tSocketInfo.arStats[idx] = { eProperty = tStat.eProperty, eCraftingGroup = tStat.eCraftingGroup, nChargeDelta = tStat.nChargeDelta }
	end
	return tSocketInfo
end

function ViragsAutoCircuit:OnCraftingUpdateCurrent()
	if self.strState ~= ksWaitStart then return end
	local tJob = self:CurrentJob()
	local tCurrent = CraftingLib.GetCurrentCraft()
	if not tJob or not tCurrent or tCurrent.nSchematicId ~= tJob.tCraft.idSchematic then
		return -- not ours (yet); the watchdog stops us if it never shows up
	end
	self.timerWatchdog:Stop()

	local tSocketInfo = self:BuildSocketInfo(tJob.tCraft, tCurrent)
	if not tJob.tCraft.bIsUniversal and not tSocketInfo.itemPowerCore then
		self:Stop("Stopped: out of power cores.")
		return
	end
	local tCheck = CraftingLib.GetCurrentCraft(tSocketInfo)
	if not tCheck or not tCheck.arStats or #tCheck.arStats ~= #tJob.tCraft.arStats then
		self:Stop("Stopped: the schematic's sockets changed; record the craft again.")
		return
	end
	if not tCheck.tResult or not tCheck.tResult.bIsValidCraft then
		self:Stop("Stopped: the recorded settings are not a valid craft any more; record it again.")
		return
	end

	self.strState = ksWaitComplete
	self.timerWatchdog:Set(kfCompleteTimeout, false)
	self.timerWatchdog:Start()
	CraftingLib.CompleteCraft(tSocketInfo)
end

function ViragsAutoCircuit:OnCraftingSchematicComplete(idSchematic, bPass, nEarnedXP, arMaterialReturnedIds, idSchematicCrafted, idItemCrafted)
	if self.strState ~= ksWaitComplete then return end
	self.timerWatchdog:Stop()
	local tJob = self:CurrentJob()
	if tJob then
		tJob.nRemaining = tJob.nRemaining - 1
	end
	if bPass then
		self.tRun.nMade = self.tRun.nMade + 1
	else
		self.tRun.nFailed = self.tRun.nFailed + 1
	end
	self.strState = ksPause
	self:Redraw()
	self.timerStep:Set(kfBetweenCrafts, false)
	self.timerStep:Start()
end

function ViragsAutoCircuit:OnStepTimer()
	self:StartNextCraft()
end

function ViragsAutoCircuit:OnWatchdog()
	if self.strState == ksWaitStart then
		-- the update event may have fired before we were ready; check directly once
		local tJob = self:CurrentJob()
		local tCurrent = CraftingLib.GetCurrentCraft()
		if tJob and tCurrent and tCurrent.nSchematicId == tJob.tCraft.idSchematic then
			self:OnCraftingUpdateCurrent()
			return
		end
		self:Stop("Stopped: the craft did not start.")
	elseif self.strState == ksWaitComplete then
		self:Stop("Stopped: no result came back for the last craft.")
	end
end

function ViragsAutoCircuit:OnCraftingInterrupted()
	if self.strState ~= ksIdle then
		self:Stop("Stopped: crafting was interrupted.")
	end
end

function ViragsAutoCircuit:OnCraftingStationClose()
	if self.strState ~= ksIdle then
		self:Stop("Stopped: you left the crafting station.")
	end
end

function ViragsAutoCircuit:Summary()
	if not self.tRun then return "" end
	local str = string.format("%d crafted", self.tRun.nMade)
	if self.tRun.nFailed > 0 then
		str = str .. string.format(", %d failed", self.tRun.nFailed)
	end
	return str
end

function ViragsAutoCircuit:Finish()
	local strDone = "Done: " .. self:Summary() .. "."
	if self.tRun and self.tRun.bFromQueue then
		self.tQueue = {}
	end
	self.strState = ksIdle
	self.tRun = nil
	self:Print(strDone)
	self:Redraw()
end

function ViragsAutoCircuit:Stop(strReason)
	if self.strState == ksIdle then return end
	self.timerStep:Stop()
	self.timerWatchdog:Stop()
	local strSummary = self:Summary()
	if self.tRun and self.tRun.bFromQueue then
		-- keep what is left of the queue
		for _, tJob in ipairs(self.tRun.arJobs) do
			if self.tQueue[tJob.nQueueIdx] then
				self.tQueue[tJob.nQueueIdx].nCount = tJob.nRemaining
			end
		end
		for idx = #self.tQueue, 1, -1 do
			if self.tQueue[idx].nCount <= 0 then
				table.remove(self.tQueue, idx)
			end
		end
	end
	self.strState = ksIdle
	self.tRun = nil
	self:Print(strReason .. (strSummary ~= "" and (" (" .. strSummary .. ")") or ""))
	self:Redraw()
end

-----------------------------------------------------------------------------------------------
-- Instance
-----------------------------------------------------------------------------------------------
local ViragsAutoCircuitInst = ViragsAutoCircuit:new()
ViragsAutoCircuitInst:Init()
