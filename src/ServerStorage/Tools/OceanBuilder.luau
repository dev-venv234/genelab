--!nocheck
-- BUILD TOOL (edit time only): Deep Ocean Trench base, air pockets, kelp, coral, landmarks, walls.
local CS = game:GetService("CollectionService")
local K = require(script.Parent:WaitForChild("JungleKit"))
local B = require(game.ReplicatedStorage.Shared.Config.Biomes:Clone()).Ocean

local M = {}
local rng = Random.new(4044)
local MID = B.MidX
local terrain = workspace.Terrain

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.IgnoreWater = true
local function ground(x, z)
	params.FilterDescendantsInstances = { terrain }
	return workspace:Raycast(Vector3.new(x, B.Bounds.Ceiling, z), Vector3.new(0, -600, 0), params)
end
local function ok(hit) return hit and hit.Normal.Y > 0.7 and hit.Material ~= Enum.Material.Concrete end

local function root()
	local r = workspace:FindFirstChild("Ocean")
	if r then r:Destroy() end
	r = Instance.new("Folder"); r.Name = "Ocean"; r.Parent = workspace
	for _, n in { "Landmarks", "Decor", "Life", "Pockets" } do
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

local function ball(parent, name, d, pos, color, mat, props)
	props = props or {}
	props.Shape = Enum.PartType.Ball
	return K.P(parent, name, Vector3.new(d, d, d), CFrame.new(pos), color, mat, props)
end

local function airPocket(parent, center, radius, hitRadius)
	-- carve an air bubble in the water + a glass dome; the tagged part is what the oxygen hazard looks for
	terrain:FillCylinder(CFrame.new(center + Vector3.new(0, radius * 0.9, 0)), radius * 1.8, radius, Enum.Material.Air)
	ball(parent, "Dome", radius * 2, center, Color3.fromRGB(180, 230, 255), Enum.Material.Glass, { CanCollide = false, Transparency = 0.82 })
	local tag = K.P(parent, "AirPocket", Vector3.new(1, 1, 1), CFrame.new(center + Vector3.new(0, radius * 0.5, 0)), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 1 })
	tag:SetAttribute("Radius", hitRadius or radius + 4)
	CS:AddTag(tag, "AirPocket")
	local lamp = K.P(parent, "PocketLight", Vector3.new(1, 1, 1), CFrame.new(center + Vector3.new(0, radius * 0.8, 0)), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 1 })
	K.Light(lamp, Color3.fromRGB(200, 235, 255), radius * 3, 2)
	return tag
end

local CORAL = { Color3.fromRGB(255, 110, 140), Color3.fromRGB(255, 170, 60), Color3.fromRGB(190, 110, 255), Color3.fromRGB(80, 220, 200), Color3.fromRGB(255, 230, 90) }

local function kelp(parent, x, z)
	local hit = ground(x, z)
	if not ok(hit) then return false end
	local h = rng:NextNumber(14, 42)
	local cf = CFrame.new(hit.Position + Vector3.new(0, h / 2 - 1, 0)) * CFrame.Angles(rng:NextNumber(-0.15, 0.15), rng:NextNumber(0, 6.28), rng:NextNumber(-0.15, 0.15))
	K.P(parent, "Kelp", Vector3.new(0.7, h, 3.2), cf, Color3.fromRGB(46, rng:NextInteger(110, 150), 60), Enum.Material.Grass, { CanCollide = false, Tag = "FoliageExtra" })
	return true
end

