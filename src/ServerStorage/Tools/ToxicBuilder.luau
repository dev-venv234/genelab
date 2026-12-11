--!nocheck
-- BUILD TOOL (edit time only): the Toxic Quarantine Zone city, pools, decon showers, landmarks, walls.
local CS = game:GetService("CollectionService")
local K = require(script.Parent:WaitForChild("JungleKit"))
local B = require(game.ReplicatedStorage.Shared.Config.Biomes:Clone()).Toxic

local M = {}
local rng = Random.new(5055)
local MID = B.MidX
local G = B.City
local TOX = Color3.fromRGB(130, 255, 60)
local STEEL = Color3.fromRGB(86, 90, 98)
local CONCRETE = { Color3.fromRGB(120, 122, 128), Color3.fromRGB(98, 100, 108), Color3.fromRGB(138, 134, 126), Color3.fromRGB(84, 88, 96) }
local RUST = { Color3.fromRGB(120, 72, 52), Color3.fromRGB(88, 90, 94), Color3.fromRGB(70, 82, 70), Color3.fromRGB(140, 130, 90), Color3.fromRGB(60, 64, 70) }

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
local function ground(x, z)
	params.FilterDescendantsInstances = { workspace.Terrain }
	return workspace:Raycast(Vector3.new(x, B.Bounds.Ceiling, z), Vector3.new(0, -500, 0), params)
end
local function flat(hit) return hit and hit.Normal.Y > 0.85 and hit.Material ~= Enum.Material.Mud end

local function onStreet(x, z)
	local ux = (x - (MID - 500)) % G.Block
	local uz = (G.FirstZ - z) % G.Block
	return ux < G.Street or uz < G.Street
end

local function root()
	local r = workspace:FindFirstChild("Toxic")
	if r then r:Destroy() end
	r = Instance.new("Folder"); r.Name = "Toxic"; r.Parent = workspace
	for _, n in { "Landmarks", "City", "Streets", "Pools", "Decon" } do
		local f = Instance.new("Folder"); f.Name = n; f.Parent = r
	end
	return r
end

local function lm(parent, id, name)
	local m = Instance.new("Model")
	m.Name = id
	m:SetAttribute("LandmarkId", id)
	m:SetAttribute("LandmarkName", name)
	CS:AddTag(m, "Landmark")
	m.Parent = parent
	return m
end

local function nearAny(x, z, list, pad)
	for _, p in list do
		local c = p.Center or p.Position
		if math.sqrt((x - c.X) ^ 2 + (z - c.Z) ^ 2) < p.Radius + pad then return true end
	end
	return false
end

local function building(parent, x, z, zone)
	local hit = ground(x, z)
	if not flat(hit) then return 0 end
	local p = hit.Position
	local w, d = rng:NextNumber(34, 66), rng:NextNumber(34, 66)
	local hmax = ({ Perimeter = 24, City = 105, Hospital = 55, Core = 30 })[zone] or 40
	local h = rng:NextNumber(14, hmax)
	local col = CONCRETE[rng:NextInteger(1, #CONCRETE)]
	local n = 0
	local yaw = rng:NextNumber(-0.06, 0.06)
	local collapsed = rng:NextNumber() < 0.28
	local cf = CFrame.new(p + Vector3.new(0, h / 2 - 0.5, 0)) * CFrame.Angles(0, yaw, 0)
	K.P(parent, "Tower", Vector3.new(w, h, d), cf, col, Enum.Material.Concrete); n += 1
	if collapsed then
		-- sheared-off top slumped to the side + rubble
		local top = K.P(parent, "BrokenTop", Vector3.new(w * 0.8, h * 0.25, d * 0.8), cf * CFrame.new(w * 0.35, h * 0.5 + 2, 0) * CFrame.Angles(0, 0, rng:NextNumber(0.35, 0.7)), col, Enum.Material.Concrete)
		n += 1
		for _ = 1, 4 do
			K.P(parent, "Rubble", Vector3.new(rng:NextNumber(3, 9), rng:NextNumber(2, 6), rng:NextNumber(3, 9)), CFrame.new(p + Vector3.new(rng:NextNumber(-w, w) * 0.8, 1.5, rng:NextNumber(-d, d) * 0.8)) * CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 6), rng:NextNumber(-0.5, 0.5)), col, Enum.Material.Slate, { CanCollide = false })
			n += 1
		end
	end
	-- dark window bands (a few still lit a sickly yellow)
	for i = 1, math.floor(h / 14) do
		local lit = rng:NextNumber() < 0.1
		K.P(parent, "Windows", Vector3.new(w + 0.2, 2.4, d + 0.2), cf * CFrame.new(0, -h / 2 + i * 12 + 4, 0), if lit then Color3.fromRGB(220, 220, 90) else Color3.fromRGB(24, 28, 34), if lit then Enum.Material.Neon else Enum.Material.Glass, { CanCollide = false, Transparency = if lit then 0.35 else 0.15, Tag = "DetailMed" })
		n += 1
		if i >= 4 then break end
	end
	return n
