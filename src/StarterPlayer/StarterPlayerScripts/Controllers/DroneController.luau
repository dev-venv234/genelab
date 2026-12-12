--!strict
-- ZETA LABS drones: small decorative quadcopters that patrol the hall and circle inside the arena, for atmosphere only.
-- Everything is local to this player's screen (nothing is networked), non-collidable and cheap: one BulkMoveTo per frame.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Zeta = require(Shared.Config.Zeta)
local GraphicsController = require(script.Parent:WaitForChild("GraphicsController"))

local DroneController = {}
local D = Zeta.Drones
local rng = Random.new()

type Drone = {
	Pos: Vector3,
	Vel: Vector3,
	Target: Vector3,
	Speed: number,
	Kind: string,
	Phase: number,
	Yaw: number,
	Parts: { BasePart }, -- body, belly, armA, armB, rotor1..4, blink
	Folder: Folder,
	BlinkAt: number,
}

local drones: { Drone } = {}
local folder: Folder

local function mk(name: string, size: Vector3, color: Color3, material: Enum.Material, shape: Enum.PartType?, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function buildDrone(): ({ BasePart }, Folder)
	local f = Instance.new("Folder")
	f.Name = "Drone"
	local body = mk("Body", Vector3.new(2.6, 1.4, 2.6), D.Color, Enum.Material.Metal, Enum.PartType.Ball, f)
	local belly = mk("Eye", Vector3.new(1.1, 1.1, 1.1), D.Glow, Enum.Material.Neon, Enum.PartType.Ball, f)
	local armA = mk("ArmA", Vector3.new(6.4, 0.25, 0.4), D.Color, Enum.Material.Metal, nil, f)
	local armB = mk("ArmB", Vector3.new(6.4, 0.25, 0.4), D.Color, Enum.Material.Metal, nil, f)
	local parts: { BasePart } = { body, belly, armA, armB }
	for i = 1, 4 do
		local r = mk("Rotor" .. i, Vector3.new(0.08, 2.4, 2.4), D.Glow, Enum.Material.Neon, Enum.PartType.Cylinder, f)
		r.Transparency = 0.7
		table.insert(parts, r)
	end
	local blink = mk("Blink", Vector3.new(0.5, 0.5, 0.5), Color3.fromRGB(255, 60, 60), Enum.Material.Neon, Enum.PartType.Ball, f)
	table.insert(parts, blink)
	local light = Instance.new("PointLight")
	light.Color = D.Glow
	light.Range = 16
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = belly
	game:GetService("CollectionService"):AddTag(light, "LightDecor")
	f.Parent = folder
	return parts, f
end

local function newTarget(d: Drone)
	if d.Kind == "Hall" then
		local a, b = D.Hall.Min, D.Hall.Max
		-- mostly travel along the hall, wandering a bit sideways and up/down
		local zStep = rng:NextNumber(-170, 170)
		d.Target = Vector3.new(rng:NextNumber(a.X, b.X), rng:NextNumber(a.Y, b.Y), math.clamp(d.Pos.Z + zStep, a.Z, b.Z))
	else
		local A = D.Arena
		local ang = math.atan2(d.Pos.Z - A.Center.Z, d.Pos.X - A.Center.X) + rng:NextNumber(0.5, 1.2)
		local r = rng:NextNumber(A.MinRadius, A.MaxRadius)
		local x = A.Center.X + math.cos(ang) * r
		-- keep clear of the hall wall on the east side
		x = math.min(x, -140)
		d.Target = Vector3.new(x, rng:NextNumber(A.MinY, A.MaxY), A.Center.Z + math.sin(ang) * r)
	end
	d.Speed = rng:NextNumber(D.Speed[1], D.Speed[2])
end

local function spawnDrone(kind: string)
	local parts, f = buildDrone()
	local pos: Vector3
	if kind == "Hall" then
		local a, b = D.Hall.Min, D.Hall.Max
		pos = Vector3.new(rng:NextNumber(a.X, b.X), rng:NextNumber(a.Y, b.Y), rng:NextNumber(a.Z, b.Z))
	else
		local A = D.Arena
		local ang = rng:NextNumber(0, math.pi * 2)
		pos = Vector3.new(math.min(A.Center.X + math.cos(ang) * 62, -140), rng:NextNumber(A.MinY, A.MaxY), A.Center.Z + math.sin(ang) * 62)
	end
	local d: Drone = { Pos = pos, Vel = Vector3.zero, Target = pos, Speed = 18, Kind = kind, Phase = rng:NextNumber(0, 10), Yaw = 0, Parts = parts, Folder = f, BlinkAt = 0 }
	newTarget(d)
	table.insert(drones, d)
end

local frameParts: { BasePart } = {}
local frameCFs: { CFrame } = {}

local function step(dt: number, now: number)
	local cam = workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else Vector3.zero
	table.clear(frameParts)
	table.clear(frameCFs)
	for _, d in drones do
		local far = (d.Pos - camPos).Magnitude > D.ActiveDistance
		if not far then
			-- steer toward the waypoint, speed-limited, smooth
			local to = d.Target - d.Pos
			if to.Magnitude < 6 then
				newTarget(d)
				to = d.Target - d.Pos
			end
			local desired = to.Unit * d.Speed
			d.Vel = d.Vel:Lerp(desired, math.clamp(dt * D.TurnRate, 0, 1))
			d.Pos += d.Vel * dt
			local flat = Vector3.new(d.Vel.X, 0, d.Vel.Z)
			if flat.Magnitude > 1 then
				local want = math.atan2(-flat.X, -flat.Z)
				local diff = (want - d.Yaw + math.pi) % (math.pi * 2) - math.pi
				d.Yaw += diff * math.clamp(dt * 3, 0, 1)
			end
			local bob = math.sin(now * 2.2 + d.Phase) * D.BobHeight
			local tilt = math.clamp(flat.Magnitude / 40, 0, 0.35)
			local base = CFrame.new(d.Pos + Vector3.new(0, bob, 0)) * CFrame.Angles(0, d.Yaw, 0) * CFrame.Angles(-tilt, 0, 0)
			local spin = now * D.RotorSpin + d.Phase
			local armA = base * CFrame.Angles(0, math.rad(45), 0)
			local armB = base * CFrame.Angles(0, math.rad(-45), 0)
			local p = d.Parts
			table.insert(frameParts, p[1]); table.insert(frameCFs, base)
			table.insert(frameParts, p[2]); table.insert(frameCFs, base * CFrame.new(0, -0.8, 0))
			table.insert(frameParts, p[3]); table.insert(frameCFs, armA * CFrame.new(0, 0.2, 0))
			table.insert(frameParts, p[4]); table.insert(frameCFs, armB * CFrame.new(0, 0.2, 0))
			local ends = { armA * CFrame.new(3.2, 0.5, 0), armA * CFrame.new(-3.2, 0.5, 0), armB * CFrame.new(3.2, 0.5, 0), armB * CFrame.new(-3.2, 0.5, 0) }
			for i = 1, 4 do
				table.insert(frameParts, p[4 + i])
				-- rotor discs lie flat; Cylinder axis is X, so turn it upright first, then spin
				table.insert(frameCFs, ends[i] * CFrame.Angles(0, 0, math.rad(90)) * CFrame.Angles(spin * (if i % 2 == 0 then 1 else -1), 0, 0))
			end
			table.insert(frameParts, p[9]); table.insert(frameCFs, base * CFrame.new(0, 0.9, 0.4))
			local blink = p[9]
			blink.Transparency = if math.floor(now * 1.5 + d.Phase) % 2 == 0 then 0 else 1
		end
		d.Folder.Parent = if far then nil else folder
	end
	if #frameParts > 0 then
		workspace:BulkMoveTo(frameParts, frameCFs, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function DroneController:Init() end

function DroneController:Start()
	folder = Instance.new("Folder")
	folder.Name = "ZetaDrones"
	folder.Parent = workspace
	local phone = GraphicsController:Get().Mode == "Phone"
	local hall = if phone then D.PhoneHallCount else D.HallCount
	local arena = if phone then D.PhoneArenaCount else D.ArenaCount
	for _ = 1, hall do
		spawnDrone("Hall")
	end
	for _ = 1, arena do
		spawnDrone("Arena")
	end
	local clock = 0
	RunService.Heartbeat:Connect(function(dt)
		clock += dt
		step(math.min(dt, 0.1), clock)
	end)
end

return DroneController
