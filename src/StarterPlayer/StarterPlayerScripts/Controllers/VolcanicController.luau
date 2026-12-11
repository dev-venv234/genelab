--!strict
-- Volcanic Wasteland, client side (Stage G.2). Cosmetic only: the server owns the heat meter and the
-- vent timers (HazardService); this draws the HEAT meter, falling ash, and the vent warning/eruption.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Biomes = require(Config:WaitForChild("Biomes"))
local Graphics = require(Config:WaitForChild("Graphics"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))

local VolcanicController = {}
local localPlayer = Players.LocalPlayer
local B = Biomes.Volcanic
local H = B.Hazard

local gui: ScreenGui
local meterFill: Frame
local meterLabel: TextLabel
local meterHint: TextLabel
local glowEdge: Frame
local fxPart: BasePart
local ash: ParticleEmitter
local wind: Sound
local storm: Sound
local rumble: Sound
local ventEmitters: { [BasePart]: { Smoke: ParticleEmitter, Fire: ParticleEmitter } } = {}

local function makeSound(name: string, id: string, looped: boolean): Sound
	local s = Instance.new("Sound")
	s.Name = "Volcanic" .. name
	s.SoundId = id
	s.Looped = looped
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

local function bindVent(part: Instance)
	if not part:IsA("BasePart") or ventEmitters[part] then
		return
	end
	local smoke = Instance.new("ParticleEmitter")
	smoke.Enabled = false
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Rate = 12
	smoke.Lifetime = NumberRange.new(2.5, 4)
	smoke.Speed = NumberRange.new(6, 10)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.SpreadAngle = Vector2.new(15, 15)
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 9) })
	smoke.Color = ColorSequence.new(Color3.fromRGB(90, 80, 78))
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 1) })
	smoke.Parent = part
	local fire = Instance.new("ParticleEmitter")
	fire.Enabled = false
	fire.Rate = 90
	fire.Lifetime = NumberRange.new(0.8, 1.4)
	fire.Speed = NumberRange.new(40, 60)
	fire.EmissionDirection = Enum.NormalId.Top
	fire.SpreadAngle = Vector2.new(9, 9)
	fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 4), NumberSequenceKeypoint.new(1, 1) })
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 200, 80), Color3.fromRGB(255, 70, 20))
	fire.LightEmission = 1
	fire.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	fire.Parent = part
	ventEmitters[part] = { Smoke = smoke, Fire = fire }
	local function update()
		local state = part:GetAttribute("State")
		smoke.Enabled = state == "Warn" or state == "Erupt"
		fire.Enabled = state == "Erupt"
	end
	part:GetAttributeChangedSignal("State"):Connect(update)
	update()
end

function VolcanicController:Init()
	gui = UIUtil.screenGui("HeatHud", 8)
	gui.Enabled = false
	glowEdge = UIUtil.new("Frame", { Name = "Glow", BackgroundColor3 = Color3.fromRGB(255, 90, 30), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1, Parent = gui }) :: Frame
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.3, 0.95), NumberSequenceKeypoint.new(0.7, 0.95), NumberSequenceKeypoint.new(1, 0.3) })
	grad.Parent = glowEdge
	local frame = UIUtil.new("Frame", { Name = "Meter", BackgroundColor3 = Color3.fromRGB(26, 16, 14), BackgroundTransparency = 0.25, Position = UDim2.fromOffset(18, 184), Size = UDim2.fromOffset(230, 46), ZIndex = 3, Parent = gui }) :: Frame
	UIUtil.corner(frame, 8)
	meterLabel = UIUtil.label({ Name = "Label", Text = "HEAT", Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Color3.fromRGB(255, 190, 120), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(10, 3), Size = UDim2.new(1, -20, 0, 16), ZIndex = 4, Parent = frame })
	local back = UIUtil.new("Frame", { Name = "Back", BackgroundColor3 = Color3.fromRGB(60, 40, 34), BorderSizePixel = 0, Position = UDim2.fromOffset(10, 24), Size = UDim2.new(1, -20, 0, 12), ZIndex = 4, Parent = frame }) :: Frame
	UIUtil.corner(back, 6)
	meterFill = UIUtil.new("Frame", { Name = "Fill", BackgroundColor3 = Color3.fromRGB(255, 170, 60), BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), ZIndex = 5, Parent = back }) :: Frame
	UIUtil.corner(meterFill, 6)
	meterHint = UIUtil.label({ Name = "Hint", Text = "", Font = Enum.Font.BuilderSansBold, TextSize = 16, TextColor3 = Color3.fromRGB(255, 220, 160), TextStrokeTransparency = 0.4, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(18, 234), Size = UDim2.fromOffset(460, 22), ZIndex = 3, Parent = gui })

	fxPart = Instance.new("Part")
	fxPart.Name = "VolcanicFx"
	fxPart.Anchored = true
	fxPart.CanCollide = false
	fxPart.CanQuery = false
	fxPart.CanTouch = false
	fxPart.Transparency = 1
	fxPart.Size = Vector3.new(110, 1, 110)
	fxPart.CFrame = CFrame.new(0, -500, 0)
	fxPart.Parent = workspace.CurrentCamera
	ash = Instance.new("ParticleEmitter")
	ash.Name = "Ash"
	ash.Enabled = false
	ash.Rate = 60
	ash.Lifetime = NumberRange.new(6, 9)
	ash.Speed = NumberRange.new(2, 5)
	ash.EmissionDirection = Enum.NormalId.Bottom
	ash.SpreadAngle = Vector2.new(20, 20)
	ash.Size = NumberSequence.new(0.28)
	ash.Color = ColorSequence.new(Color3.fromRGB(70, 66, 66), Color3.fromRGB(150, 140, 135))
	ash.Transparency = NumberSequence.new(0.2)
	ash.RotSpeed = NumberRange.new(-60, 60)
	ash.Acceleration = Vector3.new(2, -1, 1)
	ash.Shape = Enum.ParticleEmitterShape.Box
	ash.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	ash.Parent = fxPart

	wind = makeSound("Wind", B.Sounds.Wind, true)
	storm = makeSound("Storm", B.Sounds.Storm, true)
	rumble = makeSound("Rumble", B.Sounds.Rumble, true)
