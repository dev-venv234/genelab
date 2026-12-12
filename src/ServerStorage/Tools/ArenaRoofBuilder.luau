-- BUILD TOOL (edit time): encloses the Colosseum with a tall outer wall and a roof, so players inside can't see the outside world.
-- The wall is a ring around the arena; the part of the ring that would run into the main hall is left out (the hall's own wall closes it).
-- Run: require(this).Build()
local CS = game:GetService("CollectionService")
local Builder = {}

local CENTER = Vector3.new(-214, 0, -32)
local GROUND_Y = 2.6
local WALL_R = 95
local HALL_WALL_X = -124 -- the hall's west wall
local ROOF_Y = 86
local WALL_BOTTOM = -8

local STEEL = Color3.fromRGB(46, 54, 70)
local SHELL = Color3.fromRGB(98, 112, 136)
local CYAN = Color3.fromRGB(70, 225, 255)

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, collide: boolean, shadow: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = collide
	p.CanTouch = false
	p.CanQuery = collide
	p.CastShadow = shadow == true
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function Builder.Build(): string
	local stadium = workspace.Hall.Stadium
	local old = stadium:FindFirstChild("Enclosure")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Model")
	root.Name = "Enclosure"
	local wallH = ROOF_Y - WALL_BOTTOM
	local wallMidY = WALL_BOTTOM + wallH / 2
	-- ring angle where the wall would meet the hall wall
	local cut = math.acos((HALL_WALL_X - 3 - CENTER.X) / WALL_R) -- radians; wall exists for angles from cut to 2*pi - cut
	local step = math.rad(5)
	local width = 2 * WALL_R * math.tan(step / 2) + 0.6
	local count = 0
	local a = cut
	while a < math.pi * 2 - cut - 1e-3 do
		local pos = CENTER + Vector3.new(math.cos(a) * WALL_R, 0, math.sin(a) * WALL_R)
		local face = CFrame.lookAt(Vector3.new(pos.X, wallMidY, pos.Z), Vector3.new(CENTER.X, wallMidY, CENTER.Z))
		part(root, "WallPanel", Vector3.new(width, wallH, 3), face, SHELL, Enum.Material.Concrete, true, false)
		-- vertical rib on the inside at each joint
		local inward = face * CFrame.new(width / 2, 0, -2.0)
		part(root, "WallRib", Vector3.new(1.4, wallH - 4, 1.6), inward, STEEL, Enum.Material.Metal, false)
		count += 1
		a += step
	end
	-- glowing trim bands running round the inside of the wall
	for _, y in { GROUND_Y + 14, GROUND_Y + 40, ROOF_Y - 6 } do
		local aa = cut
		while aa < math.pi * 2 - cut - 1e-3 do
			local pos = CENTER + Vector3.new(math.cos(aa) * (WALL_R - 1.7), 0, math.sin(aa) * (WALL_R - 1.7))
			local face = CFrame.lookAt(Vector3.new(pos.X, y, pos.Z), Vector3.new(CENTER.X, y, CENTER.Z))
			local p = part(root, "WallTrim", Vector3.new(width, 0.7, 0.5), face, CYAN, Enum.Material.Neon, false)
			CS:AddTag(p, "LightDecor")
			aa += step
		end
	end
	-- close the gap between the ends of the ring and the hall wall
	for _, sign in { -1, 1 } do
		local endPos = CENTER + Vector3.new(math.cos(cut) * WALL_R, 0, sign * math.sin(cut) * WALL_R)
		local x0 = endPos.X
		local x1 = HALL_WALL_X + 2
		part(root, "WallFiller", Vector3.new(x1 - x0 + 2, wallH, 4), CFrame.new((x0 + x1) / 2 - 1, wallMidY, endPos.Z + sign * 1.2), SHELL, Enum.Material.Concrete, true, false)
	end
	-- roof: strips across the circle, clipped so it never pokes into the hall
	local roofR = WALL_R + 2
	local strip = 6
	local dz = -roofR + strip / 2
	while dz < roofR do
		local hc = math.sqrt(math.max(0, roofR * roofR - dz * dz))
		local xMin = CENTER.X - hc
		local xMax = math.min(CENTER.X + hc, HALL_WALL_X - 1)
		if xMax - xMin > 2 then
			part(root, "RoofStrip", Vector3.new(xMax - xMin, 2, strip + 0.1), CFrame.new((xMin + xMax) / 2, ROOF_Y + 1, CENTER.Z + dz), STEEL, Enum.Material.Metal, true, false)
		end
		dz += strip
	end
	-- roof beams (visible from below) and hanging light panels
	for i = -4, 4 do
		local zz = CENTER.Z + i * 20
		local hc = math.sqrt(math.max(0, roofR * roofR - (i * 20) ^ 2))
		local xMin = CENTER.X - hc + 2
		local xMax = math.min(CENTER.X + hc - 2, HALL_WALL_X - 3)
		if xMax - xMin > 4 then
			part(root, "RoofBeam", Vector3.new(xMax - xMin, 2.4, 2), CFrame.new((xMin + xMax) / 2, ROOF_Y - 1.2, zz), Color3.fromRGB(70, 80, 100), Enum.Material.Metal, false)
		end
	end
	for ring, r in { 26, 56 } do
		local n = 12 * ring
		for i = 1, n do
			local ang = i / n * math.pi * 2
			local pos = CENTER + Vector3.new(math.cos(ang) * r, 0, math.sin(ang) * r)
			if pos.X < HALL_WALL_X - 6 then
				local panel = part(root, "CeilingLight", Vector3.new(7, 0.5, 2.4), CFrame.new(pos.X, ROOF_Y - 0.4, pos.Z) * CFrame.Angles(0, -ang, 0), Color3.fromRGB(255, 244, 220), Enum.Material.Neon, false)
				CS:AddTag(panel, "LightDecor")
			end
		end
	end
	-- cornice ring at the top of the wall
	local aa = cut
	while aa < math.pi * 2 - cut - 1e-3 do
		local pos = CENTER + Vector3.new(math.cos(aa) * (WALL_R + 0.6), 0, math.sin(aa) * (WALL_R + 0.6))
		local face = CFrame.lookAt(Vector3.new(pos.X, ROOF_Y - 1, pos.Z), Vector3.new(CENTER.X, ROOF_Y - 1, CENTER.Z))
		part(root, "Cornice", Vector3.new(width, 3, 2), face, STEEL, Enum.Material.Metal, false)
		aa += step
	end
	root.Parent = stadium
	local total = 0
	for _, d in root:GetChildren() do
		total += 1
	end
	return string.format("enclosure built: %d wall panels, %d parts total", count, total)
end

return Builder
