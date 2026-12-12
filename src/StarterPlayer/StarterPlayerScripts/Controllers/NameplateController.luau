--!strict
-- Cosmetic nameplates (Arena Expansion, stage 3): a player who has equipped a Prediction Shop title or name color
-- gets a small plate over their head. Reads the PredTitle / PredNameColor attributes the SERVER sets.
-- Players with no cosmetics are left completely alone.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Balance = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Balance"))

local NameplateController = {}
local N = Balance.Predictions.Nameplate

local function refresh(player: Player)
	local character = player.Character
	local head = character and character:FindFirstChild("Head") :: BasePart?
	if not character or not head then
		return
	end
	local title = player:GetAttribute("PredTitle")
	local color = player:GetAttribute("PredNameColor")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local plate = head:FindFirstChild("PredNameplate") :: BillboardGui?
	if title == nil and color == nil then
		if plate then
			plate:Destroy()
			if humanoid then
				humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
			end
		end
		return
	end
	if not plate then
		plate = Instance.new("BillboardGui")
		plate.Name = "PredNameplate"
		plate.Size = UDim2.fromOffset(200, 44)
		plate.StudsOffset = Vector3.new(0, N.Height, 0)
		plate.MaxDistance = N.MaxDistance
		plate.AlwaysOnTop = false
		plate.Adornee = head
		plate.Parent = head
		for i, name in { "Title", "Name" } do
			local t = Instance.new("TextLabel")
			t.Name = name
			t.BackgroundTransparency = 1
			t.Font = if i == 1 then Enum.Font.GothamMedium else Enum.Font.GothamBlack
			t.TextSize = if i == 1 then N.TitleSize else N.NameSize
			t.TextStrokeTransparency = 0.35
			t.Position = UDim2.fromScale(0, if i == 1 then 0 else 0.42)
			t.Size = UDim2.fromScale(1, if i == 1 then 0.42 else 0.58)
			t.Parent = plate
		end
	end
	local titleLabel = (plate :: BillboardGui):FindFirstChild("Title") :: TextLabel
	local nameLabel = (plate :: BillboardGui):FindFirstChild("Name") :: TextLabel
	titleLabel.Text = if title then tostring(title) else ""
	titleLabel.TextColor3 = Color3.fromRGB(230, 235, 245)
	nameLabel.Text = player.DisplayName
	nameLabel.TextColor3 = if typeof(color) == "Color3" then color else Color3.new(1, 1, 1)
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None -- the plate replaces the default name
	end
end

local function watch(player: Player)
	player:GetAttributeChangedSignal("PredTitle"):Connect(function()
		refresh(player)
	end)
	player:GetAttributeChangedSignal("PredNameColor"):Connect(function()
		refresh(player)
	end)
	player.CharacterAdded:Connect(function()
		task.wait(0.5)
		refresh(player)
	end)
	refresh(player)
end

function NameplateController:Init() end

function NameplateController:Start()
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	Players.PlayerAdded:Connect(watch)
end

return NameplateController
