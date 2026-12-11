--!nocheck
-- BUILD TOOL (edit time only): the Deep Ocean Trench sea floor + water volume from Config.Biomes.Ocean.
-- Usage: require(game.ServerStorage.Tools.OceanTerrain:Clone()).BuildRows(zFrom, zTo)   (zFrom > zTo)
local T = {}

local VOX = 4
local Y0, Y1 = -272, 96

local function clamp01(v) return math.clamp(v, 0, 1) end
local function smooth(v) v = clamp01(v) return v * v * (3 - 2 * v) end

local cfg = nil
local function config()
	if not cfg then
		cfg = require(game.ReplicatedStorage.Shared.Config.Biomes:Clone()).Ocean
	end
	return cfg
end

local function stationFloor(z)
	local st = config().Floor.Stations -- sorted by descending Z
	if z >= st[1].Z then return st[1].Y end
	for i = 1, #st - 1 do
		local a, b = st[i], st[i + 1]
		if z <= a.Z and z >= b.Z then
			return a.Y + (b.Y - a.Y) * smooth((a.Z - z) / (a.Z - b.Z))
		end
	end
	return st[#st].Y
end

function T.Column(x, z)
	local c = config()
	local b = c.Bounds
	local dx = x - c.MidX
	local h = stationFloor(z)
	local steep = false
	-- gentle noise (calmer near the base)
	local baseD = math.sqrt((x - c.Base.Center.X) ^ 2 + (z - c.Base.Center.Z) ^ 2)
	h += smooth((baseD - 40) / 60) * (7 * math.noise(x / 110, z / 110, 1.4) + 2.5 * math.noise(x / 30, z / 30, 2.8))

	-- trench canyon: walls close in south of TrenchZ
	local f = c.Floor
	local t = smooth((f.TrenchZ + 120 - z) / 160)
	if t > 0 then
		local wall = f.TrenchRise * smooth((math.abs(dx) - 40) / (f.TrenchHalfWidth - 40))
		h += t * wall
		if t > 0.2 and wall > 8 and wall < f.TrenchRise * 0.9 then steep = true end
	end

	-- boundary rock walls (rise out of the water)
	local ex = smooth((math.abs(dx) - 470) / 50)
	local ez = smooth((b.MinZ + 14 - z) / 30)
	local es = smooth((z - (b.MaxZ - 30)) / 25)
	h += (ex + ez + es) * 170
	if ex > 0.2 or ez > 0.2 or es > 0.2 then steep = true end

	-- the base plateau
	local onBase = false
	if baseD < c.Base.Radius + 22 then
		local k = smooth(1 - (baseD - c.Base.Radius) / 22)
		h = h + (c.Base.Center.Y - h) * k
		onBase = baseD < c.Base.Radius + 2
	end

	local material = Enum.Material.Sand
	if onBase then
		material = Enum.Material.Concrete
	elseif steep then
		material = if math.noise(x / 18, z / 18, 7.7) > 0 then Enum.Material.Rock else Enum.Material.Slate
	elseif z < 2750 then
		material = if math.noise(x / 40, z / 40, 3.3) > 0.2 then Enum.Material.Slate else Enum.Material.Basalt
	elseif math.noise(x / 55, z / 55, 6.1) > 0.3 then
		material = Enum.Material.Limestone
	elseif math.noise(x / 35, z / 35, 4.2) > 0.35 then
		material = Enum.Material.Ground
	end
	return h, nil, material
end

function T.BuildRows(zFrom, zTo)
	local c = config()
	local terrain = workspace.Terrain
	local surface = c.SurfaceY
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
							local m = if h - yb < VOX * 1.5 then top elseif h - yb < VOX * 4 then Enum.Material.Sand else Enum.Material.Rock
							if top == Enum.Material.Rock or top == Enum.Material.Slate or top == Enum.Material.Basalt then m = if h - yb < VOX * 3 then top else Enum.Material.Rock end
							mats[ix][iy][iz] = m
							occ[ix][iy][iz] = math.max(fill, 0.05)
						elseif yb + VOX <= surface then
							mats[ix][iy][iz] = Enum.Material.Water
							occ[ix][iy][iz] = 1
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
