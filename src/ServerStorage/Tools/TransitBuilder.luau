--!nocheck
-- BUILD TOOL (edit time only): builds the Biome Transit Station (Stage F), its 5 gates, the return
-- portals and the placeholder arrival platforms for the four new biomes (Stage G replaces those).
local CS = game:GetService("CollectionService")
local K = require(script.Parent:WaitForChild("JungleKit"))
local Biomes = require(game.ReplicatedStorage.Shared.Config.Biomes:Clone())
local T = Biomes.Transit

local M = {}
local C = T.Station.Center
local R = T.Station.Radius
local H = T.Station.Height

local STEEL = Color3.fromRGB(70, 76, 86)
local DARK = Color3.fromRGB(28, 32, 40)
local WHITE = Color3.fromRGB(226, 230, 236)

local THEMES = {
	jungle = { Pillar = Color3.fromRGB(90, 80, 56), Mat = Enum.Material.Wood, Accent = Enum.Material.Grass },
	tundra = { Pillar = Color3.fromRGB(190, 230, 250), Mat = Enum.Material.Ice, Accent = Enum.Material.Snow },
	volcanic = { Pillar = Color3.fromRGB(34, 28, 28), Mat = Enum.Material.Basalt, Accent = Enum.Material.Neon },
	ocean = { Pillar = Color3.fromRGB(20, 52, 92), Mat = Enum.Material.Glass, Accent = Enum.Material.Neon },
	toxic = { Pillar = Color3.fromRGB(70, 82, 50), Mat = Enum.Material.CorrodedMetal, Accent = Enum.Material.Neon },
}

local function surfaceText(part: BasePart, face: Enum.NormalId, lines: { { Text: string, Color: Color3, Size: number } }, bg: Color3?)
	local g = Instance.new("SurfaceGui")
	g.Name = "Gui"
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	g.CanvasSize = Vector2.new(800, 300)
	g.LightInfluence = 0
	g.MaxDistance = 200
	g.Parent = part
	if bg then
		local f = Instance.new("Frame")
		f.Size = UDim2.fromScale(1, 1)
		f.BackgroundColor3 = bg
		f.BorderSizePixel = 0
		f.Parent = g
	end
	local y = 0
	for i, l in lines do
		local t = Instance.new("TextLabel")
		t.Name = "Line" .. i
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromOffset(10, y)
		t.Size = UDim2.new(1, -20, 0, l.Size + 10)
		t.Font = Enum.Font.GothamBlack
		t.TextSize = l.Size
		t.TextColor3 = l.Color
		t.Text = l.Text
		t.TextWrapped = true
		t.Parent = g
		y += l.Size + 10
	end
	return g
end

local function cyl(parent, name, diameter, height, cf, color, mat, props)
	local p = K.P(parent, name, Vector3.new(height, diameter, diameter), cf * CFrame.Angles(0, 0, math.pi / 2), color, mat, props, "Part")
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- A themed portal arch. Used for the five gates and the return portals.
local function archway(parent: Instance, id: string, cf: CFrame, color: Color3, w: number, h: number)
	local th = THEMES[id] or THEMES.jungle
	for _, s in { -1, 1 } do
		K.P(parent, "Pillar", Vector3.new(4, h, 5), cf * CFrame.new(s * (w / 2 + 2), h / 2, 0), th.Pillar, th.Mat)
		K.P(parent, "PillarGlow", Vector3.new(0.5, h - 4, 0.5), cf * CFrame.new(s * (w / 2 - 0.2), h / 2, -2.6), color, Enum.Material.Neon, { CanCollide = false })
	end
	K.P(parent, "Beam", Vector3.new(w + 8, 4, 6), cf * CFrame.new(0, h + 2, 0), th.Pillar, th.Mat)
	K.P(parent, "BeamGlow", Vector3.new(w + 4, 0.5, 0.5), cf * CFrame.new(0, h - 0.2, -2.8), color, Enum.Material.Neon, { CanCollide = false })
	K.P(parent, "Base", Vector3.new(w + 12, 1, 10), cf * CFrame.new(0, 0.5, 0), DARK, Enum.Material.Metal)
	K.P(parent, "BaseGlow", Vector3.new(w + 6, 0.2, 0.6), cf * CFrame.new(0, 1.05, -3.4), color, Enum.Material.Neon, { CanCollide = false })
	local fill = K.P(parent, "PortalFill", Vector3.new(w, h - 1, 0.5), cf * CFrame.new(0, h / 2 + 0.5, 0), color, Enum.Material.Neon, { CanCollide = false, Transparency = 0.35, CastShadow = false })
	CS:AddTag(fill, "TransitPortal")
	K.Light(fill, color, 40, 2)
	return fill
