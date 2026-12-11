--!nocheck
-- BUILD TOOL (edit time only): Volcanic Wasteland decor, vents, landmarks, boundary walls.
local CS = game:GetService("CollectionService")
local K = require(script.Parent:WaitForChild("JungleKit"))
local B = require(game.ReplicatedStorage.Shared.Config.Biomes:Clone()).Volcanic

local M = {}
local rng = Random.new(3033)
local OBS = Color3.fromRGB(22, 20, 30)
local CHAR = Color3.fromRGB(30, 26, 24)
local EMBER = Color3.fromRGB(255, 110, 30)
local STEEL = Color3.fromRGB(70, 70, 76)
local MID = B.MidX

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
local function ground(x, z)
	params.FilterDescendantsInstances = { workspace.Terrain }
	return workspace:Raycast(Vector3.new(x, B.Bounds.Ceiling - 5, z), Vector3.new(0, -500, 0), params)
end
local function dry(hit)
	return hit and hit.Material ~= Enum.Material.CrackedLava and hit.Normal.Y > 0.8
end

local function root()
	local r = workspace:FindFirstChild("Volcanic")
	if r then r:Destroy() end
	r = Instance.new("Folder"); r.Name = "Volcanic"; r.Parent = workspace
	for _, n in { "Landmarks", "Decor", "Vents", "Glow" } do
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

local function spire(parent, x, z, big)
	local hit = ground(x, z)
	if not dry(hit) then return false end
	local h = if big then rng:NextNumber(26, 46) else rng:NextNumber(9, 24)
	local w = h * rng:NextNumber(0.16, 0.26)
	local cf = CFrame.new(hit.Position + Vector3.new(0, h * 0.42, 0)) * CFrame.Angles(rng:NextNumber(-0.12, 0.12), rng:NextNumber(0, 6.28), rng:NextNumber(-0.12, 0.12))
	K.P(parent, "Spire", Vector3.new(w, h, w), cf, OBS, Enum.Material.Glass, { Transparency = 0.1, Reflectance = 0.15 })
	local tip = K.P(parent, "SpireTip", Vector3.new(w * 0.6, h * 0.35, w * 0.6), cf * CFrame.new(0, h * 0.6, 0) * CFrame.Angles(0, math.rad(45), 0), OBS, Enum.Material.Glass, { CanCollide = false, Transparency = 0.1 })
	if rng:NextNumber() < 0.15 then
		K.P(parent, "EmberVein", Vector3.new(w * 0.15, h * 0.7, w * 1.02), cf * CFrame.new(0, 0, 0), EMBER, Enum.Material.Neon, { CanCollide = false, Tag = "DetailMed" })
	end
	return true
end

local function deadTree(parent, x, z)
	local hit = ground(x, z)
	if not dry(hit) then return false end
	local h = rng:NextNumber(8, 16)
	local p = hit.Position
	K.P(parent, "Trunk", Vector3.new(1.3, h, 1.3), CFrame.new(p + Vector3.new(0, h / 2 - 0.5, 0)) * CFrame.Angles(0, 0, rng:NextNumber(-0.1, 0.1)), CHAR, Enum.Material.Slate)
	for i = 1, 2 do
		local a = rng:NextNumber(0, 6.28)
		K.P(parent, "Branch", Vector3.new(0.7, rng:NextNumber(4, 7), 0.7), CFrame.new(p + Vector3.new(0, h * (0.55 + i * 0.12), 0)) * CFrame.Angles(0, a, math.rad(rng:NextNumber(35, 60))), CHAR, Enum.Material.Slate, { CanCollide = false, Tag = "FoliageExtra" })
	end
	return true
end

