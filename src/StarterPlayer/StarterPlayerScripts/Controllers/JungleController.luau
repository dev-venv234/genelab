--!strict
-- The jungle, client side (Stage E). Purely cosmetic, nothing here affects gameplay:
--  * ambient loops (day / deep / rain) + a distant roar now and then, through the Ambient sound group
--  * rain streaks, drifting insects and low mist around the camera (emitters are scaled by Graphics mode)
--  * the minimap: zones, river, cliff + ridge, discovered landmarks and you (press M for the big map)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Biomes = require(Config:WaitForChild("Biomes"))
local Graphics = require(Config:WaitForChild("Graphics"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local DataController = require(script.Parent:WaitForChild("DataController"))

local JungleController = {}
local localPlayer = Players.LocalPlayer
local J = Biomes.Jungle

-- map area shown on the minimap
local MAP_MIN_X, MAP_MAX_X = -480, 480
local MAP_TOP_Z, MAP_BOTTOM_Z = J.Bounds.ZEnd + 35, J.EntranceZ

local sounds: { [string]: Sound } = {}
local fxPart: BasePart -- rain box, high above the camera
local fxLow: BasePart -- insects + mist box, around the camera
local rain: ParticleEmitter
local insects: ParticleEmitter
local mist: ParticleEmitter
local mapGui: ScreenGui
local mapFrame: Frame
local playerDot: Frame
local landmarkDots: { [string]: Frame } = {}
local big = false
local nextRoar = 0
local rng = Random.new()

------------------------------------------------------------------------
-- Sound
------------------------------------------------------------------------

local function makeSound(name: string, id: string, looped: boolean): Sound
	local s = Instance.new("Sound")
	s.Name = "Jungle" .. name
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
	local t = TweenService:Create(s, TweenInfo.new(J.Weather.FadeSeconds * 0.5), { Volume = volume })
	t:Play()
	if volume == 0 then
		t.Completed:Once(function()
			if s.Volume == 0 then
				s:Stop()
			end
		end)
	end
end

------------------------------------------------------------------------
-- Minimap
------------------------------------------------------------------------

local function toMap(x: number, z: number): (number, number)
	local u = (x - MAP_MIN_X) / (MAP_MAX_X - MAP_MIN_X)
	local v = (z - MAP_TOP_Z) / (MAP_BOTTOM_Z - MAP_TOP_Z)
	return math.clamp(u, 0, 1), math.clamp(v, 0, 1)
end

local function line(parent: Instance, a: Vector3, b: Vector3, color: Color3, thickness: number, z: number)
	-- drawn in scale space so it survives the big-map resize
	local u1, v1 = toMap(a.X, a.Z)
	local u2, v2 = toMap(b.X, b.Z)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale((u1 + u2) / 2, (v1 + v2) / 2)
	f.ZIndex = z
	f.Parent = parent
	f:SetAttribute("U1", u1)
	f:SetAttribute("V1", v1)
	f:SetAttribute("U2", u2)
	f:SetAttribute("V2", v2)
	f:SetAttribute("Thick", thickness)
	f:AddTag("MapLine")
end

-- Lines need the map's pixel size for length + angle (re-done when the map resizes).
local function layoutLines()
	local size = mapFrame.AbsoluteSize
	for _, f in mapFrame:GetDescendants() do
		if f:IsA("Frame") and f:HasTag("MapLine") then
			local dx = ((f:GetAttribute("U2") :: number) - (f:GetAttribute("U1") :: number)) * size.X
			local dy = ((f:GetAttribute("V2") :: number) - (f:GetAttribute("V1") :: number)) * size.Y
			f.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + 1, f:GetAttribute("Thick") :: number)
			f.Rotation = math.deg(math.atan2(dy, dx))
		end
	end
end

local function buildMap()
	mapGui = UIUtil.screenGui("JungleMap", 7)
	mapGui.Enabled = false
	local px = J.Minimap.SizePixels
	local ratio = (MAP_BOTTOM_Z - MAP_TOP_Z) / (MAP_MAX_X - MAP_MIN_X)
	mapFrame = UIUtil.new("Frame", {
		Name = "Map",
		BackgroundColor3 = Color3.fromRGB(28, 44, 30),
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 128),
		Size = UDim2.fromOffset(px * 0.6, px * 0.6 * ratio),
		ClipsDescendants = true,
		Parent = mapGui,
	}) :: Frame
	UIUtil.corner(mapFrame, 8)
	UIUtil.new("UIStroke", { Color = Color3.fromRGB(150, 200, 140), Thickness = 1.5, Transparency = 0.3, Parent = mapFrame })
	-- zone bands
	local tints = { Color3.fromRGB(70, 120, 60), Color3.fromRGB(55, 100, 50), Color3.fromRGB(38, 74, 40), Color3.fromRGB(70, 40, 40) }
	for i, zone in J.Zones do
		local _, vTop = toMap(0, zone.ZEnd)
		local _, vBottom = toMap(0, zone.ZStart)
		local band = UIUtil.new("Frame", { BorderSizePixel = 0, BackgroundColor3 = tints[i] or tints[1], BackgroundTransparency = 0.35, Position = UDim2.fromScale(0, vTop), Size = UDim2.fromScale(1, vBottom - vTop), ZIndex = 1, Parent = mapFrame })
		UIUtil.label({ Text = string.upper(zone.Title), TextSize = 10, Font = Enum.Font.BuilderSansBold, TextColor3 = Color3.fromRGB(220, 235, 210), TextTransparency = 0.3, Position = UDim2.fromOffset(4, 2), Size = UDim2.new(1, -8, 0, 12), ZIndex = 2, Parent = band })
	end
	-- river, cliff, ridge, ravine
	local pts = J.River.Points
	for i = 1, #pts - 1 do
		line(mapFrame, pts[i], pts[i + 1], Color3.fromRGB(90, 170, 230), 3, 3)
	end
	line(mapFrame, Vector3.new(MAP_MIN_X, 0, J.Cliff.Z), Vector3.new(J.Cliff.Ramps[1].MinX, 0, J.Cliff.Z), Color3.fromRGB(150, 140, 120), 2, 3)
	line(mapFrame, Vector3.new(J.Cliff.Ramps[1].MaxX, 0, J.Cliff.Z), Vector3.new(J.Cliff.Ramps[2].MinX, 0, J.Cliff.Z), Color3.fromRGB(150, 140, 120), 2, 3)
	line(mapFrame, Vector3.new(J.Cliff.Ramps[2].MaxX, 0, J.Cliff.Z), Vector3.new(MAP_MAX_X, 0, J.Cliff.Z), Color3.fromRGB(150, 140, 120), 2, 3)
	line(mapFrame, Vector3.new(MAP_MIN_X, 0, J.Ridge.Z), Vector3.new(J.Ridge.Gorge.MinX, 0, J.Ridge.Z), Color3.fromRGB(120, 110, 100), 4, 3)
	line(mapFrame, Vector3.new(J.Ridge.Gorge.MaxX, 0, J.Ridge.Z), Vector3.new(MAP_MAX_X, 0, J.Ridge.Z), Color3.fromRGB(120, 110, 100), 4, 3)
	line(mapFrame, J.Ravine.From, J.Ravine.To, Color3.fromRGB(30, 26, 22), 4, 3)
	-- landmarks (hidden until discovered)
	for _, lm in J.Landmarks do
		local u, v = toMap(lm.Position.X, lm.Position.Z)
		local dot = UIUtil.new("Frame", { Name = lm.Id, BackgroundColor3 = Color3.fromRGB(255, 215, 90), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(u, v), Size = UDim2.fromOffset(7, 7), Visible = false, ZIndex = 5, Parent = mapFrame }) :: Frame
		UIUtil.corner(dot, 4)
		UIUtil.new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, Parent = dot })
		local tag = UIUtil.label({ Name = "Label", Text = lm.Name, TextSize = 11, Font = Enum.Font.BuilderSansBold, TextStrokeTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -2), Size = UDim2.fromOffset(140, 12), Visible = false, ZIndex = 6, Parent = dot })
		landmarkDots[lm.Id] = dot
		_ = tag
	end
	-- you
	playerDot = UIUtil.new("Frame", { Name = "You", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14), ZIndex = 8, Parent = mapFrame }) :: Frame
	UIUtil.label({ Text = "▲", TextSize = 14, Font = Enum.Font.BuilderSansBold, TextColor3 = Color3.fromRGB(80, 220, 255), TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 8, Parent = playerDot })
	UIUtil.label({ Name = "Hint", Text = "[M] MAP", TextSize = 10, Font = Enum.Font.BuilderSansBold, TextColor3 = Color3.fromRGB(220, 235, 210), TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -4, 1, -2), Size = UDim2.fromOffset(60, 12), ZIndex = 9, Parent = mapFrame })
	mapFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(layoutLines)
	layoutLines()