end

function M.Build()
	local old = workspace:FindFirstChild("TransitStation")
	if old then
		old:Destroy()
	end
	local oldA = workspace:FindFirstChild("BiomeArrivals")
	if oldA then
		oldA:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "TransitStation"
	local shell = Instance.new("Folder"); shell.Name = "Shell"; shell.Parent = root
	local gates = Instance.new("Folder"); gates.Name = "Gates"; gates.Parent = root
	local decor = Instance.new("Folder"); decor.Name = "Decor"; decor.Parent = root

	-- 1. Open a doorway in the hall's east wall (the old wall is split around it).
	local E = T.Entrance
	local structure = workspace.Hall.Structure
	if not structure:FindFirstChild("WallEntranceCut") then
		local cutMarker = Instance.new("BoolValue"); cutMarker.Name = "WallEntranceCut"; cutMarker.Parent = structure
		local halfW = E.Width / 2
		for _, p in structure:GetChildren() do
			if p:IsA("BasePart") and p.Name == "Wall" and math.abs(p.Position.X - E.WallX) < 1.5 and p.Size.X < 3 then
				local z0, z1 = p.Position.Z - p.Size.Z / 2, p.Position.Z + p.Size.Z / 2
				local o0, o1 = E.CenterZ - halfW, E.CenterZ + halfW
				if z1 > o0 and z0 < o1 then
					local function piece(a: number, b: number, y0: number, y1: number)
						if b - a < 0.5 then return end
						local c = p:Clone()
						c.Size = Vector3.new(p.Size.X, y1 - y0, b - a)
						c.Position = Vector3.new(p.Position.X, (y0 + y1) / 2, (a + b) / 2)
						c.Parent = structure
					end
					local y0, y1 = p.Position.Y - p.Size.Y / 2, p.Position.Y + p.Size.Y / 2
					piece(z0, math.max(z0, o0), y0, y1)
					piece(math.min(z1, o1), z1, y0, y1)
					piece(math.max(z0, o0), math.min(z1, o1), y0 + E.Height, y1) -- lintel
					p:Destroy()
				end
			end
		end
	end

	-- 2. Corridor from the hall to the chamber.
	local cx0, cx1 = E.WallX - 1, C.X - R + 4
	local clen = cx1 - cx0
	local cmid = (cx0 + cx1) / 2
	K.P(shell, "CorridorFloor", Vector3.new(clen, 2, E.Width), CFrame.new(cmid, -1, E.CenterZ), Color3.fromRGB(34, 38, 46), Enum.Material.Marble, { CanQuery = true })
	K.P(shell, "CorridorStrip", Vector3.new(clen, 0.12, 2), CFrame.new(cmid, 0.06, E.CenterZ), Color3.fromRGB(80, 220, 255), Enum.Material.Neon, { CanCollide = false })
	K.P(shell, "CorridorCeiling", Vector3.new(clen, 2, E.Width), CFrame.new(cmid, E.Height + 1, E.CenterZ), DARK, Enum.Material.Metal)
	for _, s in { -1, 1 } do
		K.P(shell, "CorridorWall", Vector3.new(clen, E.Height, 2), CFrame.new(cmid, E.Height / 2, E.CenterZ + s * (E.Width / 2 + 1)), WHITE, Enum.Material.Concrete)
		K.P(shell, "CorridorTrim", Vector3.new(clen, 0.6, 0.3), CFrame.new(cmid, 6, E.CenterZ + s * (E.Width / 2 - 0.1)), Color3.fromRGB(80, 220, 255), Enum.Material.Neon, { CanCollide = false })
	end
	for i = 1, 5 do
		local x = cx0 + i * clen / 6
		local lamp = K.P(decor, "CorridorLamp", Vector3.new(6, 0.4, 3), CFrame.new(x, E.Height - 0.2, E.CenterZ), WHITE, Enum.Material.Neon, { CanCollide = false, Tag = "LightDecor" })
		K.Light(lamp, Color3.fromRGB(190, 225, 255), 36, 1.2)
	end
	-- sign on the hall side of the doorway
	local sign = K.P(decor, "EntranceSign", Vector3.new(40, 8, 1), CFrame.new(E.WallX - 1.4, E.Height + 12, E.CenterZ) * CFrame.Angles(0, math.rad(90), 0), DARK, Enum.Material.Metal, { CanCollide = false })
	surfaceText(sign, Enum.NormalId.Front, {
		{ Text = "BIOME TRANSIT STATION", Color = Color3.fromRGB(120, 230, 255), Size = 78 },
	}, DARK)
	sign.Gui.CanvasSize = Vector2.new(1000, 200)
	K.P(decor, "EntranceArrow", Vector3.new(0.5, 3, 20), CFrame.new(E.WallX - 1.6, E.Height + 4.5, E.CenterZ), Color3.fromRGB(80, 220, 255), Enum.Material.Neon, { CanCollide = false })

	-- 3. The circular chamber.
	cyl(shell, "Floor", R * 2, 2, CFrame.new(C.X, -1, C.Z), Color3.fromRGB(30, 34, 44), Enum.Material.Marble, { CanQuery = true })
	cyl(shell, "FloorRing", R * 1.5, 0.2, CFrame.new(C.X, 0.1, C.Z), Color3.fromRGB(14, 18, 26), Enum.Material.Metal, { CanCollide = false })
	for i = 1, 3 do
		cyl(shell, "FloorGlowRing", R * 0.5 * i + 14, 0.12, CFrame.new(C.X, 0.26 + i * 0.01, C.Z), Color3.fromRGB(70, 200, 255), Enum.Material.Neon, { CanCollide = false, Transparency = 0.93 })
	end
	cyl(shell, "Ceiling", R * 2 + 6, 2, CFrame.new(C.X, H + 1, C.Z), DARK, Enum.Material.Metal)
	cyl(shell, "Skylight", 70, 0.5, CFrame.new(C.X, H - 0.2, C.Z), Color3.fromRGB(150, 210, 255), Enum.Material.Neon, { CanCollide = false, Transparency = 0.8 })
	local segs = 36
	local chord = 2 * math.pi * (R + 1.5) / segs + 0.6
	for i = 0, segs - 1 do
		local a = i / segs * 2 * math.pi
		local deg = (math.deg(a) + 360) % 360
		local gapped = math.abs(deg - 180) < 17
		if not gapped then
			local pos = Vector3.new(C.X + math.cos(a) * (R + 1.5), H / 2, C.Z + math.sin(a) * (R + 1.5))
			local cf = CFrame.lookAt(pos, Vector3.new(C.X, H / 2, C.Z))
			K.P(shell, "Wall", Vector3.new(chord, H, 3), cf, WHITE, Enum.Material.Concrete)
			if i % 2 == 0 then
				K.P(decor, "WallColumn", Vector3.new(3, H, 3), cf * CFrame.new(0, 0, -1.8), STEEL, Enum.Material.Metal)
			end
			K.P(decor, "WallStrip", Vector3.new(chord, 0.5, 0.3), cf * CFrame.new(0, 3, -1.6), Color3.fromRGB(80, 220, 255), Enum.Material.Neon, { CanCollide = false })
		end
	end
	-- hazard-striped inner floor edge
	cyl(shell, "FloorEdge", R * 2 - 4, 0.15, CFrame.new(C.X, 0.12, C.Z), Color3.fromRGB(255, 190, 40), Enum.Material.Neon, { CanCollide = false, Transparency = 0.9 })

	-- 4. Central hologram globe.
	cyl(decor, "GlobeBase", 22, 3, CFrame.new(C.X, 1.5, C.Z), STEEL, Enum.Material.Metal)
	cyl(decor, "GlobeBaseGlow", 19, 0.3, CFrame.new(C.X, 3.1, C.Z), Color3.fromRGB(80, 220, 255), Enum.Material.Neon, { CanCollide = false })
	local globe = K.P(decor, "Globe", Vector3.new(14, 14, 14), CFrame.new(C.X, 14, C.Z), Color3.fromRGB(70, 170, 255), Enum.Material.ForceField, { CanCollide = false, Shape = Enum.PartType.Ball, Tag = "ShowcaseSpin" })
	K.P(decor, "GlobeCore", Vector3.new(6, 6, 6), CFrame.new(C.X, 14, C.Z), Color3.fromRGB(190, 240, 255), Enum.Material.Neon, { CanCollide = false, Shape = Enum.PartType.Ball })
	K.Light(globe, Color3.fromRGB(120, 210, 255), 70, 2)
	for i, tilt in { 20, -35, 70 } do
		cyl(decor, "GlobeRing", 20 + i * 2, 0.3, CFrame.new(C.X, 14, C.Z) * CFrame.Angles(math.rad(tilt), math.rad(i * 50), 0), Color3.fromRGB(120, 220, 255), Enum.Material.Neon, { CanCollide = false, Transparency = 0.4, Tag = "DetailMed" })
	end

	-- 5. Gates.
	for index, gate in T.Gates do
		local a = math.rad(T.GateAnglesDeg[index])
		local pos = Vector3.new(C.X + math.cos(a) * T.GateRadius, 0, C.Z + math.sin(a) * T.GateRadius)
		local cf = CFrame.lookAt(pos, Vector3.new(C.X, 0, C.Z))
		local model = Instance.new("Model")
		model.Name = "Gate_" .. gate.Id
		model:SetAttribute("BiomeId", gate.Id)
		CS:AddTag(model, "TransitGate")
		local w, h = 18, 28
		local fill = archway(model, gate.Id, cf, gate.Color, w, h)
		fill.Name = "PortalFill"
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TravelPrompt"
		prompt.ActionText = "Travel"
		prompt.ObjectText = gate.Name
		prompt.HoldDuration = 0.4
		prompt.MaxActivationDistance = T.PromptDistance
		prompt.RequiresLineOfSight = false
		prompt.Parent = fill
		-- holographic padlock (client shows it only while this gate is locked for you)
		local lock = Instance.new("Model"); lock.Name = "Lock"; lock.Parent = model
		CS:AddTag(lock, "TransitLock")
		local lc = cf * CFrame.new(0, h / 2 - 1, -1.2)
		K.P(lock, "LockBody", Vector3.new(5, 4, 1), lc * CFrame.new(0, -2, 0), Color3.fromRGB(255, 70, 70), Enum.Material.Neon, { CanCollide = false, Transparency = 0.25 })
		for _, s in { -1, 1 } do
			K.P(lock, "LockShackle", Vector3.new(0.8, 4, 0.8), lc * CFrame.new(s * 1.6, 2, 0), Color3.fromRGB(255, 110, 110), Enum.Material.Neon, { CanCollide = false, Transparency = 0.25 })
		end
		K.P(lock, "LockShackle", Vector3.new(4, 0.8, 0.8), lc * CFrame.new(0, 4, 0), Color3.fromRGB(255, 110, 110), Enum.Material.Neon, { CanCollide = false, Transparency = 0.25 })
		-- info screen above the gate
		local screen = K.P(model, "InfoScreen", Vector3.new(26, 11, 0.8), cf * CFrame.new(0, h + 11, 1), Color3.fromRGB(8, 12, 18), Enum.Material.SmoothPlastic, { CanCollide = false })
		screen.Name = "InfoScreen"
		local g = Instance.new("SurfaceGui")
		g.Name = "Info"
		g.Face = Enum.NormalId.Front
		g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		g.CanvasSize = Vector2.new(960, 400)
		g.LightInfluence = 0
		g.MaxDistance = 220
		g.Parent = screen
		local function lbl(name, y, h2, size, color, text)
			local t = Instance.new("TextLabel")
			t.Name = name
			t.BackgroundTransparency = 1
			t.Position = UDim2.fromOffset(20, y)
			t.Size = UDim2.new(1, -40, 0, h2)
			t.Font = Enum.Font.GothamBlack
			t.TextSize = size
			t.TextColor3 = color
			t.TextWrapped = true
			t.TextXAlignment = Enum.TextXAlignment.Center
			t.Text = text
			t.Parent = g
			return t
		end
		lbl("Title", 14, 80, 68, gate.Color, string.upper(gate.Name))
		lbl("Status", 100, 60, 44, Color3.new(1, 1, 1), "...")
		lbl("Detail", 165, 120, 36, Color3.fromRGB(200, 210, 220), gate.Tagline)
		local barBack = Instance.new("Frame")
		barBack.Name = "BarBack"
		barBack.Position = UDim2.fromOffset(60, 320)
		barBack.Size = UDim2.new(1, -120, 0, 36)
		barBack.BackgroundColor3 = Color3.fromRGB(35, 40, 50)
		barBack.BorderSizePixel = 0
		barBack.Parent = g
		local bar = Instance.new("Frame")
		bar.Name = "Bar"
		bar.Size = UDim2.fromScale(0, 1)
		bar.BackgroundColor3 = gate.Color
		bar.BorderSizePixel = 0
		bar.Parent = barBack
		for _, s in { -1, 1 } do
			K.P(model, "ScreenPost", Vector3.new(0.6, 11, 0.6), cf * CFrame.new(s * 12.5, h + 5.5, 1), STEEL, Enum.Material.Metal, { CanCollide = false })
		end
		-- a pedestal plinth with the biome name for the preview feel
		model.PrimaryPart = fill
		model.Parent = gates
	end

	-- 6. Station arrival marker (where returning players appear) + back wall decals.
	local arrive = K.P(decor, "ArrivalPad", Vector3.new(16, 0.3, 16), CFrame.new(T.ArrivalSpot.X, 0.2, T.ArrivalSpot.Z), Color3.fromRGB(80, 220, 255), Enum.Material.Neon, { CanCollide = false, Transparency = 0.6 })
	root.Parent = workspace

	-- 7. Placeholder arrival platforms for the four new biomes, each with a return portal.
	local arrivals = Instance.new("Folder")
	arrivals.Name = "BiomeArrivals"
	for _, gate in T.Gates do
		if gate.Arrival then
			local th = THEMES[gate.Id]
			local m = Instance.new("Model")
			m.Name = "Arrival_" .. gate.Id
			m:SetAttribute("BiomeId", gate.Id)
			local p = gate.Arrival
			cyl(m, "Ground", 120, 4, CFrame.new(p.X, p.Y - 2, p.Z), th.Pillar, th.Mat == Enum.Material.Glass and Enum.Material.Slate or th.Mat, { CanQuery = true })
			cyl(m, "GroundRing", 100, 0.2, CFrame.new(p.X, p.Y + 0.1, p.Z), gate.Color, Enum.Material.Neon, { CanCollide = false, Transparency = 0.6 })
			local board = K.P(m, "Sign", Vector3.new(40, 12, 1), CFrame.new(p.X, p.Y + 14, p.Z - 30), DARK, Enum.Material.Metal, { CanCollide = false })
			surfaceText(board, Enum.NormalId.Back, {
				{ Text = string.upper(gate.Name), Color = gate.Color, Size = 80 },
				{ Text = "Terrain arrives in Stage G", Color = Color3.new(1, 1, 1), Size = 50 },
			}, DARK)
			board.Gui.CanvasSize = Vector2.new(1000, 300)
			m.Parent = arrivals
		end
	end
	arrivals.Parent = workspace
	return root
