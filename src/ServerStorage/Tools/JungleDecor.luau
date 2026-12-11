--!strict
-- BUILD TOOL (edit time only): rainforest props, trails, bridges and bounds for the jungle.
local CS = game:GetService("CollectionService")
local D = {}

local rng = Random.new(20261211)

local function cfg(): any
	return (require :: any)(game.ReplicatedStorage.Shared.Config.Biomes:Clone()).Jungle
end

local function terrainTool(): any
	return (require :: any)(game.ServerStorage.Tools.JungleTerrain:Clone())
end

local function P(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, props: { [string]: any }?, cls: string?): BasePart
	local p = Instance.new(cls or "Part") :: BasePart
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.Color = color
	p.Material = mat
	p.CanTouch = false
	p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in props do
			if k == "Tag" then
				CS:AddTag(p, v)
			else
				(p :: any)[k] = v
			end
		end
	end
	p.Parent = parent
	return p
end

local BARK = Color3.fromRGB(84, 64, 46)
local BARK2 = Color3.fromRGB(110, 92, 70)
local LEAF = { Color3.fromRGB(46, 92, 38), Color3.fromRGB(58, 110, 44), Color3.fromRGB(38, 78, 40), Color3.fromRGB(70, 118, 50) }
local MOSS = Color3.fromRGB(78, 110, 52)

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

function D.Ground(x: number, z: number, fromY: number?): RaycastResult?
	rayParams.FilterDescendantsInstances = { workspace.Terrain }
	return workspace:Raycast(Vector3.new(x, fromY or 240, z), Vector3.new(0, -320, 0), rayParams)
end

------------------------------------------------------------------------
-- Prop builders (each returns a Model already parented)
------------------------------------------------------------------------