end

local function refreshLandmarks()
	local data = DataController:Get()
	local found = if data then (data :: any).Landmarks or {} else {}
	for id, dot in landmarkDots do
		local on = found[id] == true or J.Minimap.ShowUndiscovered
		dot.Visible = on
		local label = dot:FindFirstChild("Label") :: TextLabel?
		if label then
			label.Visible = on and big
		end
	end
end

local function setBig(on: boolean)
	big = on
	local px = J.Minimap.SizePixels
	local ratio = (MAP_BOTTOM_Z - MAP_TOP_Z) / (MAP_MAX_X - MAP_MIN_X)
	if on then
		local h = math.min(workspace.CurrentCamera.ViewportSize.Y - 120, 640)
		mapFrame.AnchorPoint = Vector2.new(0.5, 0.5)
		mapFrame.Position = UDim2.fromScale(0.5, 0.52)
		mapFrame.Size = UDim2.fromOffset(h / ratio, h)
	else
		mapFrame.AnchorPoint = Vector2.new(1, 0)
		mapFrame.Position = UDim2.new(1, -18, 0, 128)
		mapFrame.Size = UDim2.fromOffset(px * 0.6, px * 0.6 * ratio)
	end
	refreshLandmarks()
end

------------------------------------------------------------------------
-- Particles around the camera
------------------------------------------------------------------------

