--!nocheck
-- BUILD TOOL (edit time only): the Toxic Quarantine Zone ground (street grid, pools, pit, boundary hills).
-- Usage: require(game.ServerStorage.Tools.ToxicTerrain:Clone()).BuildRows(zFrom, zTo)   (zFrom > zTo)
local T = {}

local VOX = 4
local Y0, Y1 = -48, 136

local function clamp01(v) return math.clamp(v, 0, 1) end
local function smooth(v) v = clamp01(v) return v * v * (3 - 2 * v) end

local cfg = nil
local function config()
	if not cfg then
		cfg = require(game.ReplicatedStorage.Shared.Config.Biomes:Clone()).Toxic
	end
	return cfg
end

-- Is this column on a street (vs. a building plot)? Used by the terrain materials and the builder.
function T.OnStreet(x, z)
	local c = config()
	local g = c.City
	local ux = (x - (c.MidX - 500)) % g.Block
	local uz = (g.FirstZ - z) % g.Block
	return ux < g.Street or uz < g.Street
end

function T.Column(x, z)
	local c = config()
	local b = c.Bounds
	local dx = x - c.MidX
	local h = 3 + 1.6 * math.noise(x / 130, z / 130, 1.1) + 0.5 * math.noise(x / 24, z / 24, 2.2)
	local steep = false

	-- boundary hills (behind the quarantine wall and around the city)
	local ex = smooth((math.abs(dx) - 470) / 60)
	local ez = smooth((b.MinZ + 14 - z) / 35)
	local es = smooth((z - (b.MaxZ - 30)) / 25)
	h += (ex + ez + es) * 95
	if ex > 0.25 or ez > 0.25 or es > 0.25 then steep = true end

	-- toxic pools: shallow depressions (a glowing part sits in each)
	local inPool = false
	for _, p in c.ToxicPools do
		local d = math.sqrt((x - p.Center.X) ^ 2 + (z - p.Center.Z) ^ 2)
		if d < p.Radius + 5 then
			h -= 2.6 * smooth(1 - (d - p.Radius * 0.6) / (p.Radius * 0.4 + 5))
			if d < p.Radius then inPool = true end
		end
	end

	-- basement pit under the boss + a ramp down from the east
	local pit = c.Pit
	local dp = math.sqrt((x - pit.Center.X) ^ 2 + (z - pit.Center.Z) ^ 2)
	local inPit = false
	if dp < pit.Radius + 6 then
		local f = smooth(1 - (dp - pit.Radius) / 6)
		h -= pit.Depth * f
		inPit = dp < pit.Radius
	end
	if x > pit.Center.X + pit.Radius - 4 and x < pit.RampFromX + 52 and math.abs(z - pit.Center.Z) < 9 then
		local f = clamp01((x - (pit.Center.X + pit.Radius - 4)) / 52)
		h = math.min(h, 3 - pit.Depth * (1 - f))
		inPit = true
	end

	local material = Enum.Material.Concrete
	if inPit then
		material = Enum.Material.Concrete
	elseif steep then
		material = if math.noise(x / 20, z / 20, 7.3) > 0 then Enum.Material.Rock else Enum.Material.Mud
	elseif inPool then
		material = Enum.Material.Mud
	elseif T.OnStreet(x, z) then
		material = if math.noise(x / 14, z / 14, 3.9) > 0.35 then Enum.Material.LeafyGrass else Enum.Material.Asphalt
	elseif math.noise(x / 50, z / 50, 6.4) > 0.25 then
		material = Enum.Material.LeafyGrass
	elseif math.noise(x / 30, z / 30, 2.8) > 0.3 then
		material = Enum.Material.Pavement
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
							local m = if h - yb < VOX * 1.5 then top elseif h - yb < VOX * 4 then Enum.Material.Ground else Enum.Material.Rock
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
