--!strict
-- Upgrade Terminal: current lab level, next level's perks, cost, BUY.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LabUpgrades = require(Shared:WaitForChild("Config"):WaitForChild("LabUpgrades"))
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local DataController = require(script.Parent:WaitForChild("DataController"))
local ToastController = require(script.Parent:WaitForChild("ToastController"))

local UpgradeController = {}
local PANEL_NAME = "Upgrade"

local gui: ScreenGui
local levelLabel: TextLabel
local currentLabel: TextLabel
local nextLabel: TextLabel
local costLabel: TextLabel
local buyButton: TextButton
local buyRemote: RemoteFunction
local busy = false

local function perks(level: any): string
	return string.format("%d splice slots  ·  %ds incubation  ·  %d storage%s", level.SpliceSlots, level.IncubateSeconds, level.Storage,
		if level.MutationBonus > 0 then string.format("  ·  +%d%% mutation", math.floor(level.MutationBonus * 100 + 0.5)) else "")
end

local function render()
	if not gui.Enabled then
		return
	end
	local data = DataController:Get()
	if not data then
		return
	end
	local current = LabUpgrades.Get(data.LabLevel)
	levelLabel.Text = string.format("LAB LEVEL %d / %d", current.Level, LabUpgrades.MaxLevel)
	currentLabel.Text = "Now: " .. perks(current)
	if current.Level >= LabUpgrades.MaxLevel then
		nextLabel.Text = "Your lab is fully upgraded!"
		costLabel.Text = string.format("Biomass: %d", data.Biomass)
		buyButton.Text = "MAX LEVEL"
		buyButton.BackgroundColor3 = UIUtil.Colors.Disabled
		buyButton.AutoButtonColor = false
		return
	end
	local nextLevel = LabUpgrades.Get(current.Level + 1)
	nextLabel.Text = string.format("NEXT - Level %d unlocks: %s", nextLevel.Level, nextLevel.Unlocks)
	local affordable = data.Biomass >= nextLevel.Cost
	costLabel.Text = string.format("Cost: %d Biomass   (you have %d)", nextLevel.Cost, data.Biomass)
	costLabel.TextColor3 = if affordable then UIUtil.Colors.Good else UIUtil.Colors.Bad
	buyButton.Text = if busy then "BUYING..." else string.format("BUY  -  %d", nextLevel.Cost)
	buyButton.BackgroundColor3 = if affordable and not busy then UIUtil.Colors.Good else UIUtil.Colors.Disabled
	buyButton.AutoButtonColor = affordable and not busy
end

function UpgradeController:Init()
	buyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(RemoteNames.Functions.BuyLabUpgrade) :: RemoteFunction
	gui = UIUtil.screenGui("UpgradeGui", 10)
	gui.Enabled = false
	local panel, close = UIUtil.panel(gui, "UPGRADE TERMINAL", UDim2.fromOffset(560, 300))
	close.Activated:Connect(function()
		UpgradeController:Close()
	end)
	levelLabel = UIUtil.label({ Name = "Level", Text = "", Font = Enum.Font.BuilderSansBold, TextSize = 22, TextColor3 = UIUtil.Colors.Accent, Position = UDim2.fromOffset(20, 52), Size = UDim2.new(1, -40, 0, 28), Parent = panel })
	currentLabel = UIUtil.label({ Name = "Current", Text = "", TextColor3 = UIUtil.Colors.Subtle, TextSize = 16, Position = UDim2.fromOffset(20, 84), Size = UDim2.new(1, -40, 0, 22), Parent = panel })
	nextLabel = UIUtil.label({ Name = "Next", Text = "", Font = Enum.Font.BuilderSansBold, TextSize = 18, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Position = UDim2.fromOffset(20, 120), Size = UDim2.new(1, -40, 0, 48), Parent = panel })
	costLabel = UIUtil.label({ Name = "Cost", Text = "", Font = Enum.Font.BuilderSansBold, TextSize = 17, Position = UDim2.fromOffset(20, 172), Size = UDim2.new(1, -40, 0, 22), Parent = panel })
	buyButton = UIUtil.new("TextButton", {
		Name = "BuyButton",
		Text = "BUY",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 22,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = UIUtil.Colors.Disabled,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.fromOffset(240, 50),
		Parent = panel,
	})
	UIUtil.corner(buyButton, 10)
	buyButton.Activated:Connect(function()
		if busy then
			return
		end
		busy = true
		render()
		local ok, message = buyRemote:InvokeServer()
		busy = false
		ToastController:Show(if type(message) == "string" then message else "Upgrade failed.", if ok then "success" else "error")
		render()
	end)

	DataController.Changed:Connect(render)
	UIUtil.PanelOpened:Connect(function(name: string)
		if name ~= PANEL_NAME then
			UpgradeController:Close()
		end
	end)
end

function UpgradeController:Start() end

function UpgradeController:Open()
	UIUtil.announcePanelOpened(PANEL_NAME)
	gui.Enabled = true
	render()
end

function UpgradeController:Close()
	gui.Enabled = false
end

return UpgradeController
