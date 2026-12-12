--!nocheck
-- BUILD TOOL (edit time only): the Colosseum upgrade for the hall stadium (Arena Expansion, stage 1).
-- Adds spectator seats on the stands, a glass containment wall, two blast doors, four hanging jumbotrons,
-- and floodlight towers. Everything lives in Hall.Stadium.Colosseum so it moves with the Hall.
local CS = game:GetService("CollectionService")
local M = {}

local C = Vector3.new(-212, 0, -30) -- arena center (hall coordinates)
local STEEL = Color3.fromRGB(46, 52, 64)
local STEEL2 = Color3.fromRGB(70, 78, 92)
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
	l.Color = color; l.Range = range; l.Brightness = brightness; l.Parent = part
	CS:AddTag(l, "LightDecor")
end

local function beam(parent, a, b, thick, color, mat)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude
	return P(parent, "Cable", Vector3.new(thick, thick, len), CFrame.lookAt(mid, b), color, mat or Enum.Material.Metal)
end

local function ringPos(angle, radius, y)
	return Vector3.new(C.X + math.cos(angle) * radius, y, C.Z + math.sin(angle) * radius)
end

-- angle 0 = +X (toward the hall), pi/2 = +Z (south), pi = -X (west), 3pi/2 = -Z (north)
local function angleOf(pos)
	return math.atan2(pos.Z - C.Z, pos.X - C.X)
end

