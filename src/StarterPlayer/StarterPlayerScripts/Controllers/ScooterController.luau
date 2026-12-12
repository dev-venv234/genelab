--!strict
-- Shows a "Get off" button (and listens for X) while the player is riding a ZETA scooter.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Zeta = require(Shared.Config.Zeta)
local RemoteNames = require(Shared.RemoteNames)

local ScooterController = {}
local localPlayer = Players.LocalPlayer
local button: TextButton
local dismountFn: RemoteFunction

local function dismount()
	if localPlayer:GetAttribute("OnScooter") then
		pcall(function()
			dismountFn:InvokeServer()
		end)
	end
end

function ScooterController:Init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ScooterUI"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 12
	gui.Parent = localPlayer:WaitForChild("PlayerGui")
	button = Instance.new("TextButton")
	button.Name = "GetOff"
	button.AnchorPoint = Vector2.new(0.5, 1)
	button.Position = UDim2.new(0.5, 0, 1, -96)
	button.Size = UDim2.fromOffset(190, 44)
	button.BackgroundColor3 = Color3.fromRGB(12, 22, 42)
	button.TextColor3 = Color3.fromRGB(70, 225, 255)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 18
	button.Text = "GET OFF SCOOTER  [X]"
	button.AutoButtonColor = true
	button.Visible = false
	button.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = button
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(70, 225, 255)
	stroke.Thickness = 2
	stroke.Parent = button
end

function ScooterController:Start()
	dismountFn = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(RemoteNames.Functions.ScooterDismount) :: RemoteFunction
	localPlayer:GetAttributeChangedSignal("OnScooter"):Connect(function()
		button.Visible = localPlayer:GetAttribute("OnScooter") == true
	end)
	button.Activated:Connect(dismount)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Zeta.Scooter.DismountKey then
			dismount()
		end
	end)
end

return ScooterController
