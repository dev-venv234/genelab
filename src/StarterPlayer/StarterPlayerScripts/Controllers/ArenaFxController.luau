--!strict
-- Arena crowd + win celebration (Arena Expansion, stage 4). All cosmetic, all client-side:
--  * the crowd ambience: louder with more spectators, swells when a fight is on, and reacts to big hits
--  * the celebration: confetti over the floor and spotlight beams on the winner
-- The server only publishes counters on workspace.ArenaLive (Stadium_Pulse, Stadium_Celebrate, winner position).
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Balance = require(Config:WaitForChild("Balance"))
local Graphics = require(Config:WaitForChild("Graphics"))

local ArenaFxController = {}
local localPlayer = Players.LocalPlayer
local C = Balance.Arena.Crowd
local CEL = Balance.Arena.Celebration

local live: Folder
local loop: Sound, gasp: Sound, cheer: Sound
local pulseBoost = 0
local lastPulse = 0
local lastCelebrate = 0

local function makeSound(name: string, id: string, looped: boolean, volume: number): Sound
	local s = Instance.new("Sound")
	s.Name = "Arena" .. name
	s.SoundId = id
	s.Looped = looped
	s.Volume = volume
	s.SoundGroup = SoundService:FindFirstChild(Graphics.AmbientSoundGroup) :: SoundGroup?
	s.Parent = SoundService
	return s
end

local function arenaCenter(): Vector3?
	local hall = workspace:FindFirstChild("Hall")
	local stadium = hall and hall:FindFirstChild("Stadium")
	local arena = stadium and stadium:FindFirstChild("Arena")
	return if arena then (arena :: Model):GetPivot().Position else nil
end

local function spectatorCount(): number
	local n = 0
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("SpectateMode") ~= nil then
			n += 1
		end
	end
	return n
end

------------------------------------------------------------------------
-- Celebration
------------------------------------------------------------------------