local function buildFx()
	fxPart = Instance.new("Part")
	fxPart.Name = "JungleFx"
	fxPart.Anchored = true
	fxPart.CanCollide = false
	fxPart.CanQuery = false
	fxPart.CanTouch = false
	fxPart.Transparency = 1
	fxPart.Size = Vector3.new(120, 1, 120)
	fxPart.CFrame = CFrame.new(0, -500, 0)
	fxPart.Parent = workspace.CurrentCamera

	fxLow = fxPart:Clone()
	fxLow.Name = "JungleFxLow"
	fxLow.Size = Vector3.new(90, 16, 90)
	fxLow.Parent = workspace.CurrentCamera
	rain = Instance.new("ParticleEmitter")
	rain.Name = "Rain"
	rain.Enabled = false
	rain.Rate = 700
	rain.Lifetime = NumberRange.new(0.7, 0.9)
	rain.Speed = NumberRange.new(80, 95)
	rain.EmissionDirection = Enum.NormalId.Bottom
	rain.Size = NumberSequence.new(0.12)
	rain.Squash = NumberSequence.new(3)
	rain.Color = ColorSequence.new(Color3.fromRGB(200, 220, 235))
	rain.Transparency = NumberSequence.new(0.45)
	rain.LightInfluence = 0.6
	rain.Acceleration = Vector3.new(4, 0, 2)
	rain.Shape = Enum.ParticleEmitterShape.Box
	rain.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	rain.Parent = fxPart

	insects = Instance.new("ParticleEmitter")
	insects.Name = "Insects"
	insects.Enabled = false
	insects.Rate = 10
	insects.Lifetime = NumberRange.new(4, 7)
	insects.Speed = NumberRange.new(0.5, 2)
	insects.SpreadAngle = Vector2.new(180, 180)
	insects.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.2, 0.18), NumberSequenceKeypoint.new(0.8, 0.18), NumberSequenceKeypoint.new(1, 0) })
	insects.Color = ColorSequence.new(Color3.fromRGB(220, 255, 140))
	insects.LightEmission = 1
	insects.Transparency = NumberSequence.new(0.1)
	insects.RotSpeed = NumberRange.new(-60, 60)
	insects.Acceleration = Vector3.new(0, 0.4, 0)
	insects.Shape = Enum.ParticleEmitterShape.Box
	insects.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	insects.Parent = fxLow

	mist = Instance.new("ParticleEmitter")
	mist.Name = "Mist"
	mist.Enabled = false
	mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
	mist.Rate = 3
	mist.Lifetime = NumberRange.new(10, 16)
	mist.Speed = NumberRange.new(0.5, 1.5)
	mist.SpreadAngle = Vector2.new(180, 10)
	mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 14), NumberSequenceKeypoint.new(1, 30) })
	mist.Color = ColorSequence.new(Color3.fromRGB(215, 230, 215))
	mist.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.86), NumberSequenceKeypoint.new(0.7, 0.86), NumberSequenceKeypoint.new(1, 1) })
	mist.Shape = Enum.ParticleEmitterShape.Box
	mist.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	mist.Parent = fxLow
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

