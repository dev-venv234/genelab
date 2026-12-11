--!nocheck
-- BUILD TOOL (edit time only): generates the Volcanic Wasteland terrain from Config.Biomes.Volcanic.
-- Usage: require(game.ServerStorage.Tools.VolcanicTerrain:Clone()).BuildRows(zFrom, zTo)
local T = {}

local VOX = 4
local Y0, Y1 = -48, 204

local function clamp01(v) return math.clamp(v, 0, 1) end
local function smooth(v) v = clamp01(v) return v * v * (3 - 2 * v) end
local function segDist(px, pz, a, b)
	local abx, abz = b.X - a.X, b.Z - a.Z
	local t = clamp01(((px - a.X) * abx + (pz - a.Z) * abz) / (abx * abx + abz * abz))
	local cx, cz = a.X + abx * t, a.Z + abz * t
	return math.sqrt((px - cx) ^ 2 + (pz - cz) ^ 2)
end

local cfg = nil
local function config()
	if not cfg then
		cfg = require(game.ReplicatedStorage.Shared.Config.Biomes:Clone()).Volcanic
	end
	return cfg
end

function T.Column(x, z)
	local c = config()
	local b = c.Bounds
	local k = smooth((-z + 10) / 90)
	local h = k * (4 + 9 * math.noise(x / 170, z / 170, 1.9) + 4 * math.noise(x / 45, z / 45, 2.7))
	local steep = false

	-- boundary walls
	local ex = smooth((math.abs(x - c.MidX) - 470) / 70)
	h += ex * (90 + 14 * math.noise(x / 40, z / 40, 3.3))
	local ez = smooth((b.MinZ + 12 - z) / 40)
	h += ez * (90 + 14 * math.noise(x / 40, z / 40, 3.9))
	local es = smooth((z - (b.MaxZ - 40)) / 30)
	h += es * 60
	if ex > 0.3 or ez > 0.3 or es > 0.3 then steep = true end

	-- the volcano + its crater
	local vol = c.Volcano
	local dv = math.sqrt((x - vol.Center.X) ^ 2 + (z - vol.Center.Z) ^ 2)
	local inCrater = false
	if dv < vol.Radius then
		h += vol.Height * (1 - dv / vol.Radius) ^ 1.4 * (0.94 + 0.06 * math.noise(x / 30, z / 30, 6.6))
		if dv > vol.CraterRadius and dv < vol.Radius * 0.8 then steep = true end
		if dv < vol.CraterRadius then
			h -= 34 * smooth(1 - dv / vol.CraterRadius)
			inCrater = dv < vol.CraterRadius * 0.7
		end
	end

	-- ridge hiding the Magma Lake
	local rg = c.Ridge
	local dz = math.abs(z - rg.Z)
	if dz < rg.Thickness / 2 + 10 and not (x >= rg.Gorge.MinX and x <= rg.Gorge.MaxX) then
		local f = smooth(1 - (dz - rg.Thickness / 2) / 10)
		h += f * (rg.Height + 8 * math.noise(x / 30, 4.4, z / 30))
		if f > 0.2 then steep = true end
	end

	-- vent mounds
	local onVent = false
	for _, v in c.Vents.Positions do
		local d = math.sqrt((x - v.X) ^ 2 + (z - v.Z) ^ 2)
		if d < 12 then
			h += 2.2 * smooth(1 - d / 12)
			onVent = true
		end
	end

	-- lava rivers + lakes (CrackedLava channels)
	local lava = false
	for _, river in c.LavaRivers do
		local best = math.huge
		for i = 1, #river.Points - 1 do
			best = math.min(best, segDist(x, z, river.Points[i], river.Points[i + 1]))
		end
		local half = river.Width / 2
		if best < half + 5 then
			local f = 1 - clamp01((best - half) / 5)
			h -= 5 * f * (0.4 + 0.6 * (1 - (math.min(best, half) / half) ^ 2))
			if best < half then lava = true end
		end
	end
	for _, lk in c.LavaLakes do
		local d = math.sqrt((x - lk.Center.X) ^ 2 + (z - lk.Center.Z) ^ 2)
		if d < lk.Radius + 6 then
			local f = smooth(1 - (d - lk.Radius) / 6)
			h = h + (-1 - h) * f * 0.8
			if d < lk.Radius then lava = true end
		end
	end

	local material = Enum.Material.Basalt
	if lava or inCrater then
		material = Enum.Material.CrackedLava
	elseif onVent then
		material = Enum.Material.Rock
	elseif steep then
		material = if math.noise(x / 18, z / 18, 8.1) > 0.1 then Enum.Material.Rock else Enum.Material.Basalt
	elseif math.noise(x / 60, z / 60, 9.9) > 0.32 then
		material = Enum.Material.Slate
	elseif math.noise(x / 35, z / 35, 5.7) > 0.4 then
		material = Enum.Material.Ground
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
							local m = if h - yb < VOX * 1.5 then top elseif h - yb < VOX * 4 then Enum.Material.Basalt else Enum.Material.Rock
							if top == Enum.Material.CrackedLava and h - yb >= VOX * 1.5 then m = Enum.Material.Basalt end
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

return T