function M.Build()
	local r = root()
	local decor, lms, vents, glow = r.Decor, r.Landmarks, r.Vents, r.Glow

	local nSpire, nTree = 0, 0
	for _, zone in B.Zones do
		local sp = ({ Plains = 50, Spires = 190, Slopes = 90, Lake = 25 })[zone.Name] or 30
		local tr = ({ Plains = 70, Spires = 40, Slopes = 40, Lake = 10 })[zone.Name] or 20
		for _ = 1, sp do
			if spire(decor, MID + rng:NextNumber(-460, 460), rng:NextNumber(zone.ZEnd + 8, zone.ZStart - 8), zone.Name == "Spires" and rng:NextNumber() < 0.4) then nSpire += 1 end
		end
		for _ = 1, tr do
			if deadTree(decor, MID + rng:NextNumber(-460, 460), rng:NextNumber(zone.ZEnd + 8, zone.ZStart - 8)) then nTree += 1 end
		end
		task.wait()
	end

	-- boundary: invisible walls + ceiling
	local b = B.Bounds
	local function wall(name, size, pos)
		K.P(r, name, size, CFrame.new(pos), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { Transparency = 1, CanQuery = false })
	end
	wall("EdgeWallW", Vector3.new(4, b.Ceiling * 2, 2000), Vector3.new(b.MinX - 2, b.Ceiling / 2, (b.MinZ + b.MaxZ) / 2))
	wall("EdgeWallE", Vector3.new(4, b.Ceiling * 2, 2000), Vector3.new(b.MaxX + 2, b.Ceiling / 2, (b.MinZ + b.MaxZ) / 2))
	wall("EndWall", Vector3.new(1100, b.Ceiling * 2, 4), Vector3.new(MID, b.Ceiling / 2, b.MinZ - 2))
	wall("Ceiling", Vector3.new(1100, 4, 2000), Vector3.new(MID, b.Ceiling, (b.MinZ + b.MaxZ) / 2))

	-- vents: invisible tagged trigger part + glowing crater ring (the server cycles State; the client shows it)
	for i, v in B.Vents.Positions do
		local hit = ground(v.X, v.Z)
		if hit then
			local p = hit.Position
			local ring = K.P(vents, "VentRing", Vector3.new(0.6, 14, 14), CFrame.new(p + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(40, 24, 20), Enum.Material.Basalt, { CanCollide = false })
			ring.Shape = Enum.PartType.Cylinder
			local core = K.P(vents, "VentGlow", Vector3.new(0.3, 7, 7), CFrame.new(p + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.pi / 2), EMBER, Enum.Material.Neon, { CanCollide = false, Transparency = 0.35 })
			core.Shape = Enum.PartType.Cylinder
			K.Light(core, EMBER, 22, 1.5)
			local trig = K.P(vents, "Vent" .. i, Vector3.new(2, 2, 2), CFrame.new(p + Vector3.new(0, 1, 0)), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 1 })
			trig:SetAttribute("State", "Idle")
			trig:SetAttribute("Radius", B.Vents.Radius)
			CS:AddTag(trig, "LavaVent")
		end
	end

	-- lava glow: small lights along the rivers and around the lakes
	local function lamp(pos)
		local hit = ground(pos.X, pos.Z)
		if hit then
			local p = K.P(glow, "LavaGlow", Vector3.new(1, 1, 1), CFrame.new(hit.Position + Vector3.new(0, 4, 0)), EMBER, Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 1 })
			K.Light(p, Color3.fromRGB(255, 120, 40), 44, 2.2)
		end
	end
	for _, river in B.LavaRivers do
		for i = 1, #river.Points - 1 do
			local a, c = river.Points[i], river.Points[i + 1]
			local n = math.ceil((c - a).Magnitude / 50)
			for s = 0, n do lamp(a:Lerp(c, s / n)) end
		end
	end
	for _, lk in B.LavaLakes do
		for i = 1, 6 do
			local ang = i / 6 * math.pi * 2
			lamp(lk.Center + Vector3.new(math.cos(ang) * lk.Radius * 0.5, 0, math.sin(ang) * lk.Radius * 0.5))
		end
	end

	-- the volcano: smoke plume + crater glow
	do
		local vol = B.Volcano
		local top = ground(vol.Center.X, vol.Center.Z).Position
		local src = K.P(glow, "CraterSmoke", Vector3.new(30, 2, 30), CFrame.new(top + Vector3.new(0, 6, 0)), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 1 })
		local e = Instance.new("ParticleEmitter")
		e.Texture = "rbxasset://textures/particles/smoke_main.dds"
		e.Rate = 14
		e.Lifetime = NumberRange.new(14, 20)
		e.Speed = NumberRange.new(8, 14)
		e.EmissionDirection = Enum.NormalId.Top
		e.SpreadAngle = Vector2.new(12, 12)
		e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 24), NumberSequenceKeypoint.new(1, 90) })
		e.Color = ColorSequence.new(Color3.fromRGB(60, 54, 56), Color3.fromRGB(30, 28, 30))
		e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
		e.Parent = src
		K.Light(src, Color3.fromRGB(255, 110, 40), 140, 3)
	end

	-- LANDMARKS --------------------------------------------------------
	local function at(id)
		for _, l in B.Landmarks do if l.Id == id then return l end end
	end
	local function pos(l) return ground(l.Position.X, l.Position.Z).Position end

	do -- geothermal facility, half melted
		local l = at("v_facility"); local m = lm(lms, l.Id, l.Name); local p = pos(l)
		K.P(m, "Slab", Vector3.new(40, 1, 30), CFrame.new(p + Vector3.new(0, 0.4, 0)), Color3.fromRGB(60, 62, 70), Enum.Material.Concrete)
		for _, w in { { -20, 8, 0, 1.5, 16, 30 }, { 0, 6, -15, 40, 12, 1.5 }, { 12, 5, 15, 16, 10, 1.5 } } do
			K.P(m, "Wall", Vector3.new(w[4], w[5], w[6]), CFrame.new(p + Vector3.new(w[1], w[2], w[3])), Color3.fromRGB(150, 150, 156), Enum.Material.Concrete)
		end
		for i = 1, 6 do -- melted slag draping down the walls
			K.P(m, "Slag", Vector3.new(rng:NextNumber(3, 7), rng:NextNumber(3, 8), 1.2), CFrame.new(p + Vector3.new(-12 + i * 4, 3, -15.9)), Color3.fromRGB(255, 120, 40), Enum.Material.Neon, { CanCollide = false, Transparency = 0.2 })
		end
		for i = 1, 3 do
			local pipe = K.P(m, "Pipe", Vector3.new(2, 22, 2), CFrame.new(p + Vector3.new(-14 + i * 12, 11, 8)) * CFrame.Angles(0, 0, rng:NextNumber(-0.3, 0.3)), STEEL, Enum.Material.Metal)
		end
		K.Sign(m, CFrame.new(p + Vector3.new(0, 9, 15.8)), 18, 3.4, { "GEOTHERMAL PLANT 3", "EVACUATE" }, Color3.fromRGB(255, 170, 60), Color3.fromRGB(40, 34, 34))
	end
	do -- scorched convoy
		local l = at("v_convoy"); local m = lm(lms, l.Id, l.Name); local p = pos(l)
		for i = 1, 4 do
			local cf = CFrame.new(p + Vector3.new(-16 + i * 10, 3, rng:NextNumber(-6, 6))) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0)
			K.P(m, "Truck", Vector3.new(7, 5, 14), cf, CHAR, Enum.Material.Metal)
			K.P(m, "Cab", Vector3.new(7, 4, 4), cf * CFrame.new(0, 0.5, -9), Color3.fromRGB(70, 60, 50), Enum.Material.Metal)
			K.P(m, "Embers", Vector3.new(5, 0.4, 10), cf * CFrame.new(0, 2.8, 0), EMBER, Enum.Material.Neon, { CanCollide = false, Transparency = 0.5 })
		end
	end
	do -- basalt bridge across the first lava river
		local l = at("v_bridge"); local m = lm(lms, l.Id, l.Name); local p = pos(l)
		local y = p.Y + 1.2
		K.P(m, "BridgeSlab", Vector3.new(60, 2, 9), CFrame.new(l.Position.X, y, l.Position.Z), Color3.fromRGB(50, 48, 54), Enum.Material.Basalt)
		for _, s in { -1, 1 } do
			K.P(m, "Rail", Vector3.new(60, 2.5, 0.6), CFrame.new(l.Position.X, y + 2, l.Position.Z + s * 4.2), Color3.fromRGB(34, 32, 38), Enum.Material.Basalt, { CanCollide = false })
		end
		K.Sign(m, CFrame.new(l.Position.X, y + 5, l.Position.Z - 6), 16, 3, { "MIND THE LAVA" }, Color3.fromRGB(255, 170, 60), Color3.fromRGB(34, 28, 28))
	end
	do -- obsidian spire garden: a ring of huge spires
		local l = at("v_spires"); local m = lm(lms, l.Id, l.Name)
		for i = 1, 12 do
			local a = i / 12 * math.pi * 2
			spire(m, l.Position.X + math.cos(a) * 36, l.Position.Z + math.sin(a) * 36, true)
		end
		local hit = ground(l.Position.X, l.Position.Z)
		K.Sign(m, CFrame.new(hit.Position + Vector3.new(0, 5, 0)), 16, 3, { "SPIRE GARDEN" }, Color3.fromRGB(190, 170, 255), Color3.fromRGB(26, 22, 36))
	end
	do -- vent field marker
		local l = at("v_ventfield"); local m = lm(lms, l.Id, l.Name); local p = pos(l)
		K.Sign(m, CFrame.new(p + Vector3.new(0, 6, 0)), 16, 3.2, { "VENT FIELD", "STAY BACK" }, Color3.fromRGB(255, 120, 60), Color3.fromRGB(34, 26, 24))
		for i = 1, 6 do
			local a = rng:NextNumber(0, 6.28)
			local hit = ground(l.Position.X + math.cos(a) * 30, l.Position.Z + math.sin(a) * 30)
			if dry(hit) then K.P(m, "Stack", Vector3.new(2.5, rng:NextNumber(5, 9), 2.5), CFrame.new(hit.Position + Vector3.new(0, 3, 0)), Color3.fromRGB(80, 74, 70), Enum.Material.Slate) end
		end
	end
	do -- lavafall: a glowing sheet at the river's source
		local l = at("v_lavafall"); local m = lm(lms, l.Id, l.Name); local p = pos(l)
		local sheet = K.P(m, "Lavafall", Vector3.new(12, 30, 1.2), CFrame.new(p + Vector3.new(0, 15, -10)), EMBER, Enum.Material.Neon, { CanCollide = false, Transparency = 0.15 })
		K.Light(sheet, Color3.fromRGB(255, 130, 50), 70, 3)
		K.Sign(m, CFrame.new(p + Vector3.new(14, 6, 6)), 14, 3, { "THE LAVAFALL" }, Color3.fromRGB(255, 170, 60), Color3.fromRGB(34, 26, 24))
	end
	do -- caldera rim overlook
		local l = at("v_rim"); local m = lm(lms, l.Id, l.Name); local p = pos(l)
		K.P(m, "Deck", Vector3.new(20, 1, 20), CFrame.new(p + Vector3.new(0, 0.5, 0)), Color3.fromRGB(70, 66, 74), Enum.Material.Metal)
		for _, s in { -1, 1 } do
			K.P(m, "Rail", Vector3.new(20, 3, 0.5), CFrame.new(p + Vector3.new(0, 2.5, s * 9.7)), Color3.fromRGB(120, 120, 128), Enum.Material.Metal, { CanCollide = false })
		end
		K.Sign(m, CFrame.new(p + Vector3.new(0, 4, 10)), 14, 3, { "CALDERA RIM" }, Color3.fromRGB(255, 170, 60), Color3.fromRGB(34, 26, 24))
	end
	do -- the Magma Lake: obsidian ring around the Titan's lair
		local l = at("v_lake"); local m = lm(lms, l.Id, l.Name)
		for i = 1, 12 do
			local a = i / 12 * math.pi * 2
			local hit = ground(B.Boss.Lair.X + math.cos(a) * 55, B.Boss.Lair.Z + math.sin(a) * 55)
			if dry(hit) then
				K.P(m, "Pillar", Vector3.new(6, rng:NextNumber(24, 38), 6), CFrame.new(hit.Position + Vector3.new(0, 12, 0)) * CFrame.Angles(0, a, rng:NextNumber(-0.1, 0.1)), OBS, Enum.Material.Glass, { Transparency = 0.1 })
			end
		end
	end

	local total = 0
	for _, d in r:GetDescendants() do if d:IsA("BasePart") then total += 1 end end
	return string.format("spires %d trees %d vents %d parts %d", nSpire, nTree, #CS:GetTagged("LavaVent"), total)
end

return M
