--!strict
-- "Searching... (tier X)" panel with a Cancel button.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))

local QueueController = {}

local gui: ScreenGui
local title: TextLabel
local detail: TextLabel
local joinedAt = 0
local tier = 0
local range = 0

function QueueController:Init()
	gui = UIUtil.screenGui("QueueGui", 20)
	gui.Enabled = false
	local panel = UIUtil.new("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(340, 96),
		BackgroundColor3 = UIUtil.Colors.Panel,
		Parent = gui,
	})
	UIUtil.corner(panel, 12)
	UIUtil.new("UIStroke", { Color = Color3.fromRGB(235, 120, 40), Thickness = 2, Parent = panel })
	title = UIUtil.label({
		Name = "Title",
		Text = "Searching...",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 22,
		Position = UDim2.fromOffset(16, 10),
		Size = UDim2.new(1, -130, 0, 28),
		Parent = panel,
	})
	detail = UIUtil.label({
		Name = "Detail",
		Text = "",
		TextColor3 = UIUtil.Colors.Subtle,
		TextSize = 16,
		Position = UDim2.fromOffset(16, 44),
		Size = UDim2.new(1, -130, 0, 40),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = panel,
	})
	local cancel = UIUtil.new("TextButton", {
		Name = "CancelButton",
		Text = "Cancel",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 18,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = UIUtil.Colors.Bad,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(100, 44),
		Parent = panel,
	})
	UIUtil.corner(cancel, 8)

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local cancelRemote = remotes:WaitForChild(RemoteNames.Functions.CancelQueue) :: RemoteFunction
	cancel.Activated:Connect(function()
		gui.Enabled = false
		cancelRemote:InvokeServer()
	end)

	local stateRemote = remotes:WaitForChild(RemoteNames.Events.QueueState) :: RemoteEvent
	stateRemote.OnClientEvent:Connect(function(state: any)
		if type(state) ~= "table" or not state.InQueue then
			gui.Enabled = false
			return
		end
		tier = tonumber(state.Tier) or 0
		range = tonumber(state.Range) or 0
		joinedAt = tonumber(state.JoinedAt) or workspace:GetServerTimeNow()
		gui.Enabled = true
	end)
end

function QueueController:Start()
	RunService.RenderStepped:Connect(function()
		if not gui.Enabled then
			return
		end
		local waited = math.max(0, workspace:GetServerTimeNow() - joinedAt)
		local dots = string.rep(".", 1 + math.floor(waited * 2) % 3)
		title.Text = string.format("Searching%s (tier %d)", dots, tier)
		local rangeText = if range > 0 then string.format("accepting tiers %d-%d", tier - range, tier + range) else "same tier only"
		detail.Text = string.format("%d:%02d waited  ·  %s", math.floor(waited / 60), math.floor(waited) % 60, rangeText)
	end)
end

return QueueController
