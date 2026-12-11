--!strict
-- Storage Pod: see every specimen you own, swap the active one, release one.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Genes = require(Shared:WaitForChild("Config"):WaitForChild("Genes"))
local Mutations = require(Shared:WaitForChild("Config"):WaitForChild("Mutations"))
local StatCalc = require(Shared:WaitForChild("StatCalc"))
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local DataController = require(script.Parent:WaitForChild("DataController"))
local ToastController = require(script.Parent:WaitForChild("ToastController"))

local StorageController = {}
local PANEL_NAME = "Storage"

local gui: ScreenGui
local countLabel: TextLabel
local list: ScrollingFrame
local setActiveRemote: RemoteFunction
local releaseRemote: RemoteFunction
local busy = false

local function geneNames(ids: { string }): string
	local names = {}
	for _, id in ids do
		local gene = Genes[id]
		table.insert(names, if gene then gene.Name else id)
	end
	return table.concat(names, " + ")
end

local function smallButton(parent: Instance, text: string, color: Color3, x: number): TextButton
	local b = UIUtil.new("TextButton", {
		Text = text,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 16,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = color,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, x, 0.5, 0),
		Size = UDim2.fromOffset(110, 38),
		Parent = parent,
	})
	UIUtil.corner(b, 8)
	return b
end

local function act(remote: RemoteFunction, creatureId: string)
	if busy then
		return
	end
	busy = true
	local ok, message = remote:InvokeServer(creatureId)
	busy = false
	ToastController:Show(if type(message) == "string" then message else "Something went wrong.", if ok then "success" else "error")
end

local function render()
	if not gui.Enabled then
		return
	end
	local data = DataController:Get()
	for _, child in list:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	if not data then
		return
	end
	countLabel.Text = string.format("%d / %d specimens stored  ·  upgrade your lab for more room", #data.Creatures, data.StorageCapacity)
	for i, creature in data.Creatures do
		local isActive = creature.Id == data.ActiveCreatureId
		local stats = StatCalc.Calculate(creature.Genes, creature.MutationId)
		local row = UIUtil.new("Frame", {
			Name = "Creature_" .. i,
			BackgroundColor3 = UIUtil.Colors.Card,
			Size = UDim2.new(1, -10, 0, 84),
			LayoutOrder = if isActive then 0 else i,
			Parent = list,
		})
		UIUtil.corner(row, 10)
		if isActive then
			UIUtil.new("UIStroke", { Color = UIUtil.Colors.Good, Thickness = 2, Parent = row })
		end
		local swatch = UIUtil.new("Frame", {
			BackgroundColor3 = StatCalc.BlendColor(creature.Genes),
			Position = UDim2.fromOffset(12, 12),
			Size = UDim2.fromOffset(60, 60),
			Parent = row,
		})
		UIUtil.corner(swatch, 8)
		local mutation = if creature.MutationId then Mutations[creature.MutationId] else nil
		local mutationText = if mutation then string.format("  <font color='#%s'>★ %s</font>", mutation.Color:ToHex(), mutation.Name) else ""
		UIUtil.label({
			Text = tostring(creature.Name) .. mutationText .. (if isActive then "   <font color='#5fdc73'>ACTIVE</font>" else ""),
			RichText = true,
			Font = Enum.Font.BuilderSansBold,
			TextSize = 19,
			Position = UDim2.fromOffset(86, 8),
			Size = UDim2.new(1, -330, 0, 24),
			Parent = row,
		})
		UIUtil.label({
			Text = geneNames(creature.Genes),
			TextColor3 = UIUtil.Colors.Accent,
			TextSize = 15,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Position = UDim2.fromOffset(86, 32),
			Size = UDim2.new(1, -330, 0, 20),
			Parent = row,
		})
		UIUtil.label({
			Text = string.format("%d HP  ·  %g SPD  ·  %g DMG  ·  %g AS  ·  Record %d-%d",
				stats.HP, stats.Speed, stats.Damage, stats.AttackSpeed, creature.Wins or 0, creature.Losses or 0),
			TextColor3 = UIUtil.Colors.Subtle,
			TextSize = 14,
			Position = UDim2.fromOffset(86, 54),
			Size = UDim2.new(1, -330, 0, 20),
			Parent = row,
		})
		local release = smallButton(row, "Release", UIUtil.Colors.Bad, -12)
		release.Name = "ReleaseButton"
		release.Activated:Connect(function()
			if ToastController:Confirm("Release " .. tostring(creature.Name) .. "?\nThis can't be undone.") then
				act(releaseRemote, creature.Id)
			end
		end)
		if not isActive then
			local activate = smallButton(row, "Make Active", UIUtil.Colors.Accent, -132)
			activate.Name = "ActivateButton"
			activate.Activated:Connect(function()
				act(setActiveRemote, creature.Id)
			end)
		end
	end
	if #data.Creatures == 0 then
		local empty = UIUtil.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 60), Parent = list })
		UIUtil.label({
			Text = "No specimens yet. Splice one at the Splice Table!",
			TextColor3 = UIUtil.Colors.Subtle,
			TextXAlignment = Enum.TextXAlignment.Center,
			Size = UDim2.fromScale(1, 1),
			Parent = empty,
		})
	end
end

function StorageController:Init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	setActiveRemote = remotes:WaitForChild(RemoteNames.Functions.SetActiveCreature) :: RemoteFunction
	releaseRemote = remotes:WaitForChild(RemoteNames.Functions.ReleaseCreature) :: RemoteFunction

	gui = UIUtil.screenGui("StorageGui", 10)
	gui.Enabled = false
	local panel, close = UIUtil.panel(gui, "STORAGE POD", UDim2.fromOffset(760, 460))
	close.Activated:Connect(function()
		StorageController:Close()
	end)
	countLabel = UIUtil.label({
		Name = "Count",
		Text = "",
		TextColor3 = UIUtil.Colors.Subtle,
		Position = UDim2.fromOffset(20, 44),
		Size = UDim2.new(1, -40, 0, 20),
		Parent = panel,
	})
	list = UIUtil.new("ScrollingFrame", {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(20, 72),
		Size = UDim2.new(1, -40, 1, -90),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 6,
		Parent = panel,
	})
	UIUtil.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8), Parent = list })

	DataController.Changed:Connect(render)
	UIUtil.PanelOpened:Connect(function(name: string)
		if name ~= PANEL_NAME then
			StorageController:Close()
		end
	end)
end

function StorageController:Start() end

function StorageController:Open()
	UIUtil.announcePanelOpened(PANEL_NAME)
	gui.Enabled = true
	render()
end

function StorageController:Close()
	gui.Enabled = false
end

return StorageController
