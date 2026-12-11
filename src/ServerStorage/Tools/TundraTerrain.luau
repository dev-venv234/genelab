--!nocheck
-- BUILD TOOL (edit time only): generates the Frozen Tundra terrain from Config.Biomes.Tundra.
-- Usage: require(game.ServerStorage.Tools.TundraTerrain).BuildRows(zFrom, zTo)  then  .CarveCaves()
local T = {}

local VOX = 4
local Y0, Y1 = -48, 140

local function clamp01(v) return math.clamp(v, 0, 1) end
local function smooth(v) v = clamp01(v) return v * v * (3 - 2 * v) end
local function segDist(px, pz, a, b)
	local abx, abz = b.X - a.X, b.Z - a.Z
	local t = clamp01(((px - a.X) * abx + (pz - a.Z) * abz) / (abx * abx + abz * abz))
	local cx, cz = a.X + abx * t, a.Z + abz * t
	return math.sqrt((px - cx) ^ 2 + (pz - cz) ^ 2), t
end

local cfg = nil
local function config()
	if not cfg then
		local clone = game.ReplicatedStorage.Shared.Config.Biomes:Clone()
		cfg = require(clone).Tundra
	end
	return cfg
end

local MID_X = 3000

-- height, material for one column
function T.Column(x, z)
	local c = config()
	local b = c.Bounds
	local depth = -z
	local k = smooth((depth + 10) / 90)
	local h = k * (5 + 8 * math.noise(x / 190, z / 190, 1.3) + 3 * math.noise(x / 60, z / 60, 2.1))
	local steep = false

	-- boundary ice walls
	local ex = smooth((math.abs(x - MID_X) - 470) / 70)
	h += ex * (80 + 14 * math.noise(x / 40, z / 40, 3.3))
	local ez = smooth((b.MinZ + 12 - z) / 40)
	h += ez * (80 + 14 * math.noise(x / 40, z / 40, 3.9))
	local es = smooth((z - (b.MaxZ - 40)) / 30) -- south wall behind the arrival
	h += es * 60
	if ex > 0.3 or ez > 0.3 or es > 0.3 then steep = true end

	-- ice mountains
	for _, m in c.IceMountains do
		local d = math.sqrt((x - m.Center.X) ^ 2 + (z - m.Center.Z) ^ 2)
		if d < m.Radius then
			h += m.Height * smooth(1 - d / m.Radius) * (0.9 + 0.1 * math.noise(x / 25, z / 25, 6.1))
			if d > m.Radius * 0.35 and d < m.Radius * 0.85 then steep = true end
		end
	end

	-- ridge hiding the Hollow (one gorge)
	local rg = c.Ridge
	local dz = math.abs(z - rg.Z)
	if dz < rg.Thickness / 2 + 10 then
		if not (x >= rg.Gorge.MinX and x <= rg.Gorge.MaxX) then
			local f = smooth(1 - (dz - rg.Thickness / 2) / 10)
			h += f * (rg.Height + 8 * math.noise(x / 30, 4.4, z / 30))
			if f > 0.2 then steep = true end
		end
	end

	-- crevasses
	local inCrevasse = false
	for _, cr in c.Crevasses do
		local d = segDist(x, z, cr.From, cr.To)
		local half = cr.Width / 2
		if d < half + 5 then
			local f = 1 - clamp01((d - half) / 5)
			local inner = 1 - (math.min(d, half) / half) ^ 4
			h -= cr.Depth * f * (0.3 + 0.7 * inner)
			steep = true
			inCrevasse = true
		end
	end

	-- frozen lakes: flat ice you can walk on
	local onLake = false
	for _, lk in c.Lakes do
		local d = math.sqrt((x - lk.Center.X) ^ 2 + (z - lk.Center.Z) ^ 2)
		if d < lk.Radius + 14 then
			local f = smooth(1 - (d - lk.Radius) / 14)
			h = h + (1.5 - h) * f
			if d < lk.Radius then onLake = true end
		end
	end

	local material = Enum.Material.Snow
	if onLake then
		material = Enum.Material.Ice
	elseif inCrevasse then
		material = Enum.Material.Glacier
	elseif steep then
		material = if math.noise(x / 20, z / 20, 8.8) > 0 then Enum.Material.Glacier else Enum.Material.Rock
	elseif math.noise(x / 70, z / 70, 9.1) > 0.3 then
		material = Enum.Material.Glacier
	elseif math.noise(x / 40, z / 40, 5.2) > 0.35 then
		material = Enum.Material.Slate
	end
	return h, nil, material
