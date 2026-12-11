--!strict
-- Deep Ocean Trench, client side (Stage G.3). Cosmetic only: the server owns the oxygen meter
-- (HazardService). This draws the OXYGEN bar (full = plenty of air), warnings, a dark-blue screen edge as
-- you run low, rising bubbles around the camera, and the deep ambience.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Biomes = require(Config:WaitForChild("Biomes"))
local Graphics = require(Config:WaitForChild("Graphics"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))

local OceanController = {}
local localPlayer = Players.LocalPlayer
local B = Biomes.Ocean
local H = B.Hazard

local gui: ScreenGui
local meterFill: Frame
local meterLabel: TextLabel
local meterHint: TextLabel
local edge: Frame
local fxPart: BasePart
local bubbles: ParticleEmitter
local ambience: Sound

function OceanController:Init()
	gui = UIUtil.screenGui("OxygenHud", 8)
	gui.Enabled = false
	edge = UIUtil.new("Frame", { Name = "Edge", BackgroundColor3 = Color3.fromRGB(0, 20, 60), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = gui }) :: Frame
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.3, 0.95), NumberSequenceKeypoint.new(0.7, 0.95), NumberSequenceKeypoint.new(1, 0.2) })
	grad.Parent = edge
	local frame = UIUtil.new("Frame", { Name = "Meter", BackgroundColor3 = Color3.fromRGB(8, 20, 32), BackgroundTransparency = 0.25, Position = UDim2.fromOffset(18, 184), Size = UDim2.fromOffset(230, 46), ZIndex = 3, Parent = gui }) :: Frame
	UIUtil.corner(frame, 8)
	meterLabel = UIUtil.label({ Name = "Label", Text = "OXYGEN", Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Color3.fromRGB(150, 225, 255), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(10, 3), Size = UDim2.new(1, -20, 0, 16), ZIndex = 4, Parent = frame })
	local back = UIUtil.new("Frame", { Name = "Back", BackgroundColor3 = Color3.fromRGB(30, 50, 66), BorderSizePixel = 0, Position = UDim2.fromOffset(10, 24), Size = UDim2.new(1, -20, 0, 12), ZIndex = 4, Parent = frame }) :: Frame
	UIUtil.corner(back, 6)
	meterFill = UIUtil.new("Frame", { Name = "Fill", BackgroundColor3 = Color3.fromRGB(90, 210, 255), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = back }) :: Frame
	UIUtil.corner(meterFill, 6)
	meterHint = UIUtil.label({ Name = "Hint", Text = "", Font = Enum.Font.BuilderSansBold, TextSize = 16, TextColor3 = Color3.fromRGB(255, 220, 160), TextStrokeTransparency = 0.4, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(18, 234), Size = UDim2.fromOffset(460, 22), ZIndex = 3, Parent = gui })

	fxPart = Instance.new("Part")
	fxPart.Name = "OceanFx"
	fxPart.Anchored = true
	fxPart.CanCollide = false
	fxPart.CanQuery = false
	fxPart.CanTouch = false
	fxPart.Transparency = 1
	fxPart.Size = Vector3.new(50, 1, 50)
	fxPart.CFrame = CFrame.new(0, -500, 0)
	fxPart.Parent = workspace.CurrentCamera
	bubbles = Instance.new("ParticleEmitter")
	bubbles.Name = "Bubbles"
	bubbles.Enabled = false
	bubbles.Rate = 18
	bubbles.Lifetime = NumberRange.new(5, 8)
	bubbles.Speed = NumberRange.new(3, 6)
	bubbles.EmissionDirection = Enum.NormalId.Top
	bubbles.SpreadAngle = Vector2.new(15, 15)
	bubbles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0.5) })
	bubbles.Color = ColorSequence.new(Color3.fromRGB(210, 240, 255))
	bubbles.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
	bubbles.LightEmission = 0.4
	bubbles.Shape = Enum.ParticleEmitterShape.Box
	bubbles.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	bubbles.Parent = fxPart

	ambience = Instance.new("Sound")
	ambience.Name = "OceanAmbience"
	ambience.SoundId = B.Sounds.Wind
	ambience.Looped = true
	ambience.Volume = 0
	ambience.SoundGroup = SoundService:FindFirstChild(Graphics.AmbientSoundGroup) :: SoundGroup?
	ambience.Parent = SoundService
end

function OceanController:Start()
	local inBiome = false
	local elapsed = 1
	RunService.Heartbeat:Connect(function(dt)
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local cam = workspace.CurrentCamera
		local now = root ~= nil and Biomes.Contains(B, root.Position)
		gui.Enabled = now
		if now then
			fxPart.CFrame = CFrame.new(cam.CFrame.Position - Vector3.new(0, 14, 0))
			local meter = tonumber(localPlayer:GetAttribute("HazardMeter")) or 0
			local frac = math.clamp(meter / H.Max, 0, 1)
			meterFill.Size = UDim2.fromScale(1 - frac, 1)
			meterFill.BackgroundColor3 = Color3.fromRGB(255, 90, 80):Lerp(Color3.fromRGB(90, 210, 255), 1 - frac)
			local breathing = localPlayer:GetAttribute("HazardWarm") == true
			meterLabel.Text = if breathing then "BREATHING" elseif meter >= H.FreezeAt then "OUT OF AIR - surface or find an air bubble!" elseif meter >= H.SlowAbove then "LOW OXYGEN - slowed" else "OXYGEN"
			edge.BackgroundTransparency = 1 - math.clamp((meter - H.WarningAt) / (H.Max - H.WarningAt), 0, 1) * 0.6
			meterHint.Text = if meter >= H.WarningAt and not breathing then "Swim to an air bubble or the base. Deeper water drains air faster." else ""
		end
		elapsed += dt
		if elapsed < 0.5 then
			return
		end
		elapsed = 0
		bubbles.Enabled = now
		-- walk the sea floor: no swimming (and so no floating to the surface) inside the Trench
		local humanoid = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, not now)
		end
		if not now then
			fxPart.CFrame = CFrame.new(0, -500, 0)
		end
		if now ~= inBiome then
			inBiome = now
			if now and not ambience.IsPlaying then
				ambience:Play()
			end
			TweenService:Create(ambience, TweenInfo.new(3), { Volume = if now then B.Sounds.AmbientVolume else 0 }):Play()
		end
	end)
end

return OceanController