function D.CanopyTree(parent: Instance, base: Vector3, scale: number): Model
	local m = Instance.new("Model")
	m.Name = "CanopyTree"
	local h = (55 + rng:NextNumber(0, 25)) * scale
	local r = (2.6 + rng:NextNumber(0, 0.8)) * scale
	local yaw = rng:NextNumber(0, math.pi * 2)
	local c = CFrame.new(base) * CFrame.Angles(0, yaw, 0)
	P(m, "Trunk", Vector3.new(h, r * 2, r * 2), c * CFrame.new(0, h / 2 - 2, 0) * CFrame.Angles(0, 0, math.rad(90)), BARK, Enum.Material.Wood, { Shape = Enum.PartType.Cylinder })
	-- buttress roots
	for i = 0, 3 do
		local a = i * math.pi / 2 + rng:NextNumber(-0.3, 0.3)
		local len = r * 2.6
		local rh = r * 3.2
		P(m, "Buttress", Vector3.new(0.9 * scale, rh, len), c * CFrame.Angles(0, a, 0) * CFrame.new(0, rh / 2 - 1.5, r + len / 2 - 0.6) * CFrame.Angles(0, math.pi, 0), BARK2, Enum.Material.Wood, { CanCollide = false }, "WedgePart")
	end
	-- branches + canopy blobs
	local top = c * CFrame.new(0, h - 2, 0)
	local blobs = 3 + rng:NextInteger(0, 1)
	for i = 1, blobs do
		local a = (i / blobs) * math.pi * 2 + rng:NextNumber(-0.4, 0.4)
		local reach = rng:NextNumber(8, 14) * scale
		local off = CFrame.Angles(0, a, 0) * CFrame.new(0, rng:NextNumber(-4, 3) * scale, -reach)
		local s = rng:NextNumber(18, 26) * scale
		local blob = P(m, "Canopy", Vector3.new(s, s * 0.45, s), top * off, LEAF[rng:NextInteger(1, #LEAF)], Enum.Material.LeafyGrass, { CanCollide = false, Shape = Enum.PartType.Ball, CastShadow = true })
		blob.Size = Vector3.new(s, s, s) -- balls are uniform; flatten with a cylinder instead
		blob.Shape = Enum.PartType.Cylinder
		blob.Size = Vector3.new(s * 0.32, s, s)
		blob.CFrame = top * off * CFrame.Angles(0, 0, math.rad(90))
		if i <= 2 then
			local branchLen = reach
			P(m, "Branch", Vector3.new(branchLen, 0.9 * scale, 0.9 * scale), top * CFrame.Angles(0, a, 0) * CFrame.new(0, -3 * scale, -branchLen / 2) * CFrame.Angles(0, math.rad(90), math.rad(12)), BARK, Enum.Material.Wood, { CanCollide = false, Tag = "DetailMed" })
		end
		-- hanging vines
		for _ = 1, 2 do
			local vl = rng:NextNumber(10, 22) * scale
			local vx, vz = rng:NextNumber(-s * 0.35, s * 0.35), rng:NextNumber(-s * 0.35, s * 0.35)
			P(m, "Vine", Vector3.new(0.3, vl, 0.3), top * off * CFrame.new(vx, -vl / 2 - s * 0.1, vz), Color3.fromRGB(60, 96, 40), Enum.Material.Grass, { CanCollide = false, CastShadow = false, Tag = "DetailHigh" })
		end
	end
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	m.Parent = parent
	return m
end

function D.Palm(parent: Instance, base: Vector3, scale: number): Model
	local m = Instance.new("Model")
	m.Name = "Palm"
	local yaw = rng:NextNumber(0, math.pi * 2)
	local lean = math.rad(rng:NextNumber(4, 12))
	local c = CFrame.new(base) * CFrame.Angles(0, yaw, 0)
	local seg = 7 * scale
	local cur = c
	for i = 1, 3 do
		cur = cur * CFrame.Angles(lean, 0, 0)
		P(m, "Trunk", Vector3.new(seg, 1.4 * scale, 1.4 * scale), cur * CFrame.new(0, seg / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), BARK2, Enum.Material.Wood, { Shape = Enum.PartType.Cylinder, CanCollide = i == 1 })
		cur = cur * CFrame.new(0, seg - 0.3, 0)
	end
	local crown = CFrame.new(cur.Position)
	for i = 1, 6 do
		local a = i * math.pi / 3 + rng:NextNumber(-0.2, 0.2)
		local fl = rng:NextNumber(9, 12) * scale
		P(m, "Frond", Vector3.new(3.2 * scale, 0.3, fl), crown * CFrame.Angles(0, a, 0) * CFrame.Angles(math.rad(-22), 0, 0) * CFrame.new(0, 0, -fl / 2), LEAF[rng:NextInteger(1, #LEAF)], Enum.Material.LeafyGrass, { CanCollide = false, CastShadow = false })
	end
	m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	m.Parent = parent
	return m
end

function D.Fern(parent: Instance, base: Vector3, scale: number): Model
	local m = Instance.new("Model")
	m.Name = "Fern"
	local c = CFrame.new(base) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	for i = 1, 5 do
		local a = i * math.pi * 2 / 5
		local fl = rng:NextNumber(3.5, 5.5) * scale
		P(m, "Leaf", Vector3.new(1.4 * scale, 0.15, fl), c * CFrame.Angles(0, a, 0) * CFrame.Angles(math.rad(28), 0, 0) * CFrame.new(0, 0, -fl / 2), LEAF[rng:NextInteger(1, #LEAF)], Enum.Material.LeafyGrass, { CanCollide = false, CastShadow = false, Tag = "FoliageExtra" })
	end
	m.Parent = parent
	return m
end

function D.Bush(parent: Instance, base: Vector3, scale: number): Model
	local m = Instance.new("Model")
	m.Name = "Bush"
	for i = 1, 3 do
		local s = rng:NextNumber(4, 7) * scale
		P(m, "Leaves", Vector3.new(s, s * 0.8, s), CFrame.new(base + Vector3.new(rng:NextNumber(-2.5, 2.5), s * 0.3, rng:NextNumber(-2.5, 2.5)) * scale), LEAF[rng:NextInteger(1, #LEAF)], Enum.Material.LeafyGrass, { CanCollide = false, Shape = Enum.PartType.Ball, CastShadow = false, Tag = "FoliageExtra" })
	end
	m.Parent = parent
	return m
end

function D.Log(parent: Instance, base: Vector3, scale: number): Model
	local m = Instance.new("Model")
	m.Name = "FallenLog"
	local len = rng:NextNumber(16, 28) * scale
	local r = rng:NextNumber(1.6, 2.4) * scale
	local c = CFrame.new(base + Vector3.new(0, r * 0.7, 0)) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), math.rad(rng:NextNumber(-4, 4)))
	P(m, "Log", Vector3.new(len, r * 2, r * 2), c, BARK, Enum.Material.Wood, { Shape = Enum.PartType.Cylinder })
	P(m, "Moss", Vector3.new(len * 0.7, 0.4, r * 1.4), c * CFrame.new(0, r * 0.95, 0), MOSS, Enum.Material.Grass, { CanCollide = false, CastShadow = false, Tag = "DetailHigh" })
	m.Parent = parent
	return m
end

function D.Boulder(base: Vector3, scale: number)
	local t = workspace.Terrain
	local r = rng:NextNumber(3, 7) * scale
	t:FillBall(base + Vector3.new(0, r * 0.35, 0), r, Enum.Material.Rock)
	t:FillBall(base + Vector3.new(r * 0.3, r * 0.6, 0), r * 0.7, Enum.Material.Rock)
	t:FillBall(base + Vector3.new(0, r * 0.95, 0), r * 0.55, Enum.Material.LeafyGrass) -- mossy top
end

------------------------------------------------------------------------
-- Trails + bridges
------------------------------------------------------------------------

D.Trails = {
	-- main trail: gate -> outer -> ruins -> tower -> east ramp -> helicopter -> gorge -> the Heart
	{ Vector3.new(0, 0, -262), Vector3.new(-110, 0, -330), Vector3.new(-230, 0, -430), Vector3.new(-170, 0, -590), Vector3.new(-240, 0, -720), Vector3.new(-60, 0, -820), Vector3.new(20, 0, -960), Vector3.new(200, 0, -1040), Vector3.new(425, 0, -1070), Vector3.new(425, 0, -1230), Vector3.new(330, 0, -1370), Vector3.new(80, 0, -1470), Vector3.new(-160, 0, -1580), Vector3.new(-222, 0, -1680), Vector3.new(-222, 0, -1760), Vector3.new(-90, 0, -1860) },
	-- east branch: outer -> supply drop -> field camp -> tower road
	{ Vector3.new(-110, 0, -330), Vector3.new(60, 0, -420), Vector3.new(320, 0, -520), Vector3.new(400, 0, -740), Vector3.new(330, 0, -950), Vector3.new(200, 0, -1040) },
	-- west branch: ruins -> west ramp -> cave north entrance
	{ Vector3.new(-240, 0, -720), Vector3.new(-410, 0, -800), Vector3.new(-455, 0, -1000), Vector3.new(-455, 0, -1230), Vector3.new(-385, 0, -1262) },
}

function D.TrailDistance(x: number, z: number): number
	local best = math.huge
	for _, trail in D.Trails do
		for i = 1, #trail - 1 do
			local a, b = trail[i], trail[i + 1]
			local abx, abz = b.X - a.X, b.Z - a.Z
			local t = math.clamp(((x - a.X) * abx + (z - a.Z) * abz) / (abx * abx + abz * abz), 0, 1)
			local d = math.sqrt((x - (a.X + abx * t)) ^ 2 + (z - (a.Z + abz * t)) ^ 2)
			if d < best then
				best = d
			end
		end
	end
	return best
end

function D.PaintTrails(folder: Instance)
	local T = terrainTool()
	local terrain = workspace.Terrain
	local bridges = 0
	for _, trail in D.Trails do
		local inWater = false
		local waterStart: Vector3? = nil
		for i = 1, #trail - 1 do
			local a, b = trail[i], trail[i + 1]
			local steps = math.ceil((b - a).Magnitude / 4)
			for s = 0, steps do
				local p = a:Lerp(b, s / steps)
				local h, water = T.Column(p.X, p.Z)
				if not water then
					local region = Region3.new(Vector3.new(p.X - 5, h - 4, p.Z - 5), Vector3.new(p.X + 5, h + 4, p.Z + 5)):ExpandToGrid(4)
					terrain:ReplaceMaterial(region, 4, Enum.Material.Grass, Enum.Material.Ground)
					terrain:ReplaceMaterial(region, 4, Enum.Material.LeafyGrass, Enum.Material.Ground)
				end
				-- a log bridge wherever the trail crosses water
				if water and not inWater then
					inWater = true
					waterStart = p
				elseif not water and inWater and waterStart then
					inWater = false
					local from = waterStart - (p - waterStart).Unit * 6
					local to = p + (p - waterStart).Unit * 6
					local y1 = (D.Ground(from.X, from.Z) :: any)
					local y2 = (D.Ground(to.X, to.Z) :: any)
					local fy = if y1 then y1.Position.Y else h
					local ty = if y2 then y2.Position.Y else h
					local A = Vector3.new(from.X, fy + 1, from.Z)
					local B2 = Vector3.new(to.X, ty + 1, to.Z)
					local mid = (A + B2) / 2
					local len = (B2 - A).Magnitude
					local m = Instance.new("Model")
					m.Name = "LogBridge"
					local cf = CFrame.lookAt(mid, B2)
					for _, off in { -1.6, 0, 1.6 } do
						P(m, "Log", Vector3.new(1.6, 1.6, len), cf * CFrame.new(off, 0, 0), BARK2, Enum.Material.Wood)
					end
					for _, off in { -2.6, 2.6 } do
						P(m, "Rope", Vector3.new(0.2, 0.2, len), cf * CFrame.new(off, 3, 0), Color3.fromRGB(150, 130, 90), Enum.Material.Fabric, { CanCollide = false })
						for k = 0, 2 do
							P(m, "Post", Vector3.new(0.5, 3.5, 0.5), cf * CFrame.new(off, 1.5, -len / 2 + k * len / 2), BARK, Enum.Material.Wood, { CanCollide = false })
						end
					end
					m.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
					m.Parent = folder
					bridges += 1
				end
			end
			task.wait()
		end
	end
	return bridges
end

------------------------------------------------------------------------
-- Scatter
------------------------------------------------------------------------

-- Is (x, z) a good spot for a prop?
function D.Clear(x: number, z: number, trailGap: number): (boolean, Vector3?)
	local c = cfg()
	if math.abs(x) > 462 or z > -275 or z < -1990 then
		return false, nil
	end
	if D.TrailDistance(x, z) < trailGap then
		return false, nil
	end
	for _, lm in c.Landmarks do
		if ((lm.Position - Vector3.new(x, 0, z)) * Vector3.new(1, 0, 1)).Magnitude < lm.Radius * 0.75 then
			return false, nil
		end
	end
	local hit = D.Ground(x, z)
	if not hit or hit.Material == Enum.Material.Water or hit.Material == Enum.Material.Rock or hit.Material == Enum.Material.Mud then
		return false, nil
	end
	if hit.Normal.Y < 0.8 then
		return false, nil
	end
	return true, hit.Position
end

-- Scatter props in the z band [zTo, zFrom]. counts per 10,000 square studs.
function D.ScatterBand(folder: Instance, zFrom: number, zTo: number, density: { [string]: number })
	local area = 924 * (zFrom - zTo) / 10000
	local made: { [string]: number } = {}
	for kind, perArea in density do
		local want = math.floor(perArea * area)
		local placed = 0
		local tries = 0
		while placed < want and tries < want * 6 do
			tries += 1
			local x = rng:NextNumber(-462, 462)
			local z = rng:NextNumber(zTo, zFrom)
			local gap = if kind == "Fern" or kind == "Bush" then 5 else 9
			local ok, pos = D.Clear(x, z, gap)
			if ok and pos then
				local deep = z < -1100
				local s = if deep then rng:NextNumber(1.05, 1.35) else rng:NextNumber(0.85, 1.15)
				if kind == "Canopy" then
					D.CanopyTree(folder, pos - Vector3.new(0, 1, 0), s)
				elseif kind == "Palm" then
					D.Palm(folder, pos - Vector3.new(0, 0.5, 0), s)
				elseif kind == "Fern" then
					D.Fern(folder, pos, s)
				elseif kind == "Bush" then
					D.Bush(folder, pos, s)
				elseif kind == "Log" then
					D.Log(folder, pos, s)
				elseif kind == "Boulder" then
					D.Boulder(pos, s)
				end
				placed += 1
				if placed % 40 == 0 then
					task.wait()
				end
			end
		end
		made[kind] = placed
	end
	return made
end

------------------------------------------------------------------------
-- Bounds + facility wall
------------------------------------------------------------------------

function D.Bounds(folder: Instance)
	local c = cfg()
	local b = c.Bounds
	local len = b.ZStart - b.ZEnd
	local midZ = (b.ZStart + b.ZEnd) / 2
	local inv = { Transparency = 1, CanQuery = false, CastShadow = false }
	P(folder, "EdgeWall", Vector3.new(10, 260, len), CFrame.new(-505, 110, midZ), Color3.new(), Enum.Material.SmoothPlastic, inv)
	P(folder, "EdgeWall", Vector3.new(10, 260, len), CFrame.new(505, 110, midZ), Color3.new(), Enum.Material.SmoothPlastic, inv)
	P(folder, "EndWall", Vector3.new(1020, 260, 10), CFrame.new(0, 110, -2015), Color3.new(), Enum.Material.SmoothPlastic, inv)
	P(folder, "Ceiling", Vector3.new(1020, 2, len), CFrame.new(0, b.Ceiling, midZ), Color3.new(), Enum.Material.SmoothPlastic, inv)
	-- the facility's outer wall (the gate in the middle is the Hall's Jungle Gate)
	local concrete = Color3.fromRGB(150, 148, 140)
	for _, side in { -1, 1 } do
		local x0, x1 = 71, 505
		local w = x1 - x0
		local cx = side * (x0 + w / 2)
		P(folder, "FacilityWall", Vector3.new(w, 42, 6), CFrame.new(cx, 20, -254), concrete, Enum.Material.Concrete)
		P(folder, "WallCap", Vector3.new(w, 1.5, 7), CFrame.new(cx, 41.5, -254), Color3.fromRGB(70, 72, 76), Enum.Material.Metal, { CanCollide = false })
		P(folder, "HazardStripe", Vector3.new(w, 2, 0.2), CFrame.new(cx, 3, -257.1), Color3.fromRGB(230, 180, 30), Enum.Material.SmoothPlastic, { CanCollide = false, CastShadow = false })
		for x = x0 + 20, x1 - 10, 40 do
			P(folder, "Floodlight", Vector3.new(2, 1.2, 1.6), CFrame.new(side * x, 36, -257.6) * CFrame.Angles(math.rad(-25), 0, 0), Color3.fromRGB(240, 240, 220), Enum.Material.Neon, { CanCollide = false, CastShadow = false, Tag = "DetailMed" })
		end
	end
	P(folder, "Ceiling", Vector3.new(1020, 2, 30), CFrame.new(0, 260, -240), Color3.new(), Enum.Material.SmoothPlastic, inv)
end

return D