local function coral(parent, x, z)
	local hit = ground(x, z)
	if not ok(hit) then return false end
	local p = hit.Position
	local color = CORAL[rng:NextInteger(1, #CORAL)]
	for i = 1, rng:NextInteger(2, 4) do
		local h = rng:NextNumber(3, 9)
		K.P(parent, "Coral", Vector3.new(rng:NextNumber(0.8, 1.6), h, rng:NextNumber(0.8, 1.6)), CFrame.new(p + Vector3.new(rng:NextNumber(-2, 2), h / 2 - 0.5, rng:NextNumber(-2, 2))) * CFrame.Angles(rng:NextNumber(-0.4, 0.4), rng:NextNumber(0, 6.28), rng:NextNumber(-0.4, 0.4)), color, Enum.Material.Rock, { CanCollide = false, Tag = "FoliageExtra" })
	end
	if rng:NextNumber() < 0.5 then
		ball(parent, "Brain", rng:NextNumber(2, 4), p + Vector3.new(rng:NextNumber(-3, 3), 0.8, rng:NextNumber(-3, 3)), color, Enum.Material.Rock, { CanCollide = false })
	end
	return true
end

local function glowLife(parent, x, z)
	local hit = ground(x, z)
	if not hit then return false end
	local y = hit.Position.Y + rng:NextNumber(2, 26)
	local col = ({ Color3.fromRGB(60, 255, 220), Color3.fromRGB(120, 140, 255), Color3.fromRGB(255, 90, 200) })[rng:NextInteger(1, 3)]
	local b = ball(parent, "Glow", rng:NextNumber(0.8, 2.2), Vector3.new(x, y, z), col, Enum.Material.Neon, { CanCollide = false, Tag = "LightDecor" })
	if rng:NextNumber() < 0.3 then K.Light(b, col, 26, 2) end
	return true
end

function M.Build()
	local r = root()
	local decor, lms, life, pockets = r.Decor, r.Landmarks, r.Life, r.Pockets

	-- 1. THE BASE: an air-filled plateau under a glass dome
	local base = B.Base
	local bhit = ground(base.Center.X, base.Center.Z)
	local floorY = bhit.Position.Y
	terrain:FillCylinder(CFrame.new(base.Center.X, floorY + base.AirHeight / 2, base.Center.Z), base.AirHeight, base.Radius, Enum.Material.Air)
	ball(r, "BaseDome", base.Radius * 2, Vector3.new(base.Center.X, floorY, base.Center.Z), Color3.fromRGB(170, 225, 255), Enum.Material.Glass, { CanCollide = false, Transparency = 0.8 })
	local basePocket = K.P(r, "BaseAir", Vector3.new(1, 1, 1), CFrame.new(base.Center.X, floorY + 12, base.Center.Z), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 1 })
	basePocket:SetAttribute("Radius", base.Radius + 6)
	CS:AddTag(basePocket, "AirPocket")
	do
		local l = nil
		for _, d in B.Landmarks do if d.Id == "o_base" then l = d end end
		local m = lm(lms, l.Id, l.Name)
		local c = Vector3.new(base.Center.X, floorY, base.Center.Z)
		-- ring of consoles
		for i = 1, 8 do
			local a = i / 8 * math.pi * 2 + 0.2
			local pos = c + Vector3.new(math.cos(a) * 22, 0, math.sin(a) * 22)
			local cf = CFrame.lookAt(pos + Vector3.new(0, 2.5, 0), c + Vector3.new(0, 2.5, 0))
			K.P(m, "Console", Vector3.new(7, 5, 3), cf, Color3.fromRGB(46, 54, 66), Enum.Material.Metal)
			local scr = K.P(m, "Screen", Vector3.new(6, 3, 0.2), cf * CFrame.new(0, 0.8, -1.6), Color3.fromRGB(80, 220, 255), Enum.Material.Neon, { CanCollide = false })
			if i % 2 == 0 then K.Light(scr, Color3.fromRGB(120, 220, 255), 30, 1.5) end
		end
		-- central depth gauge column
		local col = K.P(m, "GaugeColumn", Vector3.new(4, 28, 4), CFrame.new(c + Vector3.new(0, 14, 0)), Color3.fromRGB(60, 66, 78), Enum.Material.Metal)
		K.P(m, "GaugeGlow", Vector3.new(4.4, 3, 4.4), CFrame.new(c + Vector3.new(0, 20, 0)), Color3.fromRGB(80, 220, 255), Enum.Material.Neon, { CanCollide = false })
		local sign = K.P(m, "Sign", Vector3.new(24, 6, 0.6), CFrame.new(c + Vector3.new(0, 36, 0)) * CFrame.Angles(0, math.rad(180), 0), Color3.fromRGB(14, 20, 30), Enum.Material.Metal, { CanCollide = false })
		local g = Instance.new("SurfaceGui"); g.Face = Enum.NormalId.Front; g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize; g.CanvasSize = Vector2.new(800, 200); g.Parent = sign
		local t = Instance.new("TextLabel"); t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = 1; t.Font = Enum.Font.GothamBlack; t.TextSize = 60; t.TextColor3 = Color3.fromRGB(120, 230, 255); t.Text = "ABYSS RESEARCH BASE"; t.Parent = g
		K.Sign(m, CFrame.new(c + Vector3.new(0, 6, -30)), 22, 3.4, { "EXIT TO THE DEEP", "OXYGEN REFILLS HERE" }, Color3.fromRGB(120, 230, 255), Color3.fromRGB(14, 24, 34))
		for i = 1, 6 do
			local a = i / 6 * math.pi * 2
			local lamp = K.P(m, "DomeLamp", Vector3.new(3, 0.5, 3), CFrame.new(c + Vector3.new(math.cos(a) * 14, 30, math.sin(a) * 14)), Color3.fromRGB(230, 245, 255), Enum.Material.Neon, { CanCollide = false, Tag = "LightDecor" })
			K.Light(lamp, Color3.fromRGB(210, 235, 255), 50, 1.6)
		end
	end

	-- 2. AIR POCKETS across the sea floor
	for i, p in B.AirPockets do
		local hit = ground(p.X, p.Z)
		if hit then
			local pk = airPocket(pockets, hit.Position, B.AirPocketRadius, B.AirPocketRadius + 4)
			K.Sign(pockets, CFrame.new(hit.Position + Vector3.new(0, 7, 0)), 8, 1.6, { "AIR" }, Color3.fromRGB(120, 230, 255), Color3.fromRGB(14, 24, 34))
		end
	end

	-- 3. SCATTER: kelp, coral, glowing life
	local nK, nC, nG = 0, 0, 0
	for _, zone in B.Zones do
		local kd = ({ Reef = 80, Kelp = 330, Abyss = 30, Trench = 0 })[zone.Name]
		local cd = ({ Reef = 230, Kelp = 60, Abyss = 25, Trench = 0 })[zone.Name]
		local gd = ({ Reef = 20, Kelp = 40, Abyss = 90, Trench = 70 })[zone.Name]
		for _ = 1, kd do if kelp(decor, MID + rng:NextNumber(-460, 460), rng:NextNumber(zone.ZEnd + 8, zone.ZStart - 8)) then nK += 1 end end
		for _ = 1, cd do if coral(decor, MID + rng:NextNumber(-460, 460), rng:NextNumber(zone.ZEnd + 8, zone.ZStart - 8)) then nC += 1 end end
		for _ = 1, gd do if glowLife(life, MID + rng:NextNumber(-460, 460), rng:NextNumber(zone.ZEnd + 8, zone.ZStart - 8)) then nG += 1 end end
		task.wait()
	end

	-- 4. boundary: invisible walls, floor safety and a ceiling just above the surface
	local b = B.Bounds
	local function wall(name, size, pos)
		K.P(r, name, size, CFrame.new(pos), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { Transparency = 1, CanQuery = false })
	end
	local midY = (b.MinY + b.Ceiling) / 2
	local hY = b.Ceiling - b.MinY
	wall("EdgeWallW", Vector3.new(4, hY, 2100), Vector3.new(b.MinX - 2, midY, (b.MinZ + b.MaxZ) / 2))
	wall("EdgeWallE", Vector3.new(4, hY, 2100), Vector3.new(b.MaxX + 2, midY, (b.MinZ + b.MaxZ) / 2))
	wall("EndWall", Vector3.new(1100, hY, 4), Vector3.new(MID, midY, b.MinZ - 2))
	wall("SouthWall", Vector3.new(1100, hY, 4), Vector3.new(MID, midY, b.MaxZ + 2))
	wall("Ceiling", Vector3.new(1100, 4, 2100), Vector3.new(MID, b.Ceiling, (b.MinZ + b.MaxZ) / 2))

	-- 5. LANDMARKS
	local function at(id) for _, l in B.Landmarks do if l.Id == id then return l end end end
	local function pos(l) return ground(l.Position.X, l.Position.Z).Position end

	do -- coral arch
		local l = at("o_arch"); local m = lm(lms, l.Id, l.Name); local p = pos(l)
		for _, s in { -1, 1 } do
			K.P(m, "Pillar", Vector3.new(9, 26, 9), CFrame.new(p + Vector3.new(s * 14, 12, 0)), Color3.fromRGB(255, 120, 150), Enum.Material.Rock)
			ball(m, "Crown", 12, p + Vector3.new(s * 14, 26, 0), Color3.fromRGB(255, 170, 60), Enum.Material.Rock)
		end
		K.P(m, "Span", Vector3.new(36, 7, 8), CFrame.new(p + Vector3.new(0, 28, 0)), Color3.fromRGB(190, 110, 255), Enum.Material.Rock)
		K.Light(K.P(m, "ArchGlow", Vector3.new(2, 2, 2), CFrame.new(p + Vector3.new(0, 20, 0)), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 1 }), Color3.fromRGB(255, 160, 200), 50, 2)
	end
	do -- anemone garden
		local l = at("o_garden"); local m = lm(lms, l.Id, l.Name)
		for _ = 1, 34 do
			local a, d = rng:NextNumber(0, 6.28), rng:NextNumber(4, 42)
			local hit = ground(l.Position.X + math.cos(a) * d, l.Position.Z + math.sin(a) * d)
			if ok(hit) then
				local col = CORAL[rng:NextInteger(1, #CORAL)]
				local h = rng:NextNumber(5, 11)
				K.P(m, "Stalk", Vector3.new(1.2, h, 1.2), CFrame.new(hit.Position + Vector3.new(0, h / 2 - 0.5, 0)), Color3.fromRGB(230, 220, 210), Enum.Material.Rock, { CanCollide = false })
				local b2 = ball(m, "Bloom", rng:NextNumber(3, 6), hit.Position + Vector3.new(0, h, 0), col, Enum.Material.Neon, { CanCollide = false, Transparency = 0.15 })
			end
		end
	end
	do -- kelp maze: dense rows
		local l = at("o_kelp"); local m = lm(lms, l.Id, l.Name)
		for row = -3, 3 do
			for i = 1, 14 do
				local x = l.Position.X + row * 14
				local z = l.Position.Z - 40 + i * 6 + (if row % 2 == 0 then 0 else 3)
				if math.abs(row) % 2 == 1 and i % 5 == 0 then continue end
				kelp(m, x, z)
			end
		end
	end
	do -- the sunken ship
		local l = at("o_ship"); local m = lm(lms, l.Id, l.Name); local p = pos(l)
		local wood = Color3.fromRGB(86, 62, 44)
		local base2 = CFrame.new(p + Vector3.new(0, 8, 0)) * CFrame.Angles(0, 0.6, 0.22)
		K.P(m, "Hull", Vector3.new(16, 14, 70), base2, wood, Enum.Material.WoodPlanks)
		K.P(m, "Deck", Vector3.new(14, 1, 62), base2 * CFrame.new(0, 7.5, 0), Color3.fromRGB(110, 84, 58), Enum.Material.WoodPlanks)
		K.P(m, "Cabin", Vector3.new(11, 9, 16), base2 * CFrame.new(0, 12.5, 22), Color3.fromRGB(96, 72, 52), Enum.Material.WoodPlanks)
		for i, off in { -12, 4 } do
			K.P(m, "Mast", Vector3.new(1.4, 44, 1.4), base2 * CFrame.new(0, 28, off) * CFrame.Angles(0.15 * i, 0, 0.1), wood, Enum.Material.Wood)
			K.P(m, "Sail", Vector3.new(14, 18, 0.3), base2 * CFrame.new(0, 34, off), Color3.fromRGB(210, 200, 180), Enum.Material.Fabric, { CanCollide = false, Transparency = 0.2 })
		end
		for i = 1, 5 do ball(m, "Barnacle", rng:NextNumber(2, 4), p + Vector3.new(rng:NextNumber(-10, 10), rng:NextNumber(2, 14), rng:NextNumber(-30, 30)), Color3.fromRGB(140, 150, 130), Enum.Material.Rock, { CanCollide = false }) end
		local gl = K.P(m, "Lantern", Vector3.new(1.5, 1.5, 1.5), base2 * CFrame.new(0, 12, 28), Color3.fromRGB(255, 200, 100), Enum.Material.Neon, { CanCollide = false })
		K.Light(gl, Color3.fromRGB(255, 200, 120), 40, 2)
	end
	do -- hydrothermal vents (black smokers)
		local l = at("o_vents"); local m = lm(lms, l.Id, l.Name)
		for i = 1, 7 do
			local a, d = i / 7 * math.pi * 2, rng:NextNumber(10, 40)
			local hit = ground(l.Position.X + math.cos(a) * d, l.Position.Z + math.sin(a) * d)
			if hit then
				local h = rng:NextNumber(10, 22)
				local stack = K.P(m, "Smoker", Vector3.new(4, h, 4), CFrame.new(hit.Position + Vector3.new(0, h / 2, 0)), Color3.fromRGB(30, 26, 28), Enum.Material.Slate)
				local top = K.P(m, "SmokerGlow", Vector3.new(3, 1, 3), CFrame.new(hit.Position + Vector3.new(0, h + 0.4, 0)), Color3.fromRGB(255, 120, 40), Enum.Material.Neon, { CanCollide = false })
				K.Light(top, Color3.fromRGB(255, 130, 60), 40, 2)
				local e = Instance.new("ParticleEmitter")
				e.Texture = "rbxasset://textures/particles/smoke_main.dds"; e.Rate = 8; e.Lifetime = NumberRange.new(5, 8); e.Speed = NumberRange.new(4, 7)
				e.EmissionDirection = Enum.NormalId.Top; e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 12) })
				e.Color = ColorSequence.new(Color3.fromRGB(30, 28, 30)); e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) }); e.Parent = top
			end
		end
	end
	do -- drowned lab wing
		local l = at("o_lab"); local m = lm(lms, l.Id, l.Name); local p = pos(l)
		for _, w in { { 0, 10, 0, 36, 20, 26 }, { 24, 6, 8, 16, 12, 16 } } do
			K.P(m, "Block", Vector3.new(w[4], w[5], w[6]), CFrame.new(p + Vector3.new(w[1], w[2], w[3])) * CFrame.Angles(0, 0.15, 0.05), Color3.fromRGB(150, 156, 162), Enum.Material.Concrete)
		end
		for i = 1, 4 do
			local win = K.P(m, "Window", Vector3.new(5, 4, 0.4), CFrame.new(p + Vector3.new(-12 + i * 6, 12, -13.3)), Color3.fromRGB(80, 230, 255), Enum.Material.Neon, { CanCollide = false })
			if i % 2 == 0 then K.Light(win, Color3.fromRGB(100, 230, 255), 30, 2) end
		end
		K.Sign(m, CFrame.new(p + Vector3.new(0, 23, -13.5)), 20, 3.4, { "LAB WING 9", "FLOODED" }, Color3.fromRGB(255, 180, 70), Color3.fromRGB(30, 30, 36))
	end
	do -- the Leviathan's Maw: a giant ribcage around the lair
		local l = at("o_maw"); local m = lm(lms, l.Id, l.Name)
		local bone = Color3.fromRGB(214, 206, 188)
		local hit0 = ground(B.Boss.Lair.X, B.Boss.Lair.Z)
		local cy = hit0.Position.Y
		for i = 1, 9 do
			local z = B.Boss.Lair.Z + (i - 5) * 11
			for _, s in { -1, 1 } do
				local h = ground(B.Boss.Lair.X + s * 26, z)
				if h then
					K.P(m, "Rib", Vector3.new(3.4, 46, 3.4), CFrame.new(h.Position + Vector3.new(-s * 6, 20, 0)) * CFrame.Angles(0, 0, s * math.rad(18)), bone, Enum.Material.Rock)
				end
			end
		end
		local eye = ball(m, "MawGlow", 8, Vector3.new(B.Boss.Lair.X, cy + 8, B.Boss.Lair.Z - 40), Color3.fromRGB(80, 255, 220), Enum.Material.Neon, { CanCollide = false })
		K.Light(eye, Color3.fromRGB(80, 255, 220), 80, 2.5)
	end

	-- 6. the Leviathan's SHADOW: a huge silhouette that glides over the abyss (animated by a tiny server script)
	do
		local shadow = Instance.new("Model"); shadow.Name = "LeviathanShadow"; shadow.Parent = r
		local cy = 20
		local dark = Color3.fromRGB(4, 8, 16)
		local body = K.P(shadow, "Body", Vector3.new(120, 22, 34), CFrame.new(MID, cy, 2500), dark, Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 0.35, CastShadow = false, Shape = Enum.PartType.Ball })
		K.P(shadow, "Tail", Vector3.new(70, 8, 4), CFrame.new(MID, cy, 2500 + 85) * CFrame.Angles(0, math.rad(90), 0), dark, Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 0.4, CastShadow = false })
		for _, s in { -1, 1 } do
			K.P(shadow, "Fin", Vector3.new(50, 3, 18), CFrame.new(MID + s * 40, cy - 6, 2490) * CFrame.Angles(0, 0, s * 0.5), dark, Enum.Material.SmoothPlastic, { CanCollide = false, Transparency = 0.4, CastShadow = false })
		end
		shadow.PrimaryPart = body
		local s = Instance.new("Script")
		s.Name = "ShadowSwim"
		s.Source = [[
local model = script.Parent
local start = model:GetPivot()
local t = 0
while model.Parent do
	t += task.wait(0.1)
	local z = math.sin(t * 0.04) * 360
	local x = math.sin(t * 0.027) * 150
	model:PivotTo(start * CFrame.new(x, math.sin(t * 0.1) * 4, z) * CFrame.Angles(0, math.cos(t * 0.04) * 0.4, 0))
end
]]
		s.Parent = shadow
	end

	local total = 0
	for _, d in r:GetDescendants() do if d:IsA("BasePart") then total += 1 end end
	return string.format("kelp %d coral %d glow %d pockets %d parts %d floorY %.1f", nK, nC, nG, #CS:GetTagged("AirPocket"), total, floorY)
end

return M
