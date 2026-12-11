--!strict
-- Toxic Quarantine Zone, client side (Stage G.4). Cosmetic only: the server owns the toxin meter
-- (HazardService). This draws the TOXIN bar + warnings, a green screen edge as contamination builds,
-- drifting spores, and the ambience (louder in a smog bank).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Biomes = require(Config:WaitForChild("Biomes"))
local Graphics = require(Config:WaitForChild("Graphics"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))

local ToxicController = {}
local localPlayer = Players.LocalPlayer
local B = Biomes.Toxic
local H = B.Hazard

local gui: ScreenGui
local meterFill: Frame
local meterLabel: TextLabel
local meterHint: TextLabel
local edge: Frame
local fxPart: BasePart
local spores: ParticleEmitter
local wind: Sound
local storm: Sound

local function makeSound(name: string, id: string): Sound
	local s = Instance.new("Sound")
	s.Name = "Toxic" .. name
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

function ToxicController:Init()
	gui = UIUtil.screenGui("ToxinHud", 8)
	gui.Enabled = false
	edge = UIUtil.new("Frame", { Name = "Edge", BackgroundColor3 = Color3.fromRGB(110, 220, 40), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = gui }) :: Frame
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.3, 0.95), NumberSequenceKeypoint.new(0.7, 0.95), NumberSequenceKeypoint.new(1, 0.3) })
	grad.Parent = edge
	local frame = UIUtil.new("Frame", { Name = "Meter", BackgroundColor3 = Color3.fromRGB(14, 22, 10), BackgroundTransparency = 0.25, Position = UDim2.fromOffset(18, 184), Size = UDim2.fromOffset(230, 46), ZIndex = 3, Parent = gui }) :: Frame
	UIUtil.corner(frame, 8)
	meterLabel = UIUtil.label({ Name = "Label", Text = "TOXIN", Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Color3.fromRGB(190, 255, 110), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(10, 3), Size = UDim2.new(1, -20, 0, 16), ZIndex = 4, Parent = frame })
	local back = UIUtil.new("Frame", { Name = "Back", BackgroundColor3 = Color3.fromRGB(40, 56, 30), BorderSizePixel = 0, Position = UDim2.fromOffset(10, 24), Size = UDim2.new(1, -20, 0, 12), ZIndex = 4, Parent = frame }) :: Frame
	UIUtil.corner(back, 6)
	meterFill = UIUtil.new("Frame", { Name = "Fill", BackgroundColor3 = Color3.fromRGB(150, 255, 70), BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 5, Parent = back }) :: Frame
	UIUtil.corner(meterFill, 6)
	meterHint = UIUtil.label({ Name = "Hint", Text = "", Font = Enum.Font.BuilderSansBold, TextSize = 16, TextColor3 = Color3.fromRGB(230, 240, 170), TextStrokeTransparency = 0.4, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(18, 234), Size = UDim2.fromOffset(480, 22), ZIndex = 3, Parent = gui })

	fxPart = Instance.new("Part")
	fxPart.Name = "ToxicFx"
	fxPart.Anchored = true
	fxPart.CanCollide = false
	fxPart.CanQuery = false
	fxPart.CanTouch = false
	fxPart.Transparency = 1
	fxPart.Size = Vector3.new(90, 14, 90)
	fxPart.CFrame = CFrame.new(0, -500, 0)
	fxPart.Parent = workspace.CurrentCamera
	spores = Instance.new("ParticleEmitter")
	spores.Name = "Spores"
	spores.Enabled = false
	spores.Rate = 10
	spores.Lifetime = NumberRange.new(5, 8)
	spores.Speed = NumberRange.new(0.5, 2)
	spores.SpreadAngle = Vector2.new(180, 180)
	spores.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.25), NumberSequenceKeypoint.new(0.8, 0.25), NumberSequenceKeypoint.new(1, 0) })
	spores.Color = ColorSequence.new(Color3.fromRGB(170, 255, 80))
	spores.LightEmission = 1
	spores.Transparency = NumberSequence.new(0.1)
	spores.Acceleration = Vector3.new(0.4, 0.5, 0.2)
	spores.Shape = Enum.ParticleEmitterShape.Box
	spores.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	spores.Parent = fxPart

	wind = makeSound("Wind", B.Sounds.Wind)
	storm = makeSound("Storm", B.Sounds.Storm)
end

function ToxicController:Start()
	local state = { inBiome = false, smog = false }
	local elapsed = 1
	RunService.Heartbeat:Connect(function(dt)
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local cam = workspace.CurrentCamera
		local inBiome = root ~= nil and Biomes.Contains(B, root.Position)
		gui.Enabled = inBiome
		if inBiome then
			fxPart.CFrame = CFrame.new(cam.CFrame.Position)
			local meter = tonumber(localPlayer:GetAttribute("HazardMeter")) or 0
			local frac = math.clamp(meter / H.Max, 0, 1)
			meterFill.Size = UDim2.fromScale(frac, 1)
			meterFill.BackgroundColor3 = Color3.fromRGB(150, 255, 70):Lerp(Color3.fromRGB(230, 255, 120), frac)
			local washing = localPlayer:GetAttribute("HazardWarm") == true
			meterLabel.Text = if washing then "DECONTAMINATING" elseif meter >= H.FreezeAt then "CONTAMINATED - find a decon shower!" elseif meter >= H.SlowAbove then "HIGH TOXIN - slowed" else "TOXIN"
			edge.BackgroundTransparency = 1 - math.clamp((meter - H.WarningAt) / (H.Max - H.WarningAt), 0, 1) * 0.55
			meterHint.Text = if meter >= H.WarningAt and not washing then "Find a decon shower (blue spray) to wash it off. Avoid green pools." else ""
		end
		elapsed += dt
		if elapsed < 0.5 then
			return
		end
		elapsed = 0
		local smog = inBiome and workspace:GetAttribute("ToxicWeather") == "Smog"
		local scale = 1
		local ok, GC = pcall(function()
			return require(script.Parent:WaitForChild("GraphicsController"))
		end)
		if ok then
			scale = GC:ParticleScale()
		end
		spores.Enabled = inBiome
		spores.Rate = (if smog then 24 else 10) * scale
		if not inBiome then
			fxPart.CFrame = CFrame.new(0, -500, 0)
		end
		if inBiome ~= state.inBiome or smog ~= state.smog then
			state.inBiome, state.smog = inBiome, smog
			fade(wind, if inBiome and not smog then B.Sounds.AmbientVolume else 0)
			fade(storm, if smog then B.Sounds.StormVolume else 0)
		end
	end)
end

return ToxicController