end

local function car(parent, x, z)
	local hit = ground(x, z)
	if not flat(hit) then return false end
	local yaw = if rng:NextNumber() < 0.5 then 0 else math.pi / 2
	yaw += rng:NextNumber(-0.35, 0.35)
	local cf = CFrame.new(hit.Position + Vector3.new(0, 1.2, 0)) * CFrame.Angles(0, yaw, rng:NextNumber(-0.04, 0.04))
	local col = RUST[rng:NextInteger(1, #RUST)]
	K.P(parent, "Car", Vector3.new(4.2, 1.9, 9.4), cf, col, Enum.Material.Metal)
	K.P(parent, "Cabin", Vector3.new(3.6, 1.6, 4.6), cf * CFrame.new(0, 1.6, 0.4), Color3.fromRGB(30, 36, 44), Enum.Material.Glass, { CanCollide = false, Transparency = 0.2 })
	return true
end

local function pool(parent, center, radius)
	local hit = ground(center.X, center.Z)
	if not hit then return end
	local disc = K.P(parent, "ToxicPool", Vector3.new(0.4, radius * 2, radius * 2), CFrame.new(hit.Position + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.pi / 2), TOX, Enum.Material.Neon, { CanCollide = false, Transparency = 0.4, CastShadow = false })
	disc.Shape = Enum.PartType.Cylinder
	K.Light(disc, TOX, math.min(70, radius * 2.2), 2)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/smoke_main.dds"; e.Rate = math.clamp(radius / 5, 2, 8); e.Lifetime = NumberRange.new(4, 7); e.Speed = NumberRange.new(1, 3)
	e.EmissionDirection = Enum.NormalId.Right; e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 9) })
	e.Color = ColorSequence.new(Color3.fromRGB(150, 255, 90)); e.LightEmission = 0.6
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1) }); e.Parent = disc
end

local function shower(parent, pos)
	local hit = ground(pos.X, pos.Z)
	if not hit then return end
	local p = hit.Position
	local m = Instance.new("Model"); m.Name = "DeconShower"; m.Parent = parent
	for _, s in { -1, 1 } do
		for _, t in { -1, 1 } do
			K.P(m, "Post", Vector3.new(0.8, 14, 0.8), CFrame.new(p + Vector3.new(s * 6, 7, t * 6)), Color3.fromRGB(210, 214, 220), Enum.Material.Metal)
		end
	end
	K.P(m, "Roof", Vector3.new(13, 0.8, 13), CFrame.new(p + Vector3.new(0, 14.4, 0)), Color3.fromRGB(230, 232, 236), Enum.Material.Metal)
	local head = K.P(m, "Head", Vector3.new(4, 0.6, 4), CFrame.new(p + Vector3.new(0, 13.6, 0)), Color3.fromRGB(150, 220, 255), Enum.Material.Neon, { CanCollide = false })
	K.Light(head, Color3.fromRGB(150, 220, 255), 40, 2)
	local e = Instance.new("ParticleEmitter")
	e.Rate = 160; e.Lifetime = NumberRange.new(0.8, 1.1); e.Speed = NumberRange.new(14, 18); e.EmissionDirection = Enum.NormalId.Bottom
	e.SpreadAngle = Vector2.new(18, 18); e.Size = NumberSequence.new(0.35); e.Color = ColorSequence.new(Color3.fromRGB(190, 235, 255))
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) }); e.LightEmission = 0.5; e.Parent = head
	K.Sign(m, CFrame.new(p + Vector3.new(0, 17.5, -6.4)) * CFrame.Angles(0, math.pi, 0), 12, 2.6, { "DECON", "STAND HERE" }, Color3.fromRGB(150, 230, 255), Color3.fromRGB(14, 28, 36))
	local trig = K.P(m, "DeconZone", Vector3.new(1, 1, 1), CFrame.new(p + Vector3.new(0, 4, 0)), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 1 })
	trig:SetAttribute("Radius", B.DeconRadius)
	CS:AddTag(trig, "DeconShower")