function M.Build()
	local stadium = workspace.Hall.Stadium
	local old = stadium:FindFirstChild("Colosseum")
	if old then old:Destroy() end
	local root = Instance.new("Folder"); root.Name = "Colosseum"; root.Parent = stadium
	local seatsF = Instance.new("Folder"); seatsF.Name = "Seats"; seatsF.Parent = root
	local glassF = Instance.new("Folder"); glassF.Name = "Containment"; glassF.Parent = root
	local doorsF = Instance.new("Folder"); doorsF.Name = "BlastDoors"; doorsF.Parent = root
	local jumboF = Instance.new("Folder"); jumboF.Name = "Jumbotrons"; jumboF.Parent = root
	local lightsF = Instance.new("Folder"); lightsF.Name = "Floodlights"; lightsF.Parent = root

	-- 1. SEATS on tiers 2-4 (two per step segment), skipping the aisle at the hall gate
	local seatColors = { Tier2 = Color3.fromRGB(200, 60, 70), Tier3 = Color3.fromRGB(60, 120, 220), Tier4 = Color3.fromRGB(240, 190, 50) }
	local seatN = 0
	for _, seg in stadium.Stands:GetChildren() do
		local tier = seg.Name
		if seatColors[tier] and seg:IsA("BasePart") then
			local off = Vector3.new(seg.Position.X - C.X, 0, seg.Position.Z - C.Z)
			local dir = off.Unit
			local tangent = Vector3.new(-dir.Z, 0, dir.X)
			local gate = (seg.Position.X > -150 and math.abs(seg.Position.Z + 30) < 26)
			if not gate then
				local top = seg.Position.Y + seg.Size.Y / 2
				for _, s in { -1, 1 } do
					local pos = seg.Position + tangent * (s * seg.Size.X * 0.25)
					local at = Vector3.new(pos.X, top + 0.5, pos.Z)
					local cf = CFrame.lookAt(at, Vector3.new(C.X, at.Y, C.Z)) -- front faces the arena
					local seat = Instance.new("Seat")
					seat.Name = "SpectatorSeat"
					seat.Size = Vector3.new(3, 1, 2.6)
					seat.CFrame = cf
					seat.Anchored = true
					seat.CanCollide = true
					seat.CastShadow = false
					seat.Color = seatColors[tier]
					seat.Material = Enum.Material.SmoothPlastic
					seat.TopSurface = Enum.SurfaceType.Smooth
					seat.BottomSurface = Enum.SurfaceType.Smooth
					seat:SetAttribute("Tier", tier)
					CS:AddTag(seat, "SpectatorSeat")
					seat.Parent = seatsF
					P(seatsF, "SeatBack", Vector3.new(3, 2.4, 0.5), cf * CFrame.new(0, 1.7, 1.4), seatColors[tier]:Lerp(Color3.new(0, 0, 0), 0.25), Enum.Material.SmoothPlastic)
					seatN += 1
				end
			end
		end
	end

	-- 2. GLASS containment wall on top of the arena wall, with gaps for the two blast doors (north + south)
	local R, segs = 61.6, 36
	local chord = 2 * math.pi * R / segs
	local WALL_TOP = 4.3
	local GH = 11
	for i = 0, segs - 1 do
		local a = (i + 0.5) / segs * 2 * math.pi
		local north = math.abs(math.sin(a) + 1) < 0.16
		local south = math.abs(math.sin(a) - 1) < 0.16
		if not (north or south) then
			local pos = ringPos(a, R, WALL_TOP + GH / 2)
			local cf = CFrame.lookAt(pos, Vector3.new(C.X, pos.Y, C.Z))
			local g = P(glassF, "GlassPanel", Vector3.new(chord + 0.1, GH, 0.5), cf, Color3.fromRGB(170, 220, 255), Enum.Material.Glass, { Transparency = 0.8, CanCollide = true, Reflectance = 0.05 })
			P(glassF, "RimGlow", Vector3.new(chord + 0.1, 0.4, 0.8), cf * CFrame.new(0, GH / 2, 0), CYAN, Enum.Material.Neon)
		end
		local pa = i / segs * 2 * math.pi
		local pp = ringPos(pa, R, WALL_TOP + GH / 2)
		local skipPost = math.abs(math.sin(pa) + 1) < 0.02 or math.abs(math.sin(pa) - 1) < 0.02
		P(glassF, "GlassPost", Vector3.new(0.9, GH + 0.6, 0.9), CFrame.new(pp), STEEL2, Enum.Material.Metal, { CanCollide = true })
	end

	-- 3. BLAST DOORS at the north and south entrances (above them: the existing balconies)
	for _, side in { { "A", -1 }, { "B", 1 } } do
		local pos = Vector3.new(C.X, 0, C.Z + side[2] * (R + 0.8))
		local cf = CFrame.lookAt(pos, Vector3.new(C.X, 0, C.Z))
		local door = Instance.new("Model"); door.Name = "BlastDoor" .. side[1]; door.Parent = doorsF
		P(door, "FrameL", Vector3.new(3, 16, 3), cf * CFrame.new(-10, 8, 0), STEEL2, Enum.Material.Metal, { CanCollide = true })
		P(door, "FrameR", Vector3.new(3, 16, 3), cf * CFrame.new(10, 8, 0), STEEL2, Enum.Material.Metal, { CanCollide = true })
		P(door, "Lintel", Vector3.new(23, 3, 3.2), cf * CFrame.new(0, 17.5, 0), STEEL2, Enum.Material.Metal, { CanCollide = true })
		P(door, "DoorLeft", Vector3.new(8.5, 15.4, 1.6), cf * CFrame.new(-4.4, 7.8, 0.2), Color3.fromRGB(78, 86, 102), Enum.Material.DiamondPlate)
		P(door, "DoorRight", Vector3.new(8.5, 15.4, 1.6), cf * CFrame.new(4.4, 7.8, 0.2), Color3.fromRGB(78, 86, 102), Enum.Material.DiamondPlate)
		for k = 0, 7 do
			P(door, "Stripe", Vector3.new(17.6, 0.9, 0.3), cf * CFrame.new(0, 1.2 + k * 1.2, -0.7), if k % 2 == 0 then YELLOW else Color3.fromRGB(24, 24, 28), Enum.Material.Metal)
		end
		local lamp = P(door, "DoorLamp", Vector3.new(2.6, 1.4, 1), cf * CFrame.new(0, 19.6, -0.3), if side[1] == "A" then Color3.fromRGB(255, 80, 70) else Color3.fromRGB(70, 130, 255), Enum.Material.Neon)
		light(lamp, lamp.Color, 26, 2)
		local sign = P(door, "DoorSign", Vector3.new(14, 2.6, 0.5), cf * CFrame.new(0, 21.2, -0.4), Color3.fromRGB(14, 18, 26), Enum.Material.Metal)
		local g = Instance.new("SurfaceGui"); g.Face = Enum.NormalId.Front; g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize; g.CanvasSize = Vector2.new(700, 130); g.LightInfluence = 0; g.Parent = sign
		local t = Instance.new("TextLabel"); t.Size = UDim2.fromScale(1, 1); t.BackgroundTransparency = 1; t.Font = Enum.Font.GothamBlack; t.TextScaled = true
		t.TextColor3 = lamp.Color; t.Text = "CORNER " .. side[1]; t.Parent = g
	end

	-- 4. JUMBOTRONS: 4 screens hung from a truss ring, which is held by 4 masts
	local RING_Y, SCREEN_Y, MAST_R, MAST_H = 66, 52, 98, 74
	local ringNodes = {}
	for i = 1, 4 do
		local a = (i - 0.5) / 4 * 2 * math.pi
		local baseP = ringPos(a, MAST_R, 0)
		P(root, "Mast", Vector3.new(3, MAST_H, 3), CFrame.new(baseP + Vector3.new(0, MAST_H / 2, 0)), STEEL, Enum.Material.Metal, { CanCollide = true })
		local top = baseP + Vector3.new(0, MAST_H, 0)
		local node = ringPos(a, 9, RING_Y)
		P(root, "MastCap", Vector3.new(5, 2, 5), CFrame.new(top), STEEL2, Enum.Material.Metal)
		beam(root, top, node, 0.8, Color3.fromRGB(90, 98, 112))
		table.insert(ringNodes, node)
	end
	for i = 1, 4 do beam(root, ringNodes[i], ringNodes[i % 4 + 1], 1.4, STEEL2) end
	local sides = { { "East", 0 }, { "South", math.pi / 2 }, { "West", math.pi }, { "North", 3 * math.pi / 2 } }
	for _, s in sides do
		local a = s[2]
		local pos = ringPos(a, 14, SCREEN_Y)
		local outward = Vector3.new(math.cos(a), 0, math.sin(a))
		local cf = CFrame.lookAt(pos, pos + outward) * CFrame.Angles(math.rad(-6), 0, 0)
		local model = Instance.new("Model"); model.Name = "Jumbotron_" .. s[1]; model:SetAttribute("Side", s[1]); model.Parent = jumboF
		CS:AddTag(model, "Jumbotron")
		P(model, "Housing", Vector3.new(36, 21, 2.4), cf * CFrame.new(0, 0, 1.1), Color3.fromRGB(16, 20, 28), Enum.Material.Metal)
		P(model, "TrimTop", Vector3.new(36.4, 0.6, 0.6), cf * CFrame.new(0, 10.8, -0.3), CYAN, Enum.Material.Neon)
		P(model, "TrimBottom", Vector3.new(36.4, 0.6, 0.6), cf * CFrame.new(0, -10.8, -0.3), CYAN, Enum.Material.Neon)
		local screen = P(model, "Screen", Vector3.new(34, 19, 0.3), cf * CFrame.new(0, 0, -0.2), Color3.fromRGB(8, 12, 20), Enum.Material.SmoothPlastic)
		beam(model, ringPos(a, 9, RING_Y), pos + Vector3.new(0, 10.6, 0) + outward * -1, 0.5, Color3.fromRGB(110, 118, 132))
		-- the screen layout; a client script fills it in during matches (stage 2)
		local gui = Instance.new("SurfaceGui")
		gui.Name = "Display"
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(1360, 760)
		gui.LightInfluence = 0
		gui.MaxDistance = 400
		gui.Parent = screen
		local function label(name, text, pos2, size2, textSize, color, align)
			local t = Instance.new("TextLabel")
			t.Name = name; t.BackgroundTransparency = 1; t.Position = pos2; t.Size = size2
			t.Font = Enum.Font.GothamBlack; t.TextSize = textSize; t.TextColor3 = color; t.Text = text
			t.TextXAlignment = align or Enum.TextXAlignment.Center; t.TextWrapped = true; t.Parent = gui
			return t
		end
		local function bar(name, pos2, color)
			local back = Instance.new("Frame"); back.Name = name .. "Back"; back.BackgroundColor3 = Color3.fromRGB(30, 36, 48); back.BorderSizePixel = 0
			back.Position = pos2; back.Size = UDim2.fromOffset(560, 40); back.Parent = gui
			local fill = Instance.new("Frame"); fill.Name = name; fill.BackgroundColor3 = color; fill.BorderSizePixel = 0; fill.Size = UDim2.fromScale(1, 1); fill.Parent = back
			return fill
		end
		label("Title", "ZETA LABS ARENA", UDim2.fromOffset(0, 18), UDim2.new(1, 0, 0, 80), 76, CYAN)
		label("NameA", "—", UDim2.fromOffset(40, 140), UDim2.fromOffset(560, 70), 56, Color3.fromRGB(255, 110, 100), Enum.TextXAlignment.Left)
		label("NameB", "—", UDim2.fromOffset(760, 140), UDim2.fromOffset(560, 70), 56, Color3.fromRGB(110, 160, 255), Enum.TextXAlignment.Right)
		label("Versus", "VS", UDim2.fromOffset(600, 150), UDim2.fromOffset(160, 70), 52, Color3.new(1, 1, 1))
		bar("HpBarA", UDim2.fromOffset(40, 225), Color3.fromRGB(255, 90, 90))
		bar("HpBarB", UDim2.fromOffset(760, 225), Color3.fromRGB(90, 150, 255))
		label("InfoA", "", UDim2.fromOffset(40, 280), UDim2.fromOffset(560, 120), 34, Color3.fromRGB(230, 235, 245), Enum.TextXAlignment.Left)
		label("InfoB", "", UDim2.fromOffset(760, 280), UDim2.fromOffset(560, 120), 34, Color3.fromRGB(230, 235, 245), Enum.TextXAlignment.Right)
		label("Timer", "", UDim2.fromOffset(480, 420), UDim2.fromOffset(400, 110), 96, Color3.fromRGB(255, 220, 90))
		label("Ticker", "NEXT MATCH SOON", UDim2.fromOffset(40, 570), UDim2.new(1, -80, 0, 70), 48, CYAN)
		label("Predictions", "", UDim2.fromOffset(40, 660), UDim2.new(1, -80, 0, 70), 40, Color3.fromRGB(190, 255, 170))
	end

	-- 5. FLOODLIGHT TOWERS around the outside
	local towers = 8
	for i = 1, towers do
		local a = (i - 0.5) / towers * 2 * math.pi
		local rad = if (i == 1 or i == towers) then 88 else 96 -- the two nearest the hall wall stand closer in
		local base = ringPos(a, rad, 0)
		P(lightsF, "Pole", Vector3.new(2, 40, 2), CFrame.new(base + Vector3.new(0, 20, 0)), STEEL, Enum.Material.Metal, { CanCollide = true })
		local head = ringPos(a, rad - 2, 41)
		local hcf = CFrame.lookAt(head, Vector3.new(C.X, 4, C.Z))
		local lampBox = P(lightsF, "LampBox", Vector3.new(12, 7, 2), hcf, Color3.fromRGB(20, 24, 32), Enum.Material.Metal)
		for r = 0, 1 do
			for c = 0, 2 do
				P(lightsF, "LampPanel", Vector3.new(3.2, 2.4, 0.4), hcf * CFrame.new(-4 + c * 4, 1.6 - r * 3.2, -1.1), Color3.fromRGB(255, 252, 235), Enum.Material.Neon, { Tag = "LightDecor" })
			end
		end
		local spot = Instance.new("SpotLight")
		spot.Brightness = 3; spot.Range = 150; spot.Angle = 75; spot.Color = Color3.fromRGB(255, 248, 230); spot.Face = Enum.NormalId.Front
		spot.Parent = lampBox
		CS:AddTag(spot, "LightDecor")
	end

	local total = 0
	for _, d in root:GetDescendants() do if d:IsA("BasePart") then total += 1 end end
	local seats = 0
	for _, d in seatsF:GetChildren() do if d:IsA("Seat") then seats += 1 end end
	return string.format("colosseum parts %d, spectator seats %d", total, seats)