function JungleController:Init()
	local S = J.Sounds
	sounds.Day = makeSound("Day", S.Day, true)
	sounds.Deep = makeSound("Deep", S.Deep, true)
	sounds.Rain = makeSound("Rain", S.Rain, true)
	sounds.Roar = makeSound("Roar", S.Roar, false)
	buildFx()
	buildMap()
end

function JungleController:Start()
	DataController.Changed:Connect(refreshLandmarks)
	refreshLandmarks()
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.M and mapGui.Enabled then
			setBig(not big)
		end
	end)
	local tap = mapFrame:FindFirstChild("Hint")
	_ = tap
	mapFrame.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			setBig(not big) -- tap the map on phones
		end
	end)

	local state = { inWild = false, deep = false, raining = false }
	local S = J.Sounds
	local elapsed = 1
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	RunService.Heartbeat:Connect(function(dt)
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local cam = workspace.CurrentCamera
		local inWild = root ~= nil and Biomes.Contains(J, root.Position)
		-- minimap
		mapGui.Enabled = inWild
		if inWild and root then
			local u, v = toMap(root.Position.X, root.Position.Z)
			playerDot.Position = UDim2.fromScale(u, v)
			local look = cam.CFrame.LookVector
			playerDot.Rotation = math.deg(math.atan2(look.X, -look.Z))
		end
		-- particles follow the camera
		if inWild then
			fxPart.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 34, 0))
			fxLow.CFrame = CFrame.new(cam.CFrame.Position - Vector3.new(0, 3, 0))
		end
		elapsed += dt
		if elapsed < 0.5 then
			return
		end
		elapsed = 0
		local deep = inWild and root ~= nil and root.Position.Z < J.Cliff.Z
		local raining = inWild and workspace:GetAttribute("JungleWeather") == "Rain"
		-- under cover (cave, overhang)? no rain there
		local covered = false
		if raining then
			rayParams.FilterDescendantsInstances = { workspace.Terrain }
			covered = workspace:Raycast(cam.CFrame.Position, Vector3.new(0, 60, 0), rayParams) ~= nil
		end
		rain.Enabled = raining and not covered
		insects.Enabled = inWild and not raining
		insects.Rate = if deep then 16 else 8
		mist.Enabled = inWild and (deep or raining)
		if not inWild then
			fxPart.CFrame = CFrame.new(0, -500, 0)
			fxLow.CFrame = CFrame.new(0, -500, 0)
		end
		if inWild ~= state.inWild or deep ~= state.deep or raining ~= state.raining then
			state.inWild, state.deep, state.raining = inWild, deep, raining
			fade(sounds.Day, if inWild and not deep then S.AmbientVolume else 0)
			fade(sounds.Deep, if inWild and deep then S.AmbientVolume else 0)
			fade(sounds.Rain, if raining then S.RainVolume else 0)
		end
		-- a distant roar now and then
		if inWild and os.clock() >= nextRoar then
			if nextRoar > 0 then
				sounds.Roar.Volume = rng:NextNumber(0.15, 0.3)
				sounds.Roar.PlaybackSpeed = rng:NextNumber(0.85, 1.05)
				sounds.Roar:Play()
			end
			nextRoar = os.clock() + rng:NextNumber(S.RoarEverySeconds[1], S.RoarEverySeconds[2])
		end
	end)
end

return JungleController
