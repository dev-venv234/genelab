--!strict
-- Splice Table UI: pick 2..N genes into slots (N = your lab level's splice slots), see a live
-- stat + ability preview, press SPLICE. The client only ASKS; the server decides.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Genes = require(Config:WaitForChild("Genes"))
local Balance = require(Config:WaitForChild("Balance"))
local LabUpgrades = require(Config:WaitForChild("LabUpgrades"))
local StatCalc = require(Shared:WaitForChild("StatCalc"))
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local DataController = require(script.Parent:WaitForChild("DataController"))
local ToastController = require(script.Parent:WaitForChild("ToastController"))

local SpliceController = {}
local PANEL_NAME = "Splice"
local MIN_GENES = Balance.Lab.MinGenesPerSplice
local SLOT_AREA_WIDTH = 400

local gui: ScreenGui
local panel: Frame
local grid: ScrollingFrame
local slotButtons: { TextButton } = {}
local previewRows: { [string]: TextLabel } = {}
local abilitiesLabel: TextLabel
local spliceButton: TextButton
local spliceRemote: RemoteFunction

local slotCount = 0
local slots: { [number]: string } = {}
local pending = false

local function currentSlotCount(): number
	local data = DataController:Get()
	return LabUpgrades.Get(if data then data.LabLevel else 1).SpliceSlots
end

-- Slotted genes in order, gaps removed.
local function slotGenes(): { string }
	local list = {}
	for i = 1, slotCount do
		if slots[i] then
			table.insert(list, slots[i])
		end
	end
	return list
end

local function available(geneId: string): number
	local used = 0
	for i = 1, slotCount do
		if slots[i] == geneId then
			used += 1
		end
	end
	return DataController:GeneCount(geneId) - used
end

local render: () -> ()

local function addGene(geneId: string)
	if pending or available(geneId) <= 0 then
		return
	end
	for i = 1, slotCount do
		if not slots[i] then
			slots[i] = geneId
			render()
			return
		end
	end
end

local function sortedGenes(): { any }
	local list = {}
	for _, gene in Genes do
		table.insert(list, gene)
	end
	table.sort(list, function(a, b)
		return a.Order < b.Order
	end)
	return list
end

-- (Re)build the slot buttons when the lab level changes the slot count.
local function buildSlots()
	local count = currentSlotCount()
	if count == slotCount and #slotButtons == count then
		return
	end
	for _, b in slotButtons do
		b:Destroy()
	end
	table.clear(slotButtons)
	for i = count + 1, 4 do
		slots[i] = nil
	end
	slotCount = count
	local gap = 10
	local width = (SLOT_AREA_WIDTH - (count - 1) * gap) / count
	for i = 1, count do
		local button = UIUtil.new("TextButton", {
			Name = "Slot" .. i,
			RichText = true,
			Font = Enum.Font.BuilderSansBold,
			TextSize = if count > 2 then 16 else 18,
			TextWrapped = true,
			TextColor3 = UIUtil.Colors.Text,
			BackgroundColor3 = UIUtil.Colors.Slot,
			Position = UDim2.fromOffset(20 + (i - 1) * (width + gap), 56),
			Size = UDim2.fromOffset(width, 90),
			Parent = panel,
		})
		UIUtil.corner(button, 10)
		UIUtil.new("UIStroke", { Color = UIUtil.Colors.Subtle, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = button })
		button.Activated:Connect(function()
			if not pending and slots[i] then
				slots[i] = nil
				render()
			end
		end)
		slotButtons[i] = button
	end
end

render = function()
	-- The Gene Editor's hologram helix takes the blended color of the slotted genes.
	local picked = slotGenes()
	game:GetService("Players").LocalPlayer:SetAttribute("HelixColor", if #picked > 0 then StatCalc.BlendColor(picked) else nil)
	if not gui.Enabled then
		return
	end
	buildSlots()
	-- Drop slotted genes the player no longer owns enough of.
	for i = slotCount, 1, -1 do
		local id = slots[i]
		if id and available(id) < 0 then
			slots[i] = nil
		end
	end

	for i, button in slotButtons do
		local id = slots[i]
		if id then
			local gene = Genes[id]
			button.BackgroundColor3 = gene.Color:Lerp(Color3.new(0, 0, 0), 0.35)
			button.Text = gene.Name .. "\n<font size='12'>click to remove</font>"
		else
			button.BackgroundColor3 = UIUtil.Colors.Slot
			button.Text = "Slot " .. i .. "\n<font size='12'>" .. (if i <= MIN_GENES then "empty" else "optional") .. "</font>"
		end
	end

	for _, child in grid:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	for _, gene in sortedGenes() do
		local card = UIUtil.geneCard(gene, available(gene.Id))
		card.Activated:Connect(function()
			addGene(gene.Id)
		end)
		card.Parent = grid
	end

	-- Live preview (same StatCalc the server uses)
	local chosen = slotGenes()
	local base = StatCalc.Base() :: any
	local result = StatCalc.Calculate(chosen) :: any
	for _, key in UIUtil.StatOrder do
		local row = previewRows[key]
		local before, after = base[key], result[key]
		local arrow, color = "", UIUtil.Colors.Text
		if after > before then
			arrow, color = "  ▲", UIUtil.Colors.Good
		elseif after < before then
			arrow, color = "  ▼", UIUtil.Colors.Bad
		end
		row.Text = UIUtil.formatNumber(before) .. "  →  " .. UIUtil.formatNumber(after) .. arrow
		row.TextColor3 = color
	end
	local abilityParts = {}
	for _, s in StatCalc.GetAbilities(chosen) do
		table.insert(abilityParts, string.format("[%s] %s", s.Key, s.Ability.Name))
	end
	abilitiesLabel.Text = "Abilities: " .. (if #abilityParts > 0 then table.concat(abilityParts, "   ") else "-")

	local ready = #chosen >= MIN_GENES and not pending
	spliceButton.AutoButtonColor = ready
	spliceButton.BackgroundColor3 = if ready then UIUtil.Colors.Good else UIUtil.Colors.Disabled
	spliceButton.TextTransparency = if ready then 0 else 0.4
	spliceButton.Text = if pending then "SPLICING..."
		elseif #chosen >= MIN_GENES then string.format("SPLICE  (%d genes)", #chosen)
		else string.format("SELECT AT LEAST %d GENES", MIN_GENES)
end

local function doSplice()
	if pending or #slotGenes() < MIN_GENES then
		return
	end
	pending = true -- blocks double-clicks, including while the confirm dialog is open
	render()

	local confirmReplace = false
	local data = DataController:Get()
	if data and data.ActiveCreature and #data.Creatures >= data.StorageCapacity then
		confirmReplace = ToastController:Confirm(string.format("Storage is full (%d/%d).\nRelease %s to make room?",
			#data.Creatures, data.StorageCapacity, tostring(data.ActiveCreature.Name)))
		if not confirmReplace then
			pending = false
			render()
			return
		end
	end

	local request = slotGenes()
	local ok, accepted, message = pcall(function()
		return spliceRemote:InvokeServer(request, confirmReplace)
	end)
	pending = false

	if ok and accepted == true then
		slots = {}
		ToastController:Show(if type(message) == "string" then message else "Splicing...", "success")
		SpliceController:Close()
	else
		ToastController:Show(if ok and type(message) == "string" then message else "Splice failed. Try again.", "error")
		render()
	end
end

function SpliceController:Init()
	spliceRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(RemoteNames.Functions.RequestSplice) :: RemoteFunction

	gui = UIUtil.screenGui("SpliceGui", 10)
	gui.Enabled = false
	local close
	panel, close = UIUtil.panel(gui, "SPLICE TABLE", UDim2.fromOffset(760, 500))
	close.Activated:Connect(function()
		SpliceController:Close()
	end)

	spliceButton = UIUtil.new("TextButton", {
		Name = "SpliceButton",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 22,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = UIUtil.Colors.Disabled,
		Position = UDim2.fromOffset(20, 156),
		Size = UDim2.fromOffset(SLOT_AREA_WIDTH, 50),
		Parent = panel,
	})
	UIUtil.corner(spliceButton, 10)
	spliceButton.Activated:Connect(function()
		task.spawn(doSplice)
	end)
	abilitiesLabel = UIUtil.label({
		Name = "Abilities",
		Text = "",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 15,
		TextColor3 = UIUtil.Colors.Accent,
		Position = UDim2.fromOffset(22, 212),
		Size = UDim2.fromOffset(SLOT_AREA_WIDTH, 20),
		Parent = panel,
	})

	local preview = UIUtil.new("Frame", {
		Name = "Preview",
		BackgroundColor3 = UIUtil.Colors.Card,
		Position = UDim2.fromOffset(440, 56),
		Size = UDim2.fromOffset(300, 176),
		Parent = panel,
	})
	UIUtil.corner(preview, 10)
	UIUtil.label({
		Name = "PreviewTitle",
		Text = "CREATURE PREVIEW   (base → result)",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 14,
		TextColor3 = UIUtil.Colors.Subtle,
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 20),
		Parent = preview,
	})
	for i, key in UIUtil.StatOrder do
		local y = 34 + (i - 1) * 27
		UIUtil.label({
			Name = key .. "Name",
			Text = UIUtil.StatLabels[key],
			Font = Enum.Font.BuilderSansBold,
			TextSize = 17,
			Position = UDim2.fromOffset(12, y),
			Size = UDim2.fromOffset(110, 22),
			Parent = preview,
		})
		previewRows[key] = UIUtil.label({
			Name = key .. "Value",
			Text = "",
			Font = Enum.Font.BuilderSansBold,
			TextSize = 17,
			TextXAlignment = Enum.TextXAlignment.Right,
			Position = UDim2.fromOffset(120, y),
			Size = UDim2.fromOffset(168, 22),
			Parent = preview,
		})
	end

	UIUtil.label({
		Name = "InventoryTitle",
		Text = "YOUR GENES   (click to add to the next open slot)",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 15,
		TextColor3 = UIUtil.Colors.Subtle,
		Position = UDim2.fromOffset(20, 244),
		Size = UDim2.new(1, -40, 0, 20),
		Parent = panel,
	})
	grid = UIUtil.new("ScrollingFrame", {
		Name = "Grid",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(20, 270),
		Size = UDim2.new(1, -40, 1, -288),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		Parent = panel,
	})
	UIUtil.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(228, 104),
		CellPadding = UDim2.fromOffset(10, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})

	DataController.Changed:Connect(render)
	UIUtil.PanelOpened:Connect(function(name: string)
		if name ~= PANEL_NAME then
			SpliceController:Close()
		end
	end)
end

function SpliceController:Start() end

function SpliceController:Open()
	UIUtil.announcePanelOpened(PANEL_NAME)
	gui.Enabled = true
	render()
end

function SpliceController:Close()
	gui.Enabled = false
end

return SpliceController