end

function T.BuildRows(zFrom, zTo)
	local c = config()
	local terrain = workspace.Terrain
	local minX, maxX = c.Bounds.MinX - 40, c.Bounds.MaxX + 40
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
				for iy = 1, ny do mats[ix][iy], occ[ix][iy] = {}, {} end
			end
			for ix = 1, nx do
				local x = cx + (ix - 0.5) * VOX
				for iz = 1, nz do
					local z = cz + (iz - 0.5) * VOX
					local h, _, top = T.Column(x, z)
					for iy = 1, ny do
						local yb = Y0 + (iy - 1) * VOX
						local fill = math.clamp((h - yb) / VOX, 0, 1)
						if fill > 0 then
							local m = if h - yb < VOX * 1.5 then top elseif h - yb < VOX * 4 then Enum.Material.Snow else Enum.Material.Glacier
							if top == Enum.Material.Rock or top == Enum.Material.Glacier then m = if h - yb < VOX * 3 then top else Enum.Material.Rock end
							mats[ix][iy][iz] = m
							occ[ix][iy][iz] = math.max(fill, 0.05)
						else
							mats[ix][iy][iz] = Enum.Material.Air
							occ[ix][iy][iz] = 0
						end
					end
				end
			end
			terrain:WriteVoxels(Region3.new(Vector3.new(cx, Y0, cz), Vector3.new(cx + nx * VOX, Y1, cz + nz * VOX)), VOX, mats, occ)
			task.wait()
		end
	end
end

-- Two ice-cave tunnels with chambers. Returns the floor heights used.
function T.CarveCaves()
	local terrain = workspace.Terrain
	local function tunnel(path, chamber, floorY)
		for i = 1, #path - 1 do
			local p0, p1 = path[i], path[i + 1]
			local steps = math.ceil((p1 - p0).Magnitude / 5)
			for st = 0, steps do
				local p = p0:Lerp(p1, st / steps)
				terrain:FillBall(p, 10 + 2 * math.noise(p.X / 20, p.Z / 20), Enum.Material.Air)
			end
			task.wait()
		end
		terrain:FillBall(chamber, 26, Enum.Material.Air)
		for i = 1, #path - 1 do
			local p0, p1 = path[i], path[i + 1]
			for st = 0, math.ceil((p1 - p0).Magnitude / 6) do
				local p = p0:Lerp(p1, st / math.ceil((p1 - p0).Magnitude / 6))
				terrain:FillBlock(CFrame.new(p.X, floorY - 1, p.Z), Vector3.new(16, 2, 16), Enum.Material.Ice)
			end
		end
		terrain:FillBlock(CFrame.new(chamber.X, floorY - 1, chamber.Z), Vector3.new(44, 2, 44), Enum.Material.Ice)
	end
	local out = {}
	-- Blue Ice Cave (3290, -820): in from the south foot of the mountain
	local f1 = T.Column(3290, -690)
	tunnel({ Vector3.new(3290, f1 + 7, -690), Vector3.new(3300, f1 + 8, -750), Vector3.new(3288, f1 + 9, -820) }, Vector3.new(3288, f1 + 15, -820), f1)
	table.insert(out, f1)
	-- Deep Ice Cave (2720, -1330): in from the north foot
	local f2 = T.Column(2720, -1205)
	tunnel({ Vector3.new(2720, f2 + 7, -1205), Vector3.new(2712, f2 + 8, -1265), Vector3.new(2722, f2 + 9, -1330) }, Vector3.new(2722, f2 + 15, -1330), f2)
	table.insert(out, f2)
	return out
end

return T