end

function VolcanicController:Start()
	CollectionService:GetInstanceAddedSignal("LavaVent"):Connect(bindVent)
	for _, part in CollectionService:GetTagged("LavaVent") do
		bindVent(part)
	end
	local state = { inBiome = false, storm = false, rumble = false }
	local elapsed = 1
	RunService.Heartbeat:Connect(function(dt)
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local cam = workspace.CurrentCamera
		local inBiome = root ~= nil and Biomes.Contains(B, root.Position)
		gui.Enabled = inBiome
		if inBiome then
			fxPart.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 30, 0))
			local meter = tonumber(localPlayer:GetAttribute("HazardMeter")) or 0
			local frac = math.clamp(meter / H.Max, 0, 1)
			meterFill.Size = UDim2.fromScale(frac, 1)
			meterFill.BackgroundColor3 = Color3.fromRGB(255, 190, 80):Lerp(Color3.fromRGB(255, 60, 30), frac)
			local cooling = localPlayer:GetAttribute("HazardWarm") == true
			meterLabel.Text = if cooling then "COOLING DOWN" elseif meter >= H.FreezeAt then "OVERHEATED - get away from the lava!" elseif meter >= H.SlowAbove then "HOT - slowed" else "HEAT"
			glowEdge.BackgroundTransparency = 1 - math.clamp((meter - H.WarningAt) / (H.Max - H.WarningAt), 0, 1) * 0.55
			meterHint.Text = if meter >= H.WarningAt and not cooling then "Too hot! Move away from the lava, or wait out the vents." else ""
		end
		elapsed += dt
		if elapsed < 0.5 then
			return
		end
		elapsed = 0
		local stormy = inBiome and workspace:GetAttribute("VolcanicWeather") == "Ashstorm"
		local scale = 1
		local ok, GC = pcall(function()
			return require(script.Parent:WaitForChild("GraphicsController"))
		end)
		if ok then
			scale = GC:ParticleScale()
		end
		ash.Enabled = inBiome
		ash.Rate = (if stormy then 420 else 60) * scale
		ash.Acceleration = if stormy then Vector3.new(22, -6, 8) else Vector3.new(2, -1, 1)
		if not inBiome then
			fxPart.CFrame = CFrame.new(0, -500, 0)
		end
		-- a vent about to blow nearby: rumble
		local rumbling = false
		if inBiome and root then
			for part in ventEmitters do
				if part:GetAttribute("State") == "Warn" and (part.Position - root.Position).Magnitude < 90 then
					rumbling = true
				end
			end
		end
		if inBiome ~= state.inBiome or stormy ~= state.storm then
			state.inBiome, state.storm = inBiome, stormy
			fade(wind, if inBiome and not stormy then B.Sounds.AmbientVolume else 0)
			fade(storm, if stormy then B.Sounds.StormVolume else 0)
		end
		if rumbling ~= state.rumble then
			state.rumble = rumbling
			fade(rumble, if rumbling then 0.5 else 0)
		end
	end)
end

return VolcanicController
