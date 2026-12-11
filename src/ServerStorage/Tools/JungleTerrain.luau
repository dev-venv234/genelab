--!strict
-- BUILD TOOL (edit time only, never runs in the game): generates the jungle terrain from Config.Biomes.Jungle.
-- Usage from the command bar:  require(game.ServerStorage.Tools.JungleTerrain).BuildRows(zFrom, zTo)
local J = {}

local VOX = 4
local Y0, Y1 = -48, 132 -- terrain slab

local function clamp01(v: number): number
	return math.clamp(v, 0, 1)
end
local function smooth(v: number): number
	v = clamp01(v)
	return v * v * (3 - 2 * v)
end

local function segDist(px: number, pz: number, a: Vector3, b: Vector3): (number, number)
	local abx, abz = b.X - a.X, b.Z - a.Z
	local t = clamp01(((px - a.X) * abx + (pz - a.Z) * abz) / (abx * abx + abz * abz))
	local cx, cz = a.X + abx * t, a.Z + abz * t
	return math.sqrt((px - cx) ^ 2 + (pz - cz) ^ 2), t
end

local cfg: any = nil
local function config()
	if not cfg then
		-- read a fresh copy (Studio caches requires in edit mode)
		local clone = game.ReplicatedStorage.Shared.Config.Biomes:Clone()
		cfg = (require :: any)(clone).Jungle
	end
	return cfg
end

-- Ground height + material info for one column. Returns height, waterLevel (or nil), material.
function J.Column(x: number, z: number): (number, number?, Enum.Material)
	local c = config()
	local depth = c.EntranceZ - z
	local k = smooth(depth / 90)
	local h = k * (3 + 7 * math.noise(x / 170, z / 170, 1.7) + 3 * math.noise(x / 55, z / 55, 2.3))
	local steep = false

	-- edge walls (natural boundary)
	local ex = smooth((math.abs(x) - 470) / 80)
	h += ex * (70 + 12 * math.noise(x / 40, z / 40, 3.1))
	local ez = smooth((-1995 - z) / 45)
	h += ez * (70 + 12 * math.noise(x / 40, z / 40, 3.7))
	if ex > 0.35 or ez > 0.35 then
		steep = true
	end

	-- the cliff between Mid and Deep (with two ramps)
	local cl = c.Cliff
	local t = smooth((cl.Z + 4 - z) / 16)
	local onRamp = false
	for _, r in cl.Ramps do
		if x >= r.MinX and x <= r.MaxX then
			onRamp = true
			t = clamp01((cl.Z + 50 - z) / cl.RampLength)
		end
	end
	h += cl.Height * t
	if not onRamp and t > 0.05 and t < 0.95 then
		steep = true
	end

	-- the ridge that hides the Heart (one gorge through it)
	local rg = c.Ridge
	local dz = math.abs(z - rg.Z)
	if dz < rg.Thickness / 2 + 10 then
		local inGorge = x >= rg.Gorge.MinX and x <= rg.Gorge.MaxX
		if not inGorge then
			local f = smooth(1 - (dz - rg.Thickness / 2) / 10)
			h += f * (rg.Height + 8 * math.noise(x / 30, 4.4, z / 30))
			if f > 0.2 then
				steep = true
			end
		end
	end

	-- the cave mountain (Glowshroom Caves)
	local caves = Vector3.new(-380, 0, -1400)
	local dc = math.sqrt((x - caves.X) ^ 2 + (z - caves.Z) ^ 2)
	if dc < 120 then
		h += 52 * smooth(1 - dc / 120)
		if dc > 50 and dc < 100 then
			steep = true
		end
	end

	-- ravine
	local rv = c.Ravine
	local drv = segDist(x, z, rv.From, rv.To)
	local half = rv.Width / 2
	local inRavine = false
	if drv < half + 6 then
		local f = 1 - clamp01((drv - half) / 6)
		local inner = 1 - (math.min(drv, half) / half) ^ 6
		h -= rv.Depth * f * (0.35 + 0.65 * inner)
		steep = true
		inRavine = drv < half * 0.6
	end

	-- river + lake
	local rvr = c.River
	local best = math.huge
	for i = 1, #rvr.Points - 1 do
		local d = segDist(x, z, rvr.Points[i], rvr.Points[i + 1])
		if d < best then
			best = d
		end
	end
	local width = if z < rvr.Rapids.ZTo and z > rvr.Rapids.ZFrom then rvr.RapidsWidth else rvr.Width
	local waterLevel: number? = nil
	local material = Enum.Material.Grass
	local surfaceBefore = h
	local half2 = width / 2
	if best < half2 then
		local carve = rvr.Depth * (1 - (best / half2) ^ 2)
		h -= carve
		waterLevel = surfaceBefore - 1.6
		material = if z < rvr.Rapids.ZTo and z > rvr.Rapids.ZFrom then Enum.Material.Rock else Enum.Material.Mud
	elseif best < half2 + 9 then
		material = Enum.Material.Mud
	end
	local lk = rvr.Lake
	local dl = math.sqrt((x - lk.Center.X) ^ 2 + (z - lk.Center.Z) ^ 2)
	if dl < lk.Radius then
		local carve = 9 * (1 - (dl / lk.Radius) ^ 2)
		local before = h
		h = math.min(h, before - carve)
		waterLevel = math.max(waterLevel or -math.huge, before - 1.6)
		material = Enum.Material.Mud
	elseif dl < lk.Radius + 8 and material == Enum.Material.Grass then
		material = Enum.Material.Mud
	end

	if material == Enum.Material.Grass then
		if steep then
			material = Enum.Material.Rock
		elseif inRavine then
			material = Enum.Material.Mud
		elseif math.noise(x / 45, z / 45, 9.3) > 0.32 then
			material = Enum.Material.Ground
		elseif z < cl.Z then
			material = Enum.Material.LeafyGrass
		elseif math.noise(x / 30, z / 30, 5.5) > 0.25 then
			material = Enum.Material.LeafyGrass
		end
	end
	if inRavine then
		material = Enum.Material.Mud
	end
	return h, waterLevel, material
