--!nocheck
-- BUILD TOOL (edit time only): Frozen Tundra decor, landmarks, warmth sources and boundary walls.
local CS = game:GetService("CollectionService")
local K = require(script.Parent:WaitForChild("JungleKit"))
local B = require(game.ReplicatedStorage.Shared.Config.Biomes:Clone()).Tundra

local M = {}
local rng = Random.new(2024)
local ICE = Color3.fromRGB(150, 210, 245)
local SNOW = Color3.fromRGB(240, 246, 252)
local WOOD = Color3.fromRGB(70, 52, 38)
local STEEL = Color3.fromRGB(110, 116, 126)

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include

local function ground(x, z)
	params.FilterDescendantsInstances = { workspace.Terrain }
	return workspace:Raycast(Vector3.new(x, B.Bounds.Ceiling - 5, z), Vector3.new(0, -400, 0), params)
end

local function root()
	local r = workspace:FindFirstChild("Tundra")
	if r then r:Destroy() end
	r = Instance.new("Folder"); r.Name = "Tundra"; r.Parent = workspace
	for _, n in { "Landmarks", "Decor", "Warmth", "Sky" } do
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

local function campfire(parent, pos, radius)
	local m = Instance.new("Model"); m.Name = "Campfire"; m.Parent = parent
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		K.P(m, "Stone", Vector3.new(1.6, 1.2, 1.6), CFrame.new(pos + Vector3.new(math.cos(a) * 2.6, 0.5, math.sin(a) * 2.6)), Color3.fromRGB(90, 92, 98), Enum.Material.Slate, { CanCollide = false })
	end
	K.P(m, "Logs", Vector3.new(4, 0.8, 0.8), CFrame.new(pos + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, 0.6, 0), WOOD, Enum.Material.Wood, { CanCollide = false })
	local fire = K.P(m, "Fire", Vector3.new(2.2, 3, 2.2), CFrame.new(pos + Vector3.new(0, 2, 0)), Color3.fromRGB(255, 140, 40), Enum.Material.Neon, { CanCollide = false, Transparency = 0.2 })
	K.Light(fire, Color3.fromRGB(255, 170, 80), 38, 2.5)
	local warm = K.P(m, "WarmthZone", Vector3.new(1, 1, 1), CFrame.new(pos), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 1 })
	warm:SetAttribute("WarmthRadius", radius)
	CS:AddTag(warm, B.Hazard.WarmthTag)
	return m
end