end

-- Spectate terminals: one by the Arena Gate in the hall, one in the Community Plaza.
-- Pressing the prompt opens the fight list (client: SpectateController).
M.TerminalSpots = {
	{ Name = "Hall", Pos = Vector3.new(-108, 0.1, -78), Face = Vector3.new(1, 0, 0) },
	{ Name = "Plaza", Pos = Vector3.new(79, 0.1, 478), Face = Vector3.new(-1, 0, 0) },
}

function M.BuildTerminals()
	local stadium = workspace.Hall.Stadium
	local old = stadium:FindFirstChild("SpectateTerminals")
	if old then old:Destroy() end
	local folder = Instance.new("Folder"); folder.Name = "SpectateTerminals"; folder.Parent = stadium
	for _, spot in M.TerminalSpots do
		local cf = CFrame.lookAt(spot.Pos, spot.Pos + spot.Face)
		local m = Instance.new("Model"); m.Name = "SpectateTerminal_" .. spot.Name; m.Parent = folder
		local base = P(m, "Base", Vector3.new(5, 3.4, 3), cf * CFrame.new(0, 1.7, 0), STEEL, Enum.Material.Metal, { CanCollide = true })
		P(m, "BaseGlow", Vector3.new(5.2, 0.3, 3.2), cf * CFrame.new(0, 3.5, 0), CYAN, Enum.Material.Neon)
		local screen = P(m, "Screen", Vector3.new(5, 3, 0.4), cf * CFrame.new(0, 5.2, -0.4) * CFrame.Angles(math.rad(-15), 0, 0), Color3.fromRGB(8, 12, 20), Enum.Material.SmoothPlastic)
		P(m, "Frame", Vector3.new(5.4, 3.4, 0.3), cf * CFrame.new(0, 5.2, -0.2) * CFrame.Angles(math.rad(-15), 0, 0), STEEL2, Enum.Material.Metal)
		local g = Instance.new("SurfaceGui"); g.Face = Enum.NormalId.Front; g.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize; g.CanvasSize = Vector2.new(600, 360); g.LightInfluence = 0; g.Parent = screen
		local function lbl(y, h, txt, size, color)
			local t = Instance.new("TextLabel"); t.BackgroundTransparency = 1; t.Position = UDim2.fromOffset(0, y); t.Size = UDim2.new(1, 0, 0, h)
			t.Font = Enum.Font.GothamBlack; t.TextSize = size; t.TextColor3 = color; t.Text = txt; t.Parent = g
		end
		lbl(30, 90, "ARENA SCREENS", 64, CYAN)
		lbl(130, 70, "WATCH LIVE FIGHTS", 40, Color3.new(1, 1, 1))
		lbl(220, 90, "SIT IN THE STANDS\nOR WATCH BY CAMERA", 30, Color3.fromRGB(190, 255, 170))
		local light = Instance.new("PointLight"); light.Color = CYAN; light.Range = 22; light.Brightness = 1.2; light.Parent = screen
		CS:AddTag(light, "LightDecor")
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "SpectatePrompt"
		prompt.ActionText = "Watch Fights"
		prompt.ObjectText = "Arena Screens"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = base
		local shop = Instance.new("ProximityPrompt")
		shop.Name = "ShopPrompt"
		shop.ActionText = "Prediction Shop"
		shop.ObjectText = "Cosmetics"
		shop.KeyboardKeyCode = Enum.KeyCode.F
		shop.GamepadKeyCode = Enum.KeyCode.ButtonY
		shop.UIOffset = Vector2.new(0, 80)
		shop.HoldDuration = 0
		shop.MaxActivationDistance = 12
		shop.RequiresLineOfSight = false
		shop.Parent = base
		CS:AddTag(base, "SpectateTerminal")
	end
	return #folder:GetChildren()
