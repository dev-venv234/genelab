--!strict
-- Frozen Tundra, client side (Stage G.1). Cosmetic only:
--  * the hazard meter (FREEZING) + warnings + a frosty screen edge as it fills
--  * falling snow around the camera (heavier in a blizzard), wind sound
-- The server owns the meter (HazardService); this just draws what the player attributes say.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Biomes = require(Config:WaitForChild("Biomes"))
local Graphics = require(Config:WaitForChild("Graphics"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))

local TundraController = {}
local localPlayer = Players.LocalPlayer
local B = Biomes.Tundra
local H = B.Hazard

local gui: ScreenGui
local meterFrame: Frame
local meterFill: Frame
local meterLabel: TextLabel
local meterHint: TextLabel
local frost: Frame
local fxPart: BasePart
local snow: ParticleEmitter
local wind: Sound
local storm: Sound
local warned = false

local function makeSound(name: string, id: string): Sound
	local s = Instance.new("Sound")
	s.Name = "Tundra" .. name
	s.SoundId = id
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = SoundService:FindFirstChild(Graphics.AmbientSoundGroup) :: SoundGroup?
	s.Parent = SoundService
	return s
end

local function fade(s: Sound, volume: number)
	if volume > 0 and not s.IsPlaying then
		s:Play()
	end
	TweenService:Create(s, TweenInfo.new(B.Weather.FadeSeconds * 0.5), { Volume = volume }):Play()
end

function TundraController:Init()
	gui = UIUtil.screenGui("HazardHud", 8)
	gui.Enabled = false
	frost = UIUtil.new("Frame", { Name = "Frost", BackgroundColor3 = Color3.fromRGB(200, 230, 255), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = gui }) :: Frame
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(0.3, 0.9), NumberSequenceKeypoint.new(0.7, 0.9), NumberSequenceKeypoint.new(1, 0.2) })
	grad.Parent = frost
	meterFrame = UIUtil.new("Frame", { Name = "Meter", BackgroundColor3 = Color3.fromRGB(14, 20, 30), BackgroundTransparency = 0.25, Position = UDim2.fromOffset(18, 184), Size = UDim2.fromOffset(230, 46), ZIndex = 3, Parent = gui }) :: Frame
	UIUtil.corner(meterFrame, 8)
	meterLabel = UIUtil.label({ Name = "Label", Text = "FREEZING", Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Color3.fromRGB(170, 220, 255), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(10, 3), Size = UDim2.new(1, -20, 0, 16), ZIndex = 4, Parent = meterFrame })
	local back = UIUtil.new("Frame", { Name = "Back", BackgroundColor3 = Color3.fromRGB(40, 50, 66), BorderSizePixel = 0, Position = UDim2.fromOffset(10, 24), Size = UDim2.new(1, -20, 0, 12), ZIndex = 4, Parent = meterFrame }) :: Frame
	UIUtil.corner(back, 6)
	meterFill = UIUtil.new("Frame", { Name = "Fill", BackgroundColor3 = Color3.fromRGB(120, 200, 255), BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 5, Parent = back }) :: Frame
	UIUtil.corner(meterFill, 6)
	meterHint = UIUtil.label({ Name = "Hint", Text = "", Font = Enum.Font.BuilderSansBold, TextSize = 16, TextColor3 = Color3.fromRGB(255, 220, 160), TextStrokeTransparency = 0.4, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(18, 234), Size = UDim2.fromOffset(420, 22), ZIndex = 3, Parent = gui })

	-- falling snow around the camera
	fxPart = Instance.new("Part")
	fxPart.Name = "TundraFx"
	fxPart.Anchored = true
	fxPart.CanCollide = false
	fxPart.CanQuery = false
	fxPart.CanTouch = false
	fxPart.Transparency = 1
	fxPart.Size = Vector3.new(110, 1, 110)
	fxPart.CFrame = CFrame.new(0, -500, 0)
	fxPart.Parent = workspace.CurrentCamera
	snow = Instance.new("ParticleEmitter")
	snow.Name = "Snow"
	snow.Enabled = false
	snow.Rate = 120
	snow.Lifetime = NumberRange.new(5, 7)
	snow.Speed = NumberRange.new(6, 10)
	snow.EmissionDirection = Enum.NormalId.Bottom
	snow.SpreadAngle = Vector2.new(25, 25)
	snow.Size = NumberSequence.new(0.22)
	snow.Color = ColorSequence.new(Color3.new(1, 1, 1))
	snow.Transparency = NumberSequence.new(0.15)
	snow.LightEmission = 0.4
	snow.RotSpeed = NumberRange.new(-80, 80)
	snow.Acceleration = Vector3.new(3, 0, 1)
	snow.Shape = Enum.ParticleEmitterShape.Box
	snow.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	snow.Parent = fxPart

	wind = makeSound("Wind", B.Sounds.Wind)
	storm = makeSound("Storm", B.Sounds.Storm)
end

function TundraController:Start()
	local state = { inTundra = false, blizzard = false }
	local elapsed = 1
	RunService.Heartbeat:Connect(function(dt)
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local cam = workspace.CurrentCamera
		local inTundra = root ~= nil and Biomes.Contains(B, root.Position)
		gui.Enabled = inTundra
		if inTundra then
			fxPart.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 30, 0))
			-- hazard meter
			local meter = tonumber(localPlayer:GetAttribute("HazardMeter")) or 0
			local frac = math.clamp(meter / H.Max, 0, 1)
			meterFill.Size = UDim2.fromScale(frac, 1)
			meterFill.BackgroundColor3 = Color3.fromRGB(120, 200, 255):Lerp(Color3.fromRGB(255, 255, 255), frac)
			local warm = localPlayer:GetAttribute("HazardWarm") == true
			meterLabel.Text = if warm then "WARMING UP" elseif meter >= H.FreezeAt then "FROZEN - find a fire!" elseif meter >= H.SlowAbove then "FREEZING - slowed" else "COLD"
			meterLabel.TextColor3 = if warm then Color3.fromRGB(255, 190, 110) else Color3.fromRGB(170, 220, 255)
			frost.BackgroundTransparency = 1 - math.clamp((meter - H.WarningAt) / (H.Max - H.WarningAt), 0, 1) * 0.55
			if meter >= H.WarningAt and not warm then
				meterHint.Text = "Find a campfire or a generator hut to warm up!"
			else
				meterHint.Text = ""
			end
		end
		elapsed += dt
		if elapsed < 0.5 then
			return
		end
		elapsed = 0
		local blizzard = inTundra and workspace:GetAttribute("TundraWeather") == "Blizzard"
		local scale = 1
		local ok, GraphicsController = pcall(function()
			return require(script.Parent:WaitForChild("GraphicsController"))
		end)
		if ok then
			scale = GraphicsController:ParticleScale()
		end
		snow.Enabled = inTundra
		snow.Rate = (if blizzard then 600 else 120) * scale
		snow.Speed = if blizzard then NumberRange.new(30, 40) else NumberRange.new(6, 10)
		snow.Acceleration = if blizzard then Vector3.new(34, 0, 12) else Vector3.new(3, 0, 1)
		if not inTundra then
			fxPart.CFrame = CFrame.new(0, -500, 0)
		end
		if inTundra ~= state.inTundra or blizzard ~= state.blizzard then
			state.inTundra, state.blizzard = inTundra, blizzard
			fade(wind, if inTundra and not blizzard then B.Sounds.AmbientVolume else 0)
			fade(storm, if blizzard then B.Sounds.StormVolume else 0)
		end
	end)
end

return TundraController
