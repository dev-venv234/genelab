--!nocheck
-- BUILD TOOL (edit time only): dresses the Grand Hall's south wall (the wall behind the spawn).
-- The logo wall + helix + reception already exist; this adds everything around them.
local CS = game:GetService("CollectionService")
local M = {}

local Z = 649.4 -- the wall's face is at z=650; details stand just in front of it
local STEEL = Color3.fromRGB(34, 40, 52)
local STEEL2 = Color3.fromRGB(52, 60, 74)
local CYAN = Color3.fromRGB(70, 220, 255)
local YELLOW = Color3.fromRGB(255, 200, 40)

local function P(parent, name, size, cf, color, mat, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in props do
			if k == "Tag" then CS:AddTag(p, v) else p[k] = v end
		end
	end
	p.Parent = parent
	return p
end

local function light(part, color, range, brightness)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = part
	CS:AddTag(l, "LightDecor")
end

local function text(part, face, str, size, color, canvas)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	g.CanvasSize = canvas or Vector2.new(800, 200)
	g.LightInfluence = 0
	g.MaxDistance = 250
	g.Parent = part
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = color
	t.Text = str
	t.Parent = g
	return g
end

function M.Build()
	local entrance = workspace.Hall.Zones.Entrance
	local old = entrance:FindFirstChild("BackWall")
	if old then old:Destroy() end
	local root = Instance.new("Folder"); root.Name = "BackWall"; root.Parent = entrance
	local front = CFrame.Angles(0, math.pi, 0) -- parts' Front faces the hall (toward -Z)

	-- 1. steel wainscot (lower wall) with seams, a neon top rail, hazard stripes and cable trays
	P(root, "Wainscot", Vector3.new(244, 34, 1), CFrame.new(0, 17, Z), STEEL, Enum.Material.Metal)
	for x = -120, 120, 12 do
		P(root, "Seam", Vector3.new(0.3, 34, 0.3), CFrame.new(x, 17, Z - 0.6), Color3.fromRGB(14, 18, 26), Enum.Material.Metal)
		for _, y in { 6, 14, 22, 30 } do
			P(root, "Bolt", Vector3.new(0.5, 0.5, 0.3), CFrame.new(x - 5, y, Z - 0.7), Color3.fromRGB(120, 128, 140), Enum.Material.Metal, { Shape = Enum.PartType.Ball })
			P(root, "Bolt", Vector3.new(0.5, 0.5, 0.3), CFrame.new(x + 5, y, Z - 0.7), Color3.fromRGB(120, 128, 140), Enum.Material.Metal, { Shape = Enum.PartType.Ball })
		end
	end
	P(root, "TopRail", Vector3.new(244, 0.8, 0.8), CFrame.new(0, 34.4, Z - 0.5), CYAN, Enum.Material.Neon)
	for x = -122, 120, 8 do
		P(root, "HazardStripe", Vector3.new(4, 2.4, 0.4), CFrame.new(x + 2, 1.4, Z - 0.7), YELLOW, Enum.Material.Metal)
		P(root, "HazardStripe", Vector3.new(4, 2.4, 0.4), CFrame.new(x + 6, 1.4, Z - 0.7), Color3.fromRGB(24, 24, 28), Enum.Material.Metal)
	end
	for _, y in { 27.5, 31 } do
		P(root, "CableTray", Vector3.new(244, 0.8, 2.4), CFrame.new(0, y, Z - 1.3), STEEL2, Enum.Material.Metal)
		local colors = { Color3.fromRGB(255, 80, 70), Color3.fromRGB(80, 160, 255), Color3.fromRGB(255, 210, 60), Color3.fromRGB(80, 220, 120) }
		for i, c in colors do
			P(root, "Cable", Vector3.new(244, 0.35, 0.35), CFrame.new(0, y + 0.55, Z - 0.6 - i * 0.45), c, Enum.Material.SmoothPlastic)
		end
	end

	-- 2. big backlit windows across the upper wall (leaving the logo wall's middle untouched)
	local tints = { Color3.fromRGB(70, 200, 255), Color3.fromRGB(80, 240, 200), Color3.fromRGB(120, 160, 255) }
	local n = 0
	for _, x in { -108, -90, -72, 72, 90, 108 } do
		n += 1
		P(root, "WindowFrame", Vector3.new(15, 38, 1.2), CFrame.new(x, 108, Z - 0.5), STEEL2, Enum.Material.Metal)
		local glass = P(root, "WindowGlow", Vector3.new(13, 36, 0.4), CFrame.new(x, 108, Z - 1.3), tints[n % 3 + 1], Enum.Material.Neon, { Transparency = 0.45, Tag = "DetailMed" })
		P(root, "Mullion", Vector3.new(0.5, 36, 0.5), CFrame.new(x, 108, Z - 1.7), STEEL, Enum.Material.Metal)
		P(root, "Mullion", Vector3.new(13, 0.5, 0.5), CFrame.new(x, 108, Z - 1.7), STEEL, Enum.Material.Metal)
		P(root, "Sill", Vector3.new(16, 1, 2), CFrame.new(x, 89, Z - 1.4), STEEL2, Enum.Material.Metal)
	end

	-- 3. welcome ticker above the logo wall + side info screens
	local ticker = P(root, "WelcomeTicker", Vector3.new(130, 7, 1), CFrame.new(0, 94, Z - 0.6), Color3.fromRGB(10, 14, 22), Enum.Material.Metal)
	text(ticker, Enum.NormalId.Front, "WELCOME TO ZETA LABS   ·   SPLICE   ·   BATTLE   ·   TRADE   ·   EXPLORE FIVE BIOMES", 40, CYAN, Vector2.new(2600, 200))
	ticker.Name = "WelcomeTicker"
	P(root, "TickerGlow", Vector3.new(130, 0.4, 0.4), CFrame.new(0, 90.2, Z - 1), CYAN, Enum.Material.Neon)
	P(root, "TickerGlow", Vector3.new(130, 0.4, 0.4), CFrame.new(0, 97.8, Z - 1), CYAN, Enum.Material.Neon)
	for _, s in { -1, 1 } do
		local board = P(root, "InfoScreen", Vector3.new(30, 14, 1), CFrame.new(s * 92, 58, Z - 0.6), Color3.fromRGB(10, 14, 22), Enum.Material.Metal)
		text(board, Enum.NormalId.Front, if s < 0 then "LABS 1–12\n← WEST HALL" else "LABS 13–24\nEAST HALL →", 40, if s < 0 then CYAN else Color3.fromRGB(120, 255, 170), Vector2.new(900, 420))
		P(root, "ScreenGlow", Vector3.new(30.6, 0.4, 0.4), CFrame.new(s * 92, 65.2, Z - 1), CYAN, Enum.Material.Neon)
		P(root, "ScreenGlow", Vector3.new(30.6, 0.4, 0.4), CFrame.new(s * 92, 50.8, Z - 1), CYAN, Enum.Material.Neon)
	end

	-- 4. glowing bioreactor tubes along both flanks
	local fluids = { Color3.fromRGB(90, 255, 160), Color3.fromRGB(80, 220, 255), Color3.fromRGB(190, 120, 255) }
	local i = 0
	for _, side in { -1, 1 } do
		for _, x in { 80, 99, 116 } do
			i += 1
			local fx = side * x
			local color = fluids[i % 3 + 1]
			local base = P(root, "TubeBase", Vector3.new(10, 3, 10), CFrame.new(fx, 1.5, 644), STEEL2, Enum.Material.Metal, { CanCollide = true })
			local tube = P(root, "TubeGlass", Vector3.new(46, 8, 8), CFrame.new(fx, 26, 644) * CFrame.Angles(0, 0, math.pi / 2), Color3.fromRGB(190, 230, 255), Enum.Material.Glass, { Transparency = 0.55, Shape = Enum.PartType.Cylinder })
			local fluid = P(root, "TubeFluid", Vector3.new(40, 6, 6), CFrame.new(fx, 25, 644) * CFrame.Angles(0, 0, math.pi / 2), color, Enum.Material.Neon, { Transparency = 0.25, Shape = Enum.PartType.Cylinder })
			P(root, "TubeCap", Vector3.new(2, 9, 9), CFrame.new(fx, 49.5, 644) * CFrame.Angles(0, 0, math.pi / 2), STEEL2, Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
			P(root, "TubePipe", Vector3.new(1.2, 14, 1.2), CFrame.new(fx, 57, 648.4), STEEL, Enum.Material.Metal)
			local e = Instance.new("ParticleEmitter")
			e.Rate = 4; e.Lifetime = NumberRange.new(4, 6); e.Speed = NumberRange.new(2, 4); e.EmissionDirection = Enum.NormalId.Top
			e.SpreadAngle = Vector2.new(6, 6); e.Size = NumberSequence.new(0.35); e.Color = ColorSequence.new(Color3.new(1, 1, 1)); e.LightEmission = 0.6
			e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) }); e.Shape = Enum.ParticleEmitterShape.Cylinder
			e.Parent = base
			if i % 2 == 0 then light(fluid, color, 24, 1.4) end
		end
	end

	-- 5. two heavy staff-only blast doors under the logo wall
	for _, s in { -1, 1 } do
		local x = s * 44
		P(root, "DoorFrame", Vector3.new(24, 28, 1.6), CFrame.new(x, 14, Z - 0.9), STEEL2, Enum.Material.Metal)
		P(root, "DoorSlab", Vector3.new(19, 25, 1), CFrame.new(x, 13, Z - 1.8), Color3.fromRGB(70, 78, 92), Enum.Material.DiamondPlate)
		P(root, "DoorSeam", Vector3.new(0.4, 25, 0.4), CFrame.new(x, 13, Z - 2.4), Color3.fromRGB(14, 18, 26), Enum.Material.Metal)
		for k = 0, 5 do
			P(root, "DoorStripe", Vector3.new(19, 1, 0.3), CFrame.new(x, 2 + k * 1.4, Z - 2.4), if k % 2 == 0 then YELLOW else Color3.fromRGB(24, 24, 28), Enum.Material.Metal)
		end
		local lamp = P(root, "DoorLamp", Vector3.new(2, 2, 1), CFrame.new(x, 29.5, Z - 1.6), Color3.fromRGB(255, 60, 50), Enum.Material.Neon)
		light(lamp, Color3.fromRGB(255, 80, 60), 20, 1.2)
		local sign = P(root, "DoorSign", Vector3.new(16, 3.4, 0.6), CFrame.new(x, 24, Z - 2.6), Color3.fromRGB(14, 18, 26), Enum.Material.Metal)
		text(sign, Enum.NormalId.Front, "STAFF ONLY", 40, Color3.fromRGB(255, 120, 100), Vector2.new(640, 130))
	end

	-- 6. overhead pipe run + wall-wash lights
	for k, y in { 126, 130 } do
		P(root, "Pipe", Vector3.new(244, 1.8, 1.8), CFrame.new(0, y, Z - 1), Color3.fromRGB(86, 96, 112 - k * 8), Enum.Material.Metal)
	end
	for x = -120, 120, 24 do
		P(root, "PipeBracket", Vector3.new(1, 6, 1), CFrame.new(x, 128, Z - 0.6), STEEL, Enum.Material.Metal)
		P(root, "ValveWheel", Vector3.new(0.5, 3, 3), CFrame.new(x + 12, 126, Z - 2.2) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(200, 60, 50), Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
	end
	for _, x in { -105, -75, -45, 45, 75, 105 } do
		local w = P(root, "WallWash", Vector3.new(8, 1, 1.4), CFrame.new(x, 82, Z - 1.4), Color3.fromRGB(220, 240, 255), Enum.Material.Neon)
		light(w, Color3.fromRGB(190, 225, 255), 40, 1.2)
	end

	local total = 0
	for _, d in root:GetDescendants() do if d:IsA("BasePart") then total += 1 end end
	return total
end

return M