local function confetti(center: Vector3)
	local anchor = Instance.new("Part")
	anchor.Name = "ConfettiAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(70, 1, 70)
	anchor.Position = center + Vector3.new(0, 46, 0)
	anchor.Parent = workspace
	local emitters: { ParticleEmitter } = {}
	for _, color in CEL.Colors do
		local e = Instance.new("ParticleEmitter")
		e.Rate = 0
		e.Lifetime = NumberRange.new(4, 6.5)
		e.Speed = NumberRange.new(2, 12)
		e.EmissionDirection = Enum.NormalId.Bottom
		e.SpreadAngle = Vector2.new(35, 35)
		e.Size = NumberSequence.new(0.7)
		e.Color = ColorSequence.new(color)
		e.LightEmission = 0.35
		e.RotSpeed = NumberRange.new(-260, 260)
		e.Rotation = NumberRange.new(0, 360)
		e.Acceleration = Vector3.new(0, -14, 0)
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 1) })
		e.Shape = Enum.ParticleEmitterShape.Box
		e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		e.Parent = anchor
		table.insert(emitters, e)
	end
	local scale = 1
	local ok, GC = pcall(function()
		return require(script.Parent:WaitForChild("GraphicsController"))
		end)
	if ok then
		scale = GC:ParticleScale()
	end
	task.spawn(function()
		for _ = 1, CEL.ConfettiBursts do
			for _, e in emitters do
				e:Emit(math.max(4, math.floor(CEL.ConfettiPerBurst * scale / #emitters)))
			end
			task.wait(CEL.Seconds / CEL.ConfettiBursts * 0.6)
		end
	end)
	Debris:AddItem(anchor, CEL.Seconds + 8)
end

local function beams(winnerPos: Vector3)
	local folder = Instance.new("Folder")
	folder.Name = "CelebrationBeams"
	folder.Parent = workspace
	local hall = workspace:FindFirstChild("Hall")
	local stadium = hall and hall:FindFirstChild("Stadium")
	local towers = stadium and stadium:FindFirstChild("Colosseum") and stadium.Colosseum:FindFirstChild("Floodlights")
	local lamps: { BasePart } = {}
	if towers then
		for _, d in towers:GetChildren() do
			if d.Name == "LampBox" and d:IsA("BasePart") then
				table.insert(lamps, d)
			end
		end
	end
	local made: { { Part: BasePart, From: Vector3 } } = {}
	for i = 1, math.min(CEL.BeamCount, #lamps) do
		local from = lamps[(i - 1) * math.max(1, #lamps // CEL.BeamCount) + 1].Position
		local to = winnerPos + Vector3.new(0, 2, 0)
		local len = (to - from).Magnitude
		local beam = Instance.new("Part")
		beam.Name = "Beam"
		beam.Anchored = true
		beam.CanCollide = false
		beam.CanQuery = false
		beam.CanTouch = false
		beam.CastShadow = false
		beam.Material = Enum.Material.Neon
		beam.Color = CEL.Colors[(i - 1) % #CEL.Colors + 1]
		beam.Transparency = 0.72
		beam.Size = Vector3.new(1.4, 1.4, len)
		beam.CFrame = CFrame.lookAt((from + to) / 2, to)
		beam.Parent = folder
		table.insert(made, { Part = beam, From = from })
	end
	-- a pool of light under the winner
	local pool = Instance.new("Part")
	pool.Name = "WinnerPool"
	pool.Shape = Enum.PartType.Cylinder
	pool.Anchored = true
	pool.CanCollide = false
	pool.CanQuery = false
	pool.CanTouch = false
	pool.Material = Enum.Material.Neon
	pool.Color = Color3.fromRGB(255, 240, 170)
	pool.Transparency = 0.6
	pool.Size = Vector3.new(0.3, 16, 16)
	pool.CFrame = CFrame.new(winnerPos.X, winnerPos.Y - 1.8, winnerPos.Z) * CFrame.Angles(0, 0, math.pi / 2)
	pool.Parent = folder
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 240, 180)
	light.Range = 40
	light.Brightness = 3
	light.Parent = pool
	-- sweep + fade over the celebration
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < CEL.Seconds and folder.Parent do
			local k = (os.clock() - t0) / CEL.Seconds
			pool.Transparency = 0.45 + 0.15 * math.sin(os.clock() * 6) + 0.4 * math.max(0, k - 0.8) / 0.2
			for i, b in made do
				local sway = Vector3.new(math.sin(os.clock() * 1.6 + i) * 9, 0, math.cos(os.clock() * 1.3 + i * 1.7) * 9) * (1 - k)
				local to = winnerPos + Vector3.new(0, 2, 0) + sway
				local len = (to - b.From).Magnitude
				b.Part.Size = Vector3.new(1.4, 1.4, len)
				b.Part.CFrame = CFrame.lookAt((b.From + to) / 2, to)
				b.Part.Transparency = 0.72 + 0.28 * math.max(0, k - 0.75) / 0.25
			end
			task.wait(0.05)
		end
		folder:Destroy()
	end)
end

local function celebrate()
	local center = arenaCenter()
	if not center then
		return
	end
	local pos = live:GetAttribute("Stadium_WinnerPos")
	local winnerPos: Vector3 = if typeof(pos) == "Vector3" then pos else center
	confetti(center)
	beams(winnerPos)
	cheer.Volume = CEL.CheerVolume
	cheer:Play()
end

------------------------------------------------------------------------
-- Crowd
------------------------------------------------------------------------

local function nearStadium(): boolean
	if localPlayer:GetAttribute("SpectateMode") ~= nil then
		return true
	end
	local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local center = arenaCenter()
	return root ~= nil and center ~= nil and (root.Position - center).Magnitude < C.NearDistance
end

function ArenaFxController:Init()
	loop = makeSound("CrowdLoop", C.Loop, true, 0)
	gasp = makeSound("CrowdGasp", C.Gasp, false, C.ReactVolume)
	cheer = makeSound("CrowdCheer", C.Cheer, false, CEL.CheerVolume)
end

function ArenaFxController:Start()
	live = workspace:WaitForChild("ArenaLive") :: Folder
	lastPulse = (live:GetAttribute("Stadium_Pulse") :: number?) or 0
	lastCelebrate = (live:GetAttribute("Stadium_Celebrate") :: number?) or 0
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		pulseBoost = math.max(0, pulseBoost - dt * C.PulseBoost / C.PulseSeconds)
		acc += dt
		if acc < 0.2 then
			return
		end
		acc = 0
		local near = nearStadium()
		local fighting = live:GetAttribute("Stadium_Active") == true
		local target = 0
		if near then
			target = C.BaseVolume + spectatorCount() * C.PerSpectator + (if fighting then C.ActiveBoost else 0) + pulseBoost
			target = math.min(C.MaxVolume + C.PulseBoost, target)
		end
		if target > 0 and not loop.IsPlaying then
			loop:Play()
		end
		loop.Volume += (target - loop.Volume) * 0.35
		if target == 0 and loop.IsPlaying and loop.Volume < 0.01 then
			loop:Pause()
		end
		-- big hit?
		local pulse = (live:GetAttribute("Stadium_Pulse") :: number?) or 0
		if pulse ~= lastPulse then
			lastPulse = pulse
			if near then
				pulseBoost = C.PulseBoost
				gasp:Play()
			end
		end
		-- winner?
		local cel = (live:GetAttribute("Stadium_Celebrate") :: number?) or 0
		if cel ~= lastCelebrate then
			lastCelebrate = cel
			if near then
				pulseBoost = C.PulseBoost
				celebrate()
			end
		end
	end)
end

return ArenaFxController