end

-- Write every column with z in [zTo, zFrom] (zFrom > zTo) across the full width.
function J.BuildRows(zFrom: number, zTo: number)
	local c = config()
	local terrain = workspace.Terrain
	local minX = c.Bounds.MinX - 40
	local maxX = c.Bounds.MaxX + 40
	local ny = (Y1 - Y0) / VOX
	local CH = 128
	local z0 = math.floor(zTo / VOX) * VOX
	local z1 = math.ceil(zFrom / VOX) * VOX
	for cz = z0, z1 - 1, CH do
		for cx = math.floor(minX / VOX) * VOX, maxX - 1, CH do
			local sx = math.min(CH, math.ceil(maxX / VOX) * VOX - cx)
			local sz = math.min(CH, z1 - cz)
			local nx, nz = sx // VOX, sz // VOX
			local mats, occ = {}, {}
			for ix = 1, nx do
				mats[ix], occ[ix] = {}, {}
				for iy = 1, ny do
					mats[ix][iy], occ[ix][iy] = {}, {}
				end
			end
			for ix = 1, nx do
				local x = cx + (ix - 0.5) * VOX
				for iz = 1, nz do
					local z = cz + (iz - 0.5) * VOX
					local h, water, top = J.Column(x, z)
					for iy = 1, ny do
						local yb = Y0 + (iy - 1) * VOX
						local fill = math.clamp((h - yb) / VOX, 0, 1)
						if fill > 0 then
							local m = if h - yb < VOX * 1.5 then top elseif h - yb < VOX * 4 then Enum.Material.Ground else Enum.Material.Rock
							if top == Enum.Material.Rock then
								m = Enum.Material.Rock
							end
							mats[ix][iy][iz] = m
							occ[ix][iy][iz] = math.max(fill, 0.05)
						elseif water and yb < water then
							mats[ix][iy][iz] = Enum.Material.Water
							occ[ix][iy][iz] = 1
						else
							mats[ix][iy][iz] = Enum.Material.Air
							occ[ix][iy][iz] = 0
						end
					end
				end
			end
			local region = Region3.new(Vector3.new(cx, Y0, cz), Vector3.new(cx + nx * VOX, Y1, cz + nz * VOX))
			terrain:WriteVoxels(region, VOX, mats, occ)
			task.wait()
		end
	end
end

-- Caves: tunnels through the cave mountain + a grotto behind the waterfall.
function J.CarveCaves()
	local terrain = workspace.Terrain
	local function groundY(x: number, z: number): number
		local h = J.Column(x, z)
		return h
	end
	-- main tunnel south->north through the mountain, a big glowing chamber, and an east branch
	local floorY = groundY(-380, -1250) -- plateau level outside the mountain
	local path = {
		Vector3.new(-372, floorY + 7, -1530),
		Vector3.new(-390, floorY + 8, -1470),
		Vector3.new(-380, floorY + 9, -1405),
		Vector3.new(-368, floorY + 8, -1340),
		Vector3.new(-385, floorY + 7, -1272),
	}
	for i = 1, #path - 1 do
		local p0, p1 = path[i], path[i + 1]
		local steps = math.ceil((p1 - p0).Magnitude / 5)
		for st = 0, steps do
			local p = p0:Lerp(p1, st / steps)
			terrain:FillBall(p, 10 + 2 * math.noise(p.X / 20, p.Z / 20), Enum.Material.Air)
		end
		task.wait()
	end
	terrain:FillBall(Vector3.new(-380, floorY + 14, -1405), 24, Enum.Material.Air)
	local e0, e1 = Vector3.new(-380, floorY + 9, -1405), Vector3.new(-262, floorY + 8, -1415)
	for st = 0, 24 do
		terrain:FillBall(e0:Lerp(e1, st / 24), 9, Enum.Material.Air)
	end
	-- flat, walkable floors
	for i = 1, #path - 1 do
		local p0, p1 = path[i], path[i + 1]
		local steps = math.ceil((p1 - p0).Magnitude / 6)
		for st = 0, steps do
			local p = p0:Lerp(p1, st / steps)
			terrain:FillBlock(CFrame.new(p.X, floorY - 1, p.Z), Vector3.new(16, 2, 16), Enum.Material.Rock)
		end
	end
	terrain:FillBlock(CFrame.new(-380, floorY - 1, -1405), Vector3.new(40, 2, 40), Enum.Material.Rock)
	-- grotto behind the waterfall
	local wf = Vector3.new(120, 0, -1100)
	local low = groundY(wf.X + 26, wf.Z + 30)
	terrain:FillBall(Vector3.new(wf.X, low + 8, wf.Z - 18), 13, Enum.Material.Air)
	terrain:FillBlock(CFrame.new(wf.X, low - 1, wf.Z - 16), Vector3.new(20, 2, 22), Enum.Material.Rock)
	return floorY
end

return J