end

-- Hall of Fame: a fifth leaderboard wall, TOP PREDICTORS, on the free stretch of the north wall.
function M.BuildPredictorsBoard()
	local boards = workspace.Hall.HallOfFame.Boards
	for _, n in { "Board_Predictors", "PredictorsTrim" } do
		for _, c in boards:GetChildren() do
			if c.Name == n then c:Destroy() end
		end
	end
	local src = boards:FindFirstChild("Board_Mutations")
	local W, X = 44, -241 -- fits between the room's west wall and the Mutations board
	local board = src:Clone()
	board.Name = "Board_Predictors"
	for _, c in board:GetChildren() do c:Destroy() end -- the service builds the screen itself
	board.Size = Vector3.new(W, src.Size.Y, src.Size.Z)
	board.CFrame = src.CFrame + Vector3.new(X - src.Position.X, 0, 0)
	board.Parent = boards
	-- frame: copy the Mutations board's four trim pieces, re-fitted to the narrower board
	for _, t in boards:GetChildren() do
		if t.Name == "BoardTrim" and math.abs(t.Position.Z - src.Position.Z) < 1 and math.abs(t.Position.X - src.Position.X) < 27 then
			local c = t:Clone()
			c.Name = "PredictorsTrim"
			local dx = t.Position.X - src.Position.X
			if math.abs(dx) < 1 then
				c.Size = Vector3.new(W + 1.5, c.Size.Y, c.Size.Z)
				c.CFrame = t.CFrame + Vector3.new(X - src.Position.X, 0, 0)
			else
				c.CFrame = t.CFrame + Vector3.new(X - src.Position.X - dx + math.sign(dx) * (W / 2 + 0.75), 0, 0)
			end
			c.Parent = boards
		end
	end
	return board
end

return M