end

-- A return portal (prompt: "Return to Station"). `groundCF` is the floor point, facing the way you walk in.
function M.ReturnPortal(parent: Instance, name: string, biomeId: string, groundCF: CFrame)
	local gate = Biomes.GateById(biomeId)
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("BiomeId", biomeId)
	CS:AddTag(model, "ReturnPortal")
	local fill = archway(model, biomeId, groundCF, Color3.fromRGB(80, 220, 255), 14, 20)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ReturnPrompt"
	prompt.ActionText = "Return to Station"
	prompt.ObjectText = "Biome Transit Station"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = T.PromptDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = fill
	local board = K.P(model, "Label", Vector3.new(22, 4, 0.5), groundCF * CFrame.new(0, 24, 0), DARK, Enum.Material.Metal, { CanCollide = false })
	surfaceText(board, Enum.NormalId.Back, { { Text = "RETURN TO STATION", Color = Color3.fromRGB(120, 230, 255), Size = 64 } }, DARK)
	board.Gui.CanvasSize = Vector2.new(800, 130)
	model.PrimaryPart = fill
	model.Parent = parent
	return model
end

function M.BuildReturnPortals()
	local folder = workspace:FindFirstChild("ReturnPortals")
	if folder then
		folder:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "ReturnPortals"
	folder.Parent = workspace
	for _, gate in T.Gates do
		if gate.Arrival then
			local p = gate.Arrival
			-- stands to the +X side of the arrival spot, facing back toward it
			M.ReturnPortal(folder, "Return_" .. gate.Id, gate.Id, CFrame.lookAt(Vector3.new(p.X + 30, p.Y, p.Z), Vector3.new(p.X, p.Y, p.Z)))
		elseif gate.JungleSpot or gate.Spot then
			local r = gate.ReturnAt or T.JungleReturn
			local y = if gate.SpotFixedY then r.Y else K.GroundY(r.X, r.Z, 100)
			M.ReturnPortal(folder, "Return_" .. gate.Id, gate.Id, CFrame.lookAt(Vector3.new(r.X, y, r.Z), Vector3.new(r.X, y, r.Z + 30)))
		end
	end
	return folder
end

return M
