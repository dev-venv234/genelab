--!strict
-- The Wild (client): zone readout, C / button to switch control between you and your creature,
-- and the camera + movement while you're driving the creature. The server decides ownership.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Config"):WaitForChild("Balance"))
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local ToastController = require(script.Parent:WaitForChild("ToastController"))

local WildController = {}
local localPlayer = Players.LocalPlayer

local gui: ScreenGui
local zoneLabel: TextLabel
local controlButton: TextButton
local toggleRemote: RemoteFunction
local savedZoom: { Min: number, Max: number }? = nil
local busy = false

local ZONE_COLORS = {
	Outer = Color3.fromRGB(170, 230, 170),
	Mid = Color3.fromRGB(110, 190, 255),
	Deep = Color3.fromRGB(200, 130, 255),
}

local function myCreature(): (Model?, Humanoid?)
	local folder = workspace:FindFirstChild("Creatures")
	if not folder then
		return nil, nil
	end
	for _, m in folder:GetChildren() do
		if m:GetAttribute("OwnerUserId") == localPlayer.UserId then
			return m :: Model, m:FindFirstChildOfClass("Humanoid")
		end
	end
	return nil, nil
end

local function cameraAxes(): (Vector3, Vector3)
	local look = workspace.CurrentCamera.CFrame.LookVector
	look = Vector3.new(look.X, 0, look.Z)
	if look.Magnitude < 0.01 then
		look = Vector3.new(0, 0, -1)
	end
	look = look.Unit
	return look, Vector3.new(-look.Z, 0, look.X)
end

-- Same input source as battles: the frozen character's MoveDirection (keyboard, gamepad,
-- mobile thumbstick), with WASD as a fallback.
local function moveDirection(): Vector3
	local character = localPlayer.Character
	local charHumanoid = character and character:FindFirstChildOfClass("Humanoid")
	if charHumanoid then
		local md = Vector3.new(charHumanoid.MoveDirection.X, 0, charHumanoid.MoveDirection.Z)
		if md.Magnitude > 0.05 then
			return md
		end
	end
	if UserInputService:GetFocusedTextBox() then
		return Vector3.zero
	end
	local x, z = 0, 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then z -= 1 end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then z += 1 end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then x -= 1 end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then x += 1 end
	if x == 0 and z == 0 then
		return Vector3.zero
	end
	local look, right = cameraAxes()
	return (right * x + look * -z).Unit
end

local function toggle()
	if busy then
		return
	end
	busy = true
	local ok, result = toggleRemote:InvokeServer()
	busy = false
	if not ok and type(result) == "string" then
		ToastController:Show(result, "error")
	end
end

local function applyControl()
	local on = localPlayer:GetAttribute("ControllingCreature") == true
	local camera = workspace.CurrentCamera
	local model, humanoid = myCreature()
	if on and humanoid then
		savedZoom = savedZoom or { Min = localPlayer.CameraMinZoomDistance, Max = localPlayer.CameraMaxZoomDistance }
		localPlayer.CameraMinZoomDistance = Balance.Battle.CameraMinZoom
		localPlayer.CameraMaxZoomDistance = Balance.Battle.CameraMaxZoom
		humanoid.CameraOffset = Balance.Battle.CameraOffset
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = humanoid
	else
		if savedZoom then
			localPlayer.CameraMaxZoomDistance = savedZoom.Max
			localPlayer.CameraMinZoomDistance = savedZoom.Min
			savedZoom = nil
		end
		if humanoid then
			humanoid.CameraOffset = Vector3.zero
			humanoid:Move(Vector3.zero, false)
		end
		local charHumanoid = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
		if charHumanoid then
			camera.CameraSubject = charHumanoid
		end
	end
	controlButton.Text = if on then "CONTROL: SPECIMEN  [C]" else "CONTROL: YOU  [C]"
	controlButton.BackgroundColor3 = if on then Color3.fromRGB(150, 90, 230) else UIUtil.Colors.Card
	local _ = model
end

local function updateHud()
	local inWild = localPlayer:GetAttribute("InWild") == true
	gui.Enabled = inWild
	local zone = tostring(localPlayer:GetAttribute("WildZone") or "")
	zoneLabel.Text = if zone ~= "" then "THE WILD  ·  " .. string.upper(zone) .. " JUNGLE" else "THE WILD"
	zoneLabel.TextColor3 = (ZONE_COLORS :: any)[zone] or Color3.new(1, 1, 1)
	if inWild then
		ContextActionService:BindAction("GeneLabToggleControl", function(_, inputState)
			if inputState == Enum.UserInputState.Begin then
				task.spawn(toggle)
			end
			return Enum.ContextActionResult.Sink
		end, false, (Enum.KeyCode :: any)[Balance.Controls.ToggleControlKey], Enum.KeyCode.DPadUp)
	else
		ContextActionService:UnbindAction("GeneLabToggleControl")
	end
end

function WildController:Init()
	toggleRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(RemoteNames.Functions.WildToggleControl) :: RemoteFunction
	gui = UIUtil.screenGui("WildHud", 6)
	gui.Enabled = false
	zoneLabel = UIUtil.label({
		Name = "Zone",
		Text = "THE WILD",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 22,
		TextStrokeTransparency = 0.4,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(18, 104),
		Size = UDim2.fromOffset(420, 28),
		Parent = gui,
	})
	controlButton = UIUtil.new("TextButton", {
		Name = "ControlButton",
		Text = "CONTROL: YOU  [C]",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 16,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = UIUtil.Colors.Card,
		Position = UDim2.fromOffset(18, 136),
		Size = UDim2.fromOffset(230, 40),
		Parent = gui,
	})
	UIUtil.corner(controlButton, 8)
	controlButton.Activated:Connect(function()
		task.spawn(toggle)
	end)
end

function WildController:Start()
	localPlayer:GetAttributeChangedSignal("InWild"):Connect(updateHud)
	localPlayer:GetAttributeChangedSignal("WildZone"):Connect(updateHud)
	localPlayer:GetAttributeChangedSignal("ControllingCreature"):Connect(applyControl)
	updateHud()
	-- Drive the creature while in control (in and out of wild fights).
	RunService.RenderStepped:Connect(function()
		if localPlayer:GetAttribute("ControllingCreature") ~= true then
			return
		end
		local _, humanoid = myCreature()
		if humanoid then
			if workspace.CurrentCamera.CameraSubject ~= humanoid then
				workspace.CurrentCamera.CameraSubject = humanoid
			end
			humanoid:Move(moveDirection(), false)
		end
	end)
end

return WildController
