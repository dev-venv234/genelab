--!strict
-- Small helpers for building gray-box UI in code.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Balance"))

local UIUtil = {}

UIUtil.Colors = {
	Backdrop = Color3.fromRGB(0, 0, 0),
	Panel = Color3.fromRGB(32, 34, 38),
	Card = Color3.fromRGB(50, 53, 60),
	Slot = Color3.fromRGB(62, 66, 74),
	Text = Color3.fromRGB(240, 240, 240),
	Subtle = Color3.fromRGB(170, 170, 175),
	Good = Color3.fromRGB(95, 220, 115),
	Bad = Color3.fromRGB(235, 85, 85),
	Accent = Color3.fromRGB(70, 160, 255),
	Disabled = Color3.fromRGB(85, 85, 90),
}

UIUtil.StatLabels = {
	HP = "HP",
	Speed = "Speed",
	Damage = "Damage",
	AttackSpeed = "Attack Speed",
	Size = "Size",
}
UIUtil.StatOrder = { "HP", "Speed", "Damage", "AttackSpeed", "Size" }

-- Fired with the panel name whenever a panel opens, so other panels can close.
local panelOpened = Instance.new("BindableEvent")
UIUtil.PanelOpened = panelOpened.Event
function UIUtil.announcePanelOpened(name: string)
	panelOpened:Fire(name)
end

function UIUtil.new(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className) :: any
	if props then
		for key, value in props do
			if key ~= "Parent" then
				inst[key] = value
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	if props and props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function UIUtil.corner(parent: Instance, radius: number?)
	UIUtil.new("UICorner", { CornerRadius = UDim.new(0, radius or 8), Parent = parent })
end

function UIUtil.label(props: { [string]: any }): TextLabel
	local defaults: { [string]: any } = {
		BackgroundTransparency = 1,
		Font = Enum.Font.BuilderSans,
		TextColor3 = UIUtil.Colors.Text,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	for k, v in props do
		defaults[k] = v
	end
	return UIUtil.new("TextLabel", defaults)
end

function UIUtil.screenGui(name: string, displayOrder: number?): ScreenGui
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild(name)
	if existing then
		existing:Destroy()
	end
	return UIUtil.new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = displayOrder or 0,
		Parent = playerGui,
	})
end

-- A centered panel with a title and close button. Returns (panel, closeButton).
function UIUtil.panel(gui: ScreenGui, title: string, size: UDim2): (Frame, TextButton)
	local panel = UIUtil.new("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = size,
		BackgroundColor3 = UIUtil.Colors.Panel,
		BorderSizePixel = 0,
		Parent = gui,
	})
	UIUtil.corner(panel, 12)
	UIUtil.new("UISizeConstraint", { MaxSize = Vector2.new(size.X.Offset, size.Y.Offset), Parent = panel })
	UIUtil.label({
		Name = "Title",
		Text = title,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 26,
		Position = UDim2.fromOffset(20, 10),
		Size = UDim2.new(1, -80, 0, 34),
		Parent = panel,
	})
	local close = UIUtil.new("TextButton", {
		Name = "CloseButton",
		Text = "X",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 20,
		TextColor3 = UIUtil.Colors.Text,
		BackgroundColor3 = UIUtil.Colors.Card,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(34, 34),
		Parent = panel,
	})
	UIUtil.corner(close, 8)
	return panel, close
end

function UIUtil.formatNumber(n: number): string
	return string.format("%g", math.floor(n * 100 + 0.5) / 100)
end

function UIUtil.formatMod(key: string, value: number): string
	local sign = if value > 0 then "+" else ""
	return sign .. UIUtil.formatNumber(value) .. " " .. (UIUtil.StatLabels[key] or key)
end

-- A gene card: swatch, name, stat changes (green/red), and how many you have.
function UIUtil.geneCard(gene: any, count: number): TextButton
	local card = UIUtil.new("TextButton", {
		Name = "Gene_" .. gene.Id,
		Text = "",
		AutoButtonColor = count > 0,
		BackgroundColor3 = UIUtil.Colors.Card,
		BackgroundTransparency = if count > 0 then 0 else 0.5,
		LayoutOrder = gene.Order,
	})
	UIUtil.corner(card, 8)
	local swatch = UIUtil.new("Frame", {
		Name = "Swatch",
		BackgroundColor3 = gene.Color,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(22, 22),
		Parent = card,
	})
	UIUtil.corner(swatch, 4)
	UIUtil.label({
		Name = "GeneName",
		Text = gene.Name,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 17,
		Position = UDim2.fromOffset(36, 8),
		Size = UDim2.new(1, -78, 0, 22),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = card,
	})
	UIUtil.label({
		Name = "Count",
		Text = "x" .. count,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 18,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = if count > 0 then UIUtil.Colors.Text else UIUtil.Colors.Bad,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(40, 22),
		Parent = card,
	})
	UIUtil.label({
		Name = "Rarity",
		Text = string.upper(gene.Rarity or ""),
		Font = Enum.Font.BuilderSansBold,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = (Balance.Rarities :: any)[gene.Rarity] or UIUtil.Colors.Subtle,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 32),
		Size = UDim2.fromOffset(80, 14),
		Parent = card,
	})
	local list = UIUtil.new("Frame", {
		Name = "Mods",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 36),
		Size = UDim2.new(1, -20, 1, -40),
		Parent = card,
	})
	UIUtil.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 0), Parent = list })
	for i, key in UIUtil.StatOrder do
		local value = gene.Stats[key]
		if value and value ~= 0 then
			UIUtil.label({
				Name = key,
				Text = UIUtil.formatMod(key, value),
				TextSize = 15,
				TextColor3 = if value > 0 then UIUtil.Colors.Good else UIUtil.Colors.Bad,
				Size = UDim2.new(1, 0, 0, 17),
				LayoutOrder = i,
				Parent = list,
			})
		end
	end
	return card
end

return UIUtil
