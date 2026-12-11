--!strict
-- Gene Shelf: shows every gene you own and how many copies.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Genes = require(Shared:WaitForChild("Config"):WaitForChild("Genes"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local DataController = require(script.Parent:WaitForChild("DataController"))

local InventoryController = {}
local PANEL_NAME = "GeneInventory"

local gui: ScreenGui
local grid: ScrollingFrame
local totalLabel: TextLabel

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

local function render()
	if not gui.Enabled then
		return
	end
	for _, child in grid:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	local total = 0
	for _, gene in sortedGenes() do
		local count = DataController:GeneCount(gene.Id)
		total += count
		local card = UIUtil.geneCard(gene, count)
		card.Parent = grid
	end
	totalLabel.Text = string.format("%d genes in storage", total)
end

function InventoryController:Init()
	gui = UIUtil.screenGui("GeneInventoryGui", 10)
	gui.Enabled = false
	local panel, close = UIUtil.panel(gui, "GENE SHELF", UDim2.fromOffset(680, 300))
	close.Activated:Connect(function()
		InventoryController:Close()
	end)
	totalLabel = UIUtil.label({
		Name = "Total",
		Text = "",
		TextColor3 = UIUtil.Colors.Subtle,
		Position = UDim2.fromOffset(20, 44),
		Size = UDim2.new(1, -40, 0, 20),
		Parent = panel,
	})
	grid = UIUtil.new("ScrollingFrame", {
		Name = "Grid",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(20, 72),
		Size = UDim2.new(1, -40, 1, -90),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		Parent = panel,
	})
	UIUtil.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(200, 104),
		CellPadding = UDim2.fromOffset(10, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = grid,
	})

	DataController.Changed:Connect(render)
	UIUtil.PanelOpened:Connect(function(name: string)
		if name ~= PANEL_NAME then
			InventoryController:Close()
		end
	end)
end

function InventoryController:Start() end

function InventoryController:Open()
	UIUtil.announcePanelOpened(PANEL_NAME)
	gui.Enabled = true
	render()
end

function InventoryController:Close()
	gui.Enabled = false
end

return InventoryController