end

function M.Build()
	local r = root()
	local city, streets, pools, decon, lms = r.City, r.Streets, r.Pools, r.Decon, r.Landmarks

	-- 1. pools + decon showers
	for _, p in B.ToxicPools do pool(pools, p.Center, p.Radius) end
	for _, s in B.DeconStations do shower(decon, s) end

	-- 2. the city: one structure per plot (skipping pools, pit, landmark ground)
	local skip = {}
	for _, p in B.ToxicPools do table.insert(skip, p) end
	table.insert(skip, { Center = B.Pit.Center, Radius = B.Pit.Radius + 40 })
	for _, l in B.Landmarks do table.insert(skip, { Center = l.Position, Radius = l.Radius * 0.7 }) end
	local nB = 0
	for i = 0, 8 do
		for j = 0, 17 do
			local x = (MID - 500) + i * G.Block + G.Street + (G.Block - G.Street) / 2
			local z = G.FirstZ - (j * G.Block + G.Street + (G.Block - G.Street) / 2)
			if z < B.Bounds.MinZ + 60 or z > B.Bounds.MaxZ - 60 or math.abs(x - MID) > 440 then continue end
			if nearAny(x, z, skip, 30) then continue end
			local zone = nil
			for _, zz in B.Zones do if z <= zz.ZStart + 5 and z >= zz.ZEnd - 5 then zone = zz.Name end end
			if zone == "Perimeter" and rng:NextNumber() < 0.5 then continue end -- the perimeter is mostly open ground and tents
			nB += building(city, x, z, zone or "City")
		end
		task.wait()
	end

	-- 3. cars, overgrowth, barriers on the streets
	local nCar, nBush = 0, 0
	for _ = 1, 700 do
		local x, z = MID + rng:NextNumber(-440, 440), rng:NextNumber(B.Bounds.MinZ + 60, B.Bounds.MaxZ - 60)
		if onStreet(x, z) and not nearAny(x, z, B.ToxicPools, 6) and not nearAny(x, z, { { Center = B.Pit.Center, Radius = B.Pit.Radius + 14 } }, 0) then
			if nCar < 300 and car(streets, x, z) then nCar += 1 end
		end
	end
	for _ = 1, 420 do
		local x, z = MID + rng:NextNumber(-460, 460), rng:NextNumber(B.Bounds.MinZ + 40, B.Bounds.MaxZ - 40)
		local hit = ground(x, z)
		if flat(hit) and not nearAny(x, z, B.ToxicPools, 4) then
			local s = rng:NextNumber(3, 8)
			K.P(streets, "Overgrowth", Vector3.new(s, s * 0.7, s), CFrame.new(hit.Position + Vector3.new(0, s * 0.25, 0)), Color3.fromRGB(70, rng:NextInteger(110, 150), 56), Enum.Material.LeafyGrass, { CanCollide = false, Shape = Enum.PartType.Ball, Tag = "FoliageExtra" })
			nBush += 1
		end
	end
	for _ = 1, 40 do -- barricades + biohazard tape
		local x, z = MID + rng:NextNumber(-420, 420), rng:NextNumber(B.Bounds.MinZ + 60, B.Bounds.MaxZ - 60)
		local hit = ground(x, z)
		if flat(hit) and onStreet(x, z) and not nearAny(x, z, B.ToxicPools, 6) and not nearAny(x, z, { { Center = B.Pit.Center, Radius = B.Pit.Radius + 14 } }, 0) then
			local yaw = rng:NextNumber(0, 3.14)
			for k = -1, 1 do
				K.P(streets, "Barrier", Vector3.new(6, 3, 1.6), CFrame.new(hit.Position + Vector3.new(0, 1.5, 0)) * CFrame.Angles(0, yaw, 0) * CFrame.new(k * 7, 0, 0), Color3.fromRGB(150, 150, 154), Enum.Material.Concrete)
			end
			K.P(streets, "Tape", Vector3.new(22, 0.3, 0.1), CFrame.new(hit.Position + Vector3.new(0, 2.6, 0)) * CFrame.Angles(0, yaw, 0), Color3.fromRGB(255, 215, 40), Enum.Material.Neon, { CanCollide = false, Tag = "DetailMed" })
		end
	end

	-- 4. boundary walls + ceiling
	local b = B.Bounds
	local function wall(name, size, pos)
		K.P(r, name, size, CFrame.new(pos), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { Transparency = 1, CanQuery = false })
	end
	wall("EdgeWallW", Vector3.new(4, b.Ceiling * 2, 1900), Vector3.new(b.MinX - 2, b.Ceiling / 2, (b.MinZ + b.MaxZ) / 2))
	wall("EdgeWallE", Vector3.new(4, b.Ceiling * 2, 1900), Vector3.new(b.MaxX + 2, b.Ceiling / 2, (b.MinZ + b.MaxZ) / 2))
	wall("EndWall", Vector3.new(1100, b.Ceiling * 2, 4), Vector3.new(MID, b.Ceiling / 2, b.MinZ - 2))
	wall("SouthWall", Vector3.new(1100, b.Ceiling * 2, 4), Vector3.new(MID, b.Ceiling / 2, b.MaxZ + 2))
	wall("Ceiling", Vector3.new(1100, 4, 1900), Vector3.new(MID, b.Ceiling, (b.MinZ + b.MaxZ) / 2))

	-- 5. LANDMARKS
	local function at(id) for _, l in B.Landmarks do if l.Id == id then return l end end end
	local function pos(l) return ground(l.Position.X, l.Position.Z).Position end

	do -- quarantine wall + checkpoint
		local l = at("x_wall"); local m = lm(lms, l.Id, l.Name)
		local z = l.Position.Z
		local gy = ground(MID, z).Position.Y
		for _, seg in { { MID - 280, 240 }, { MID + 280, 240 } } do
			K.P(m, "Wall", Vector3.new(seg[2] * 2 - 20, 26, 4), CFrame.new(seg[1] + (if seg[1] < MID then -10 else 10), gy + 13, z), Color3.fromRGB(150, 150, 156), Enum.Material.Concrete)
		end
		-- the wall spans the playable width; the gate gap is 30 wide at MID
		for _, s in { -1, 1 } do
			K.P(m, "GateTower", Vector3.new(10, 34, 10), CFrame.new(MID + s * 24, gy + 17, z), Color3.fromRGB(96, 100, 108), Enum.Material.Concrete)
			local lamp = K.P(m, "Floodlight", Vector3.new(4, 1.2, 4), CFrame.new(MID + s * 24, gy + 35, z), Color3.fromRGB(255, 250, 220), Enum.Material.Neon, { CanCollide = false })
			K.Light(lamp, Color3.fromRGB(255, 245, 210), 60, 3)
		end
		K.P(m, "GateBeam", Vector3.new(58, 4, 6), CFrame.new(MID, gy + 22, z), Color3.fromRGB(80, 84, 92), Enum.Material.Metal)
		K.Sign(m, CFrame.new(MID, gy + 12, z + 3.5), 26, 5, { "QUARANTINE ZONE", "NO RETURN WITHOUT DECON" }, Color3.fromRGB(255, 215, 40), Color3.fromRGB(34, 30, 20))
		K.P(m, "Booth", Vector3.new(8, 8, 8), CFrame.new(MID + 14, gy + 4, z + 10), Color3.fromRGB(170, 172, 176), Enum.Material.Metal)
		K.P(m, "Boom", Vector3.new(14, 0.8, 0.8), CFrame.new(MID - 6, gy + 7, z + 10) * CFrame.Angles(0, 0, 0.7), Color3.fromRGB(220, 60, 50), Enum.Material.Metal, { CanCollide = false })
	end
	do -- abandoned military camp
		local l = at("x_camp"); local m = lm(lms, l.Id, l.Name)
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2
			local hit = ground(l.Position.X + math.cos(a) * 24, l.Position.Z + math.sin(a) * 24)
			if hit then
				local tent = K.P(m, "Tent", Vector3.new(7, 7, 10), CFrame.new(hit.Position + Vector3.new(0, 3, 0)) * CFrame.Angles(0, a + 1.57, math.rad(45)), Color3.fromRGB(86, 96, 70), Enum.Material.Fabric)
				tent.Size = Vector3.new(6, 6, 10)
			end
		end
		local c = pos(l)
		for i = 1, 5 do K.Crate(m, CFrame.new(c + Vector3.new(rng:NextNumber(-8, 8), 0.5, rng:NextNumber(-8, 8))), 3.4) end
		K.Sign(m, CFrame.new(c + Vector3.new(0, 5, 0)), 14, 3, { "CAMP ECHO", "ABANDONED" }, Color3.fromRGB(240, 230, 150), Color3.fromRGB(40, 46, 34))
	end
	do -- fallen skyscraper: a huge tower lying across the street, windows facing up
		local l = at("x_tower"); local m = lm(lms, l.Id, l.Name); local c = pos(l)
		local cf = CFrame.new(c + Vector3.new(0, 11, 0)) * CFrame.Angles(0, 0.4, 0.12)
		K.P(m, "FallenTower", Vector3.new(26, 24, 130), cf, Color3.fromRGB(110, 112, 120), Enum.Material.Concrete)
		for i = 1, 7 do
			K.P(m, "Windows", Vector3.new(26.2, 3, 8), cf * CFrame.new(0, 3, -50 + i * 14), Color3.fromRGB(24, 28, 34), Enum.Material.Glass, { CanCollide = false, Transparency = 0.15 })
		end
		for i = 1, 6 do
			K.P(m, "Rubble", Vector3.new(rng:NextNumber(5, 12), rng:NextNumber(3, 7), rng:NextNumber(5, 12)), CFrame.new(c + Vector3.new(rng:NextNumber(-30, 30), 2, rng:NextNumber(-60, 60))) * CFrame.Angles(rng:NextNumber(-0.5, 0.5), rng:NextNumber(0, 6), 0), Color3.fromRGB(100, 102, 108), Enum.Material.Slate, { CanCollide = false })
		end
	end
	do -- the Green Lake: railing + sign on the shore
		local l = at("x_lake"); local m = lm(lms, l.Id, l.Name)
		local c = ground(l.Position.X, l.Position.Z - 70)
		if c then K.Sign(m, CFrame.new(c.Position + Vector3.new(0, 5, 0)), 16, 3.2, { "DANGER", "TOXIC WATER" }, Color3.fromRGB(150, 255, 70), Color3.fromRGB(26, 36, 20)) end
	end
	do -- overgrown plaza: a dry fountain, benches, wild growth
		local l = at("x_plaza"); local m = lm(lms, l.Id, l.Name); local c = pos(l)
		local f = K.P(m, "Fountain", Vector3.new(2.4, 16, 16), CFrame.new(c + Vector3.new(0, 1.2, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(150, 150, 156), Enum.Material.Concrete)
		f.Shape = Enum.PartType.Cylinder
		K.P(m, "Spire", Vector3.new(2, 10, 2), CFrame.new(c + Vector3.new(0, 7, 0)), Color3.fromRGB(150, 150, 156), Enum.Material.Concrete)
		for i = 1, 5 do
			local a = i / 5 * math.pi * 2
			K.P(m, "Bench", Vector3.new(5, 1.4, 1.6), CFrame.new(c + Vector3.new(math.cos(a) * 18, 1, math.sin(a) * 18)) * CFrame.Angles(0, a, 0), Color3.fromRGB(96, 70, 50), Enum.Material.Wood, { CanCollide = false })
		end
		for i = 1, 14 do
			local a, d = rng:NextNumber(0, 6.28), rng:NextNumber(6, 30)
			local hit = ground(l.Position.X + math.cos(a) * d, l.Position.Z + math.sin(a) * d)
			if hit then local s = rng:NextNumber(4, 9); K.P(m, "Growth", Vector3.new(s, s, s), CFrame.new(hit.Position + Vector3.new(0, s / 3, 0)), Color3.fromRGB(60, 140, 60), Enum.Material.LeafyGrass, { CanCollide = false, Shape = Enum.PartType.Ball }) end
		end
	end
	do -- St. Mercy Hospital
		local l = at("x_hospital"); local m = lm(lms, l.Id, l.Name); local c = pos(l)
		local body = CFrame.new(c + Vector3.new(0, 17, 0))
		K.P(m, "Hospital", Vector3.new(96, 34, 56), body, Color3.fromRGB(190, 192, 196), Enum.Material.Concrete)
		K.P(m, "Wing", Vector3.new(30, 26, 60), body * CFrame.new(-60, -4, 0) * CFrame.Angles(0, 0.05, 0.04), Color3.fromRGB(170, 172, 178), Enum.Material.Concrete)
		for i = 1, 3 do
			for j = -4, 4 do
				local lit = rng:NextNumber() < 0.12
				K.P(m, "Window", Vector3.new(5, 4, 0.4), body * CFrame.new(j * 10, -10 + i * 9, -28.2), if lit then Color3.fromRGB(220, 230, 120) else Color3.fromRGB(26, 30, 36), if lit then Enum.Material.Neon else Enum.Material.Glass, { CanCollide = false, Tag = "DetailMed" })
			end
		end
		local cross = K.P(m, "Cross", Vector3.new(14, 14, 1), body * CFrame.new(0, 24, -28.6), Color3.fromRGB(180, 40, 40), Enum.Material.Neon, { CanCollide = false, Transparency = 0.3 })
		K.P(m, "CrossBar", Vector3.new(4, 14, 1.1), body * CFrame.new(0, 24, -28.7), Color3.fromRGB(235, 235, 235), Enum.Material.Neon, { CanCollide = false, Transparency = 0.3 })
		K.Light(cross, Color3.fromRGB(255, 80, 80), 50, 1.5)
		K.Sign(m, CFrame.new(c + Vector3.new(0, 7, -29)) * CFrame.Angles(0, math.pi, 0), 20, 3.4, { "ST. MERCY HOSPITAL", "EMERGENCY" }, Color3.fromRGB(240, 240, 240), Color3.fromRGB(30, 60, 90))
		for i = 1, 4 do car(m, c.X - 30 + i * 12, c.Z - 44) end
	end
	do -- outbreak origin facility: glowing tanks
		local l = at("x_facility"); local m = lm(lms, l.Id, l.Name); local c = pos(l)
		K.P(m, "Lab", Vector3.new(50, 20, 34), CFrame.new(c + Vector3.new(0, 10, 0)), Color3.fromRGB(70, 76, 82), Enum.Material.Metal)
		for i = 1, 4 do
			local tank = K.P(m, "Tank", Vector3.new(8, 8, 18), CFrame.new(c + Vector3.new(-18 + i * 9, 6, -26)) * CFrame.Angles(0, 0, math.pi / 2), TOX, Enum.Material.Neon, { Transparency = 0.25 })
			tank.Shape = Enum.PartType.Cylinder
			K.Light(tank, TOX, 36, 2)
		end
		local sign = K.Sign(m, CFrame.new(c + Vector3.new(0, 24, -17.4)) * CFrame.Angles(0, math.pi, 0), 26, 4, { "BIOHAZARD LEVEL 4", "AUTHORIZED ONLY" }, Color3.fromRGB(255, 215, 40), Color3.fromRGB(30, 28, 20))
	end
	do -- Patient Zero's ward: the basement pit + a ring of railings + glowing spores
		local l = at("x_core"); local m = lm(lms, l.Id, l.Name)
		local pit = B.Pit
		local rim = ground(pit.Center.X - pit.Radius - 12, pit.Center.Z)
		for i = 1, 24 do
			local a = i / 24 * math.pi * 2
			if not (math.cos(a) > 0.7 and math.abs(math.sin(a)) < 0.3) then -- leave the east ramp open
				local h = ground(pit.Center.X + math.cos(a) * (pit.Radius + 8), pit.Center.Z + math.sin(a) * (pit.Radius + 8))
				if h then K.P(m, "Rail", Vector3.new(0.6, 4, 7), CFrame.new(h.Position + Vector3.new(0, 2, 0)) * CFrame.Angles(0, -a, 0), Color3.fromRGB(180, 40, 40), Enum.Material.Metal, { CanCollide = false }) end
			end
		end
		local floor = ground(pit.Center.X, pit.Center.Z).Position
		for i = 1, 10 do
			local a = i / 10 * math.pi * 2
			local pod = K.P(m, "Pod", Vector3.new(4, 4, 4), CFrame.new(floor + Vector3.new(math.cos(a) * 40, 2, math.sin(a) * 40)), TOX, Enum.Material.Neon, { CanCollide = false, Transparency = 0.2, Shape = Enum.PartType.Ball })
			if i % 2 == 0 then K.Light(pod, TOX, 34, 2) end
		end
		K.Sign(m, CFrame.new(floor + Vector3.new(0, 18, 46)) * CFrame.Angles(0, math.pi, 0), 22, 3.4, { "BASEMENT B-3", "PATIENT ZERO" }, Color3.fromRGB(255, 100, 90), Color3.fromRGB(26, 12, 12))
	end

	local total = 0
	for _, d in r:GetDescendants() do if d:IsA("BasePart") then total += 1 end end
	return string.format("city parts %d cars %d growth %d showers %d parts total %d", nB, nCar, nBush, #CS:GetTagged("DeconShower"), total)
end

return M