local function pine(parent, x, z, scale)
	local hit = ground(x, z)
	if not hit or hit.Normal.Y < 0.85 or hit.Material == Enum.Material.Ice or hit.Material == Enum.Material.Glacier then return false end
	local p = hit.Position
	local h = 14 * scale
	K.P(parent, "Trunk", Vector3.new(1.4 * scale, h, 1.4 * scale), CFrame.new(p + Vector3.new(0, h / 2 - 0.5, 0)), WOOD, Enum.Material.Wood, { CanCollide = true, Tag = nil })
	for t = 1, 3 do
		local d = (13 - t * 3.2) * scale
		local c = K.P(parent, "Tier", Vector3.new(0.8 * scale, d, d), CFrame.new(p + Vector3.new(0, h * (0.35 + t * 0.2), 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(34, 74, 58), Enum.Material.Grass, { CanCollide = false, Tag = "FoliageExtra" })
		c.Shape = Enum.PartType.Cylinder
		local cap = K.P(parent, "Snow", Vector3.new(0.5 * scale, d * 0.85, d * 0.85), CFrame.new(p + Vector3.new(0, h * (0.35 + t * 0.2) + 0.55 * scale, 0)) * CFrame.Angles(0, 0, math.pi / 2), SNOW, Enum.Material.Snow, { CanCollide = false, Tag = "FoliageExtra" })
		cap.Shape = Enum.PartType.Cylinder
	end
	return true
end

local function crystal(parent, x, z, big)
	local hit = ground(x, z)
	if not hit or hit.Material == Enum.Material.Ice then return false end
	local p = hit.Position
	local s = (if big then rng:NextNumber(5, 9) else rng:NextNumber(2, 4.5))
	local cf = CFrame.new(p + Vector3.new(0, s * 0.4, 0)) * CFrame.Angles(rng:NextNumber(-0.25, 0.25), rng:NextNumber(0, 6.28), rng:NextNumber(-0.25, 0.25))
	K.P(parent, "Crystal", Vector3.new(s * 0.45, s, s * 0.45), cf, ICE, Enum.Material.Glass, { CanCollide = false, Transparency = 0.2, Tag = "DetailMed" })
	return true
end

function M.Build()
	local r = root()
	local decor, lms, warmth, sky = r.Decor, r.Landmarks, r.Warmth, r.Sky
	local cx = 3000

	-- scatter pines + crystals by zone
	local nPine, nCrystal = 0, 0
	for _, zone in B.Zones do
		local density = ({ Fields = 150, Caves = 120, Depths = 60, Hollow = 10 })[zone.Name] or 50
		local cdensity = ({ Fields = 50, Caves = 110, Depths = 140, Hollow = 40 })[zone.Name] or 40
		for _ = 1, density do
			if pine(decor, cx + rng:NextNumber(-460, 460), rng:NextNumber(zone.ZEnd + 8, zone.ZStart - 8), rng:NextNumber(0.8, 1.7)) then nPine += 1 end
		end
		for _ = 1, cdensity do
			if crystal(decor, cx + rng:NextNumber(-460, 460), rng:NextNumber(zone.ZEnd + 8, zone.ZStart - 8), rng:NextNumber() < 0.2) then nCrystal += 1 end
		end
		task.wait()
	end

	-- boundary: invisible walls + ceiling so nobody walks off the glacier
	local b = B.Bounds
	local function wall(name, size, pos)
		K.P(r, name, size, CFrame.new(pos), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { Transparency = 1, CanQuery = false })
	end
	wall("EdgeWallW", Vector3.new(4, b.Ceiling * 2, 2000), Vector3.new(b.MinX - 2, b.Ceiling / 2, (b.MinZ + b.MaxZ) / 2))
	wall("EdgeWallE", Vector3.new(4, b.Ceiling * 2, 2000), Vector3.new(b.MaxX + 2, b.Ceiling / 2, (b.MinZ + b.MaxZ) / 2))
	wall("EndWall", Vector3.new(1100, b.Ceiling * 2, 4), Vector3.new(3000, b.Ceiling / 2, b.MinZ - 2))
	wall("Ceiling", Vector3.new(1100, 4, 2000), Vector3.new(3000, b.Ceiling, (b.MinZ + b.MaxZ) / 2))

	-- warmth: extra campfires along the way (spread so a cold player can always reach one)
	for _, c in { { 3100, -120 }, { 2700, -250 }, { 3250, -480 }, { 2780, -700 }, { 3150, -1010 }, { 2900, -1190 }, { 3200, -1440 }, { 2900, -1560 }, { 3070, -1700 } } do
		local hit = ground(c[1], c[2])
		if hit then campfire(warmth, hit.Position, 24) end
	end

	-- LANDMARKS --------------------------------------------------------
	local function at(id)
		for _, l in B.Landmarks do if l.Id == id then return l end end
	end

	-- snow-buried research station
	do
		local l = at("t_station"); local m = lm(lms, l.Id, l.Name)
		local h = ground(l.Position.X, l.Position.Z); local p = h.Position
		K.P(m, "Floor", Vector3.new(34, 1, 26), CFrame.new(p + Vector3.new(0, 0.3, 0)), Color3.fromRGB(60, 64, 72), Enum.Material.Concrete)
		for _, w in { { 0, 6, -13, 34, 12, 1.5 }, { 0, 6, 13, 34, 12, 1.5 }, { -17, 6, 0, 1.5, 12, 26 } } do
			K.P(m, "Wall", Vector3.new(w[4], w[5], w[6]), CFrame.new(p + Vector3.new(w[1], w[2], w[3])), Color3.fromRGB(205, 210, 218), Enum.Material.Concrete)
		end
		K.P(m, "Roof", Vector3.new(36, 1.5, 28), CFrame.new(p + Vector3.new(0, 12.5, 0)) * CFrame.Angles(0, 0, 0.08), Color3.fromRGB(70, 76, 86), Enum.Material.Metal)
		K.P(m, "Drift", Vector3.new(30, 6, 14), CFrame.new(p + Vector3.new(12, 2, -12)), SNOW, Enum.Material.Snow, { CanCollide = false })
		K.Sign(m, CFrame.new(p + Vector3.new(0, 8, 13.9)), 14, 3.2, { "STATION 7-B", "NO ENTRY" }, Color3.fromRGB(255, 170, 60), Color3.fromRGB(40, 40, 46))
		for i = 1, 4 do K.Crate(m, CFrame.new(p + Vector3.new(-12 + i * 3.5, 0.8, 8)), 3) end
	end
	-- generator hut (heat)
	do
		local l = at("t_generator"); local m = lm(lms, l.Id, l.Name)
		local p = ground(l.Position.X, l.Position.Z).Position
		K.P(m, "Hut", Vector3.new(14, 9, 12), CFrame.new(p + Vector3.new(0, 4.5, 0)), Color3.fromRGB(150, 60, 50), Enum.Material.Metal)
		K.P(m, "Roof", Vector3.new(16, 1, 14), CFrame.new(p + Vector3.new(0, 9.5, 0)), SNOW, Enum.Material.Snow)
		K.P(m, "Chimney", Vector3.new(2, 7, 2), CFrame.new(p + Vector3.new(4, 13, 3)), STEEL, Enum.Material.Metal)
		local win = K.P(m, "Window", Vector3.new(5, 3, 0.3), CFrame.new(p + Vector3.new(0, 5.5, 6.2)), Color3.fromRGB(255, 190, 90), Enum.Material.Neon, { CanCollide = false })
		K.Light(win, Color3.fromRGB(255, 190, 110), 50, 3)
		local warm = K.P(m, "WarmthZone", Vector3.new(1, 1, 1), CFrame.new(p), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 1 })
		warm:SetAttribute("WarmthRadius", 40)
		CS:AddTag(warm, B.Hazard.WarmthTag)
		K.Sign(m, CFrame.new(p + Vector3.new(0, 7, -6.3)) * CFrame.Angles(0, math.pi, 0), 10, 2.6, { "WARM UP" }, Color3.fromRGB(255, 190, 90), Color3.fromRGB(40, 30, 30))
	end
	-- frozen supply plane
	do
		local l = at("t_wreck"); local m = lm(lms, l.Id, l.Name)
		local p = ground(l.Position.X, l.Position.Z).Position
		local body = K.P(m, "Fuselage", Vector3.new(34, 9, 9), CFrame.new(p + Vector3.new(0, 5, 0)) * CFrame.Angles(0, 0.5, 0.12), Color3.fromRGB(190, 196, 204), Enum.Material.Metal)
		body.Shape = Enum.PartType.Cylinder
		body.Size = Vector3.new(34, 9, 9)
		K.P(m, "Wing", Vector3.new(6, 0.8, 38), CFrame.new(p + Vector3.new(0, 5, 0)) * CFrame.Angles(0, 0.5, 0.12) * CFrame.new(-2, 0, 0), Color3.fromRGB(180, 186, 194), Enum.Material.Metal)
		K.P(m, "Tail", Vector3.new(4, 10, 0.8), CFrame.new(p + Vector3.new(0, 5, 0)) * CFrame.Angles(0, 0.5, 0.12) * CFrame.new(15, 5, 0), Color3.fromRGB(200, 70, 60), Enum.Material.Metal)
		K.P(m, "Frost", Vector3.new(38, 3, 12), CFrame.new(p + Vector3.new(0, 9, 0)) * CFrame.Angles(0, 0.5, 0), SNOW, Enum.Material.Snow, { CanCollide = false })
		for i = 1, 5 do K.Crate(m, CFrame.new(p + Vector3.new(rng:NextNumber(-12, 12), 0.5, rng:NextNumber(10, 16))), 3.5) end
	end
	-- frozen-in-ice giant
	do
		local l = at("t_mammoth"); local m = lm(lms, l.Id, l.Name)
		local p = ground(l.Position.X, l.Position.Z).Position
		local block = K.P(m, "IceBlock", Vector3.new(34, 24, 26), CFrame.new(p + Vector3.new(0, 10, 0)), ICE, Enum.Material.Glass, { Transparency = 0.45 })
		local fur = Color3.fromRGB(86, 60, 44)
		K.P(m, "Body", Vector3.new(18, 11, 11), CFrame.new(p + Vector3.new(0, 9, 0)), fur, Enum.Material.Fabric, { CanCollide = false, Shape = Enum.PartType.Ball })
		K.P(m, "Head", Vector3.new(8, 8, 8), CFrame.new(p + Vector3.new(-11, 11, 0)), fur, Enum.Material.Fabric, { CanCollide = false, Shape = Enum.PartType.Ball })
		for _, s in { -1, 1 } do
			K.P(m, "Tusk", Vector3.new(1, 1, 9), CFrame.new(p + Vector3.new(-14, 7.5, s * 3)) * CFrame.Angles(0, math.rad(90), math.rad(20)), Color3.fromRGB(240, 232, 205), Enum.Material.SmoothPlastic, { CanCollide = false })
			K.P(m, "Leg", Vector3.new(3, 7, 3), CFrame.new(p + Vector3.new(s * 5, 4, 3)), fur, Enum.Material.Fabric, { CanCollide = false })
		end
		local glow = K.P(m, "IceGlow", Vector3.new(36, 0.4, 28), CFrame.new(p + Vector3.new(0, 0.3, 0)), Color3.fromRGB(120, 200, 255), Enum.Material.Neon, { CanCollide = false, Transparency = 0.6 })
		K.Light(glow, Color3.fromRGB(140, 210, 255), 40, 1.5)
	end
	-- cave mouths + glowing crystals (cave interiors were carved into the mountains)
	local function caveLights(id, mouth, chamber)
		local l = at(id); local m = lm(lms, l.Id, l.Name)
		for i = 1, 14 do
			local a = rng:NextNumber(0, math.pi * 2)
			local r2 = rng:NextNumber(4, 20)
			local pos = chamber + Vector3.new(math.cos(a) * r2, rng:NextNumber(-1, 0), math.sin(a) * r2)
			local s = rng:NextNumber(3, 8)
			local cr = K.P(m, "GlowCrystal", Vector3.new(s * 0.4, s, s * 0.4), CFrame.new(pos + Vector3.new(0, s / 2 - 1, 0)) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 6), rng:NextNumber(-0.3, 0.3)), Color3.fromRGB(90, 190, 255), Enum.Material.Neon, { CanCollide = false, Transparency = 0.15 })
			if i % 3 == 0 then K.Light(cr, Color3.fromRGB(110, 190, 255), 30, 2) end
		end
		for i = 1, 4 do
			local cr = K.P(m, "MouthCrystal", Vector3.new(2, 8, 2), CFrame.new(mouth + Vector3.new((i - 2.5) * 7, 4, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), rng:NextNumber(-0.2, 0.2)), Color3.fromRGB(150, 215, 255), Enum.Material.Glass, { CanCollide = false, Transparency = 0.2 })
		end
		K.Sign(m, CFrame.new(mouth + Vector3.new(0, 10, 4)), 16, 3.4, { string.upper(l.Name) }, Color3.fromRGB(150, 220, 255), Color3.fromRGB(20, 40, 60))
	end
	do
		local f1 = ground(3290, -690).Position.Y
		caveLights("t_cave", Vector3.new(3290, f1, -686), Vector3.new(3288, f1 + 1, -820))
		local f2 = ground(2720, -1205).Position.Y
		caveLights("t_deepcave", Vector3.new(2720, f2, -1201), Vector3.new(2722, f2 + 1, -1330))
	end
	-- expedition camp
	do
		local l = at("t_camp"); local m = lm(lms, l.Id, l.Name)
		for i = 1, 4 do
			local a = i / 4 * math.pi * 2
			local p = ground(l.Position.X + math.cos(a) * 14, l.Position.Z + math.sin(a) * 14).Position
			local tent = K.P(m, "Tent", Vector3.new(8, 6, 8), CFrame.new(p + Vector3.new(0, 3, 0)) * CFrame.Angles(0, a, math.rad(45)), Color3.fromRGB(220, 100, 50), Enum.Material.Fabric)
			tent.Size = Vector3.new(6, 6, 9)
		end
		campfire(m, ground(l.Position.X, l.Position.Z).Position, 30)
	end
	-- aurora overlook
	do
		local l = at("t_aurora"); local m = lm(lms, l.Id, l.Name)
		local p = ground(l.Position.X, l.Position.Z).Position
		K.P(m, "Deck", Vector3.new(22, 1, 22), CFrame.new(p + Vector3.new(0, 0.5, 0)), Color3.fromRGB(80, 90, 104), Enum.Material.Metal)
		for _, s in { -1, 1 } do
			K.P(m, "Rail", Vector3.new(22, 3, 0.5), CFrame.new(p + Vector3.new(0, 2.5, s * 10.7)), Color3.fromRGB(120, 130, 144), Enum.Material.Metal, { CanCollide = false })
		end
		local b2 = K.P(m, "Beacon", Vector3.new(2, 14, 2), CFrame.new(p + Vector3.new(0, 8, 0)), Color3.fromRGB(100, 255, 180), Enum.Material.Neon, { CanCollide = false })
		K.Light(b2, Color3.fromRGB(100, 255, 180), 60, 2)
		K.Sign(m, CFrame.new(p + Vector3.new(0, 4, -10.6)) * CFrame.Angles(0, math.pi, 0), 14, 3, { "AURORA OVERLOOK" }, Color3.fromRGB(120, 255, 200), Color3.fromRGB(20, 40, 40))
	end
	-- the Hollow: ring of ice pillars around the boss lair
	do
		local l = at("t_hollow"); local m = lm(lms, l.Id, l.Name)
		for i = 1, 14 do
			local a = i / 14 * math.pi * 2
			local hit = ground(l.Position.X + math.cos(a) * 52, l.Position.Z + math.sin(a) * 52)
			if hit then
				K.P(m, "Pillar", Vector3.new(7, rng:NextNumber(26, 40), 7), CFrame.new(hit.Position + Vector3.new(0, 14, 0)) * CFrame.Angles(0, a, rng:NextNumber(-0.1, 0.1)), ICE, Enum.Material.Glass, { Transparency = 0.3 })
			end
		end
		local c = K.P(m, "CoreGlow", Vector3.new(6, 6, 6), CFrame.new(ground(l.Position.X, l.Position.Z).Position + Vector3.new(0, 4, 24)), Color3.fromRGB(110, 190, 255), Enum.Material.Neon, { CanCollide = false, Shape = Enum.PartType.Ball })
		K.Light(c, Color3.fromRGB(110, 190, 255), 60, 2.5)
	end

	-- aurora in the sky (decor, thin translucent neon ribbons)
	for i = 1, 7 do
		local col = ({ Color3.fromRGB(80, 255, 170), Color3.fromRGB(120, 140, 255), Color3.fromRGB(180, 90, 255) })[i % 3 + 1]
		K.P(sky, "Aurora", Vector3.new(rng:NextNumber(300, 520), 70, 1), CFrame.new(2700 + i * 100, 190, -300 - i * 230) * CFrame.Angles(0, rng:NextNumber(-0.5, 0.5), 0.0), col, Enum.Material.Neon, { CanCollide = false, CastShadow = false, Transparency = 0.9, Tag = "DetailMed" })
	end

	local total = 0
	for _, d in r:GetDescendants() do if d:IsA("BasePart") then total += 1 end end
	return string.format("pines %d crystals %d parts %d", nPine, nCrystal, total)
end

return M
