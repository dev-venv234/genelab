-- ZETA LABS branding + security guard + nicer plaza benches. Run once in Edit mode: require(this):Build()
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")

local ZetaBuilder = {}

local CYAN = Color3.fromRGB(70, 225, 255)
local NAVY = Color3.fromRGB(14, 26, 48)

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, props: { [string]: any }?): Part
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
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in props do
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end

-- The ZETA symbol: a hexagonal ring with a bold Z inside. `base` has +X = viewer's right, +Y up, +Z toward the viewer.
function ZetaBuilder.Logo(parent: Instance, base: CFrame, diameter: number, color: Color3?): Model
	local model = Instance.new("Model")
	model.Name = "ZetaLogo"
	local c = color or CYAN
	local r = diameter / 2
	local thick = diameter * 0.045
	-- hex ring: 6 bars
	for i = 0, 5 do
		local ang = math.rad(60 * i + 30)
		local mid = Vector3.new(math.cos(ang) * r * 0.866, math.sin(ang) * r * 0.866, 0)
		local len = r * 1.0
		part(model, "Hex", Vector3.new(len, thick, thick), base * CFrame.new(mid) * CFrame.Angles(0, 0, ang + math.pi / 2), c, Enum.Material.Neon)
	end
	-- lowercase Greek zeta (ζ), drawn as a polyline of glowing bars with round joints
	local sc = diameter * 0.6
	local pts = {
		Vector2.new(0.30, 0.50), Vector2.new(-0.18, 0.50), Vector2.new(-0.30, 0.34), Vector2.new(-0.12, 0.12),
		Vector2.new(-0.30, -0.08), Vector2.new(-0.30, -0.30), Vector2.new(-0.10, -0.46), Vector2.new(0.12, -0.46), Vector2.new(0.26, -0.62),
	}
	local bar = diameter * 0.065
	local lift = diameter * 0.04
	for i = 1, #pts do
		local p = pts[i] * sc
		part(model, "ZetaJoint", Vector3.new(thick, bar, bar), base * CFrame.new(p.X, p.Y + lift, 0) * CFrame.Angles(0, math.pi / 2, 0), c, Enum.Material.Neon, { Shape = Enum.PartType.Cylinder })
		if i < #pts then
			local q = pts[i + 1] * sc
			local d = q - p
			local mid = (p + q) / 2
			part(model, "ZetaStroke", Vector3.new(d.Magnitude, bar, thick), base * CFrame.new(mid.X, mid.Y + lift, 0) * CFrame.Angles(0, 0, math.atan2(d.Y, d.X)), c, Enum.Material.Neon)
		end
	end
	-- dark backing plate so it reads against any wall
	part(model, "Backing", Vector3.new(diameter * 0.96, diameter * 0.96, thick * 0.4), base * CFrame.new(0, 0, -thick * 0.9), NAVY, Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
	model.Parent = parent
	return model
end

function ZetaBuilder.Benches()
	local plaza = workspace.Hall.Zones.Plaza
	local made = 0
	for _, old in plaza:GetChildren() do
		if old.Name == "Bench" and old:IsA("Model") then
			local cf, size = old:GetBoundingBox()
			local back = old:FindFirstChild("Back") :: BasePart
			local backSign = if cf:PointToObjectSpace(back.Position).Z > 0 then 1 else -1
			local w = size.X
			local floorY = cf.Position.Y - size.Y / 2
			local base = CFrame.new(cf.Position.X, floorY, cf.Position.Z) * CFrame.Angles(0, select(2, cf:ToEulerAnglesYXZ()), 0)
			local m = Instance.new("Model")
			m.Name = "Bench"
			local steel = Color3.fromRGB(138, 150, 168)
			local dark = Color3.fromRGB(40, 48, 62)
			-- two sled legs
			for _, sx in { -w / 2 + 0.7, w / 2 - 0.7 } do
				part(m, "Leg", Vector3.new(0.5, 1.7, 3), base * CFrame.new(sx, 0.85, 0), steel, Enum.Material.Metal, { CanCollide = true })
				part(m, "Foot", Vector3.new(0.8, 0.2, 3.4), base * CFrame.new(sx, 0.1, 0), dark, Enum.Material.Metal)
			end
			-- seat pad + back rest (cushioned, teal)
			part(m, "Seat", Vector3.new(w - 0.6, 0.5, 2.8), base * CFrame.new(0, 1.85, 0), Color3.fromRGB(34, 104, 122), Enum.Material.Fabric, { CanCollide = true, CanQuery = true })
			part(m, "Frame", Vector3.new(w, 0.25, 3), base * CFrame.new(0, 1.55, 0), steel, Enum.Material.Metal)
			part(m, "BackRest", Vector3.new(w - 0.6, 2, 0.45), base * CFrame.new(0, 3.05, 1.3 * backSign) * CFrame.Angles(math.rad(10) * backSign, 0, 0), Color3.fromRGB(34, 104, 122), Enum.Material.Fabric, { CanCollide = true })
			part(m, "BackStrip", Vector3.new(w - 0.6, 0.18, 0.5), base * CFrame.new(0, 4.1, 1.5 * backSign) * CFrame.Angles(math.rad(10) * backSign, 0, 0), CYAN, Enum.Material.Neon)
			part(m, "Underglow", Vector3.new(w - 1.2, 0.12, 0.3), base * CFrame.new(0, 1.35, -1.2 * backSign), CYAN, Enum.Material.Neon, { Transparency = 0.2 })
			CollectionService:AddTag(m:FindFirstChild("Underglow") :: Instance, "LightDecor")
			m.Parent = plaza
			old:Destroy()
			made += 1
		end
	end
	return made
end

function ZetaBuilder.Branding()
	local ent = workspace.Hall.Zones.Entrance
	local wall = ent.LogoWall
	local gui = wall.SurfaceGui
	local lbl = gui.TextLabel
	lbl.Text = "ZETA LABS"
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.Position = UDim2.fromScale(0.5, 0.80)
	lbl.Size = UDim2.fromScale(0.8, 0.2)
	for _, n in { "ZetaLogo", "ZetaLogoSmall" } do
		for _, o in ent:GetChildren() do
			if o.Name == n then
				o:Destroy()
			end
		end
	end
	-- viewers stand at lower z and look toward +z, so "right" on screen is -X
	local base = CFrame.new(wall.Position.X, wall.Position.Y + 6.5, wall.Position.Z - wall.Size.Z / 2 - 0.3) * CFrame.Angles(0, math.pi, 0)
	ZetaBuilder.Logo(ent, base, 30)
	-- ticker
	local ticker = ent.BackWall:FindFirstChild("WelcomeTicker")
	local tl = ticker and ticker:FindFirstChild("SurfaceGui") and ticker.SurfaceGui:FindFirstChild("TextLabel") :: TextLabel?
	if tl then
		tl.Text = (tl.Text:gsub("GENE LAB", "ZETA LABS"))
	end
	-- small logos on the checkpoint sign
	local cs = ent.CheckpointSign
	for _, sx in { -34, 34 } do
		local b = CFrame.new(cs.Position.X + sx, cs.Position.Y, cs.Position.Z - 0.4) * CFrame.Angles(0, math.pi, 0)
		local l = ZetaBuilder.Logo(ent, b, 3.4)
		l.Name = "ZetaLogoSmall"
	end
end

-- The guard NPC: a ZETA LABS security officer beside the checkpoint lane.
function ZetaBuilder.Guard()
	local ent = workspace.Hall.Zones.Entrance
	local oldGuard = ent:FindFirstChild("SecurityGuard")
	if oldGuard then
		oldGuard:Destroy()
	end
	local desc = Instance.new("HumanoidDescription")
	local rig = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	rig.Name = "SecurityGuard"
	local navy = Color3.fromRGB(18, 30, 58)
	local skin = Color3.fromRGB(224, 172, 130)
	for _, p in rig:GetChildren() do
		if p:IsA("BasePart") then
			local n = p.Name
			if n:find("Hand") or n == "Head" then
				p.Color = skin
			elseif n:find("Foot") then
				p.Color = Color3.fromRGB(20, 20, 24)
			elseif n:find("Leg") then
				p.Color = Color3.fromRGB(28, 34, 48)
			else
				p.Color = navy
			end
			p.Anchored = false
			p.CanCollide = n == "HumanoidRootPart" and false or p.CanCollide
		end
	end
	local hum = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.WalkSpeed = 0
	hum.JumpPower = 0
	local head = rig.Head :: BasePart
	for _, c in head:GetChildren() do
		if c:IsA("Decal") then
			c.Texture = "rbxasset://textures/face.png"
		end
	end
	-- cap
	local cap = Instance.new("Part")
	cap.Name = "Cap"
	cap.Size = Vector3.new(1.35, 0.45, 1.4)
	cap.Color = navy
	cap.Material = Enum.Material.Fabric
	cap.CanCollide = false
	cap.Massless = true
	cap.CFrame = head.CFrame * CFrame.new(0, 0.62, -0.05)
	cap.Parent = rig
	local w = Instance.new("WeldConstraint")
	w.Part0 = head
	w.Part1 = cap
	w.Parent = cap
	local brim = cap:Clone()
	brim.Name = "Brim"
	brim.Size = Vector3.new(1.2, 0.12, 0.7)
	brim.CFrame = head.CFrame * CFrame.new(0, 0.42, -0.85)
	brim.Parent = rig
	local w2 = Instance.new("WeldConstraint")
	w2.Part0 = head
	w2.Part1 = brim
	w2.Parent = brim
	-- chest badge with the ZETA symbol
	local torso = rig.UpperTorso :: BasePart
	local patch = Instance.new("Part")
	patch.Name = "ChestBadge"
	patch.Size = Vector3.new(0.7, 0.7, 0.1)
	patch.Color = CYAN
	patch.Material = Enum.Material.Neon
	patch.CanCollide = false
	patch.Massless = true
	patch.CFrame = torso.CFrame * CFrame.new(0.55, 0.45, -0.52)
	patch.Parent = rig
	local w3 = Instance.new("WeldConstraint")
	w3.Part0 = torso
	w3.Part1 = patch
	w3.Parent = patch
	local pg = Instance.new("SurfaceGui")
	pg.Face = Enum.NormalId.Front
	pg.CanvasSize = Vector2.new(120, 120)
	pg.Parent = patch
	local pz = Instance.new("TextLabel")
	pz.Size = UDim2.fromScale(1, 1)
	pz.BackgroundTransparency = 1
	pz.Text = "\u{03B6}"
	pz.Font = Enum.Font.ArialBold
	pz.TextScaled = true
	pz.TextColor3 = NAVY
	pz.Parent = pg
	-- handheld scanner in the right hand
	local hand = rig.RightHand :: BasePart
	local scanner = Instance.new("Part")
	scanner.Name = "Scanner"
	scanner.Size = Vector3.new(0.5, 0.9, 0.25)
	scanner.Color = Color3.fromRGB(50, 58, 74)
	scanner.Material = Enum.Material.Metal
	scanner.CanCollide = false
	scanner.Massless = true
	scanner.CFrame = hand.CFrame * CFrame.new(0, -0.2, -0.45)
	scanner.Parent = rig
	local w4 = Instance.new("WeldConstraint")
	w4.Part0 = hand
	w4.Part1 = scanner
	w4.Parent = scanner
	local eye = Instance.new("Part")
	eye.Name = "ScannerEye"
	eye.Size = Vector3.new(0.35, 0.35, 0.1)
	eye.Color = Color3.fromRGB(255, 80, 80)
	eye.Material = Enum.Material.Neon
	eye.CanCollide = false
	eye.Massless = true
	eye.CFrame = scanner.CFrame * CFrame.new(0, 0.2, -0.17)
	eye.Parent = rig
	local w5 = Instance.new("WeldConstraint")
	w5.Part0 = scanner
	w5.Part1 = eye
	w5.Parent = eye
	-- name tag
	local tag = Instance.new("BillboardGui")
	tag.Name = "Tag"
	tag.Size = UDim2.fromOffset(190, 44)
	tag.StudsOffset = Vector3.new(0, 3.4, 0)
	tag.AlwaysOnTop = false
	tag.MaxDistance = 90
	tag.Adornee = head
	tag.Parent = rig
	local t1 = Instance.new("TextLabel")
	t1.Size = UDim2.fromScale(1, 0.55)
	t1.BackgroundTransparency = 1
	t1.Text = "OFFICER ZETA-07"
	t1.Font = Enum.Font.GothamBold
	t1.TextScaled = true
	t1.TextColor3 = Color3.new(1, 1, 1)
	t1.TextStrokeTransparency = 0.4
	t1.Parent = tag
	local t2 = t1:Clone()
	t2.Position = UDim2.fromScale(0, 0.55)
	t2.Size = UDim2.fromScale(1, 0.4)
	t2.Text = "ZETA LABS SECURITY"
	t2.Font = Enum.Font.GothamMedium
	t2.TextColor3 = CYAN
	t2.Parent = tag
	-- scanner beam (hidden until a scan)
	local beam = Instance.new("Part")
	beam.Name = "ScanBeam"
	beam.Size = Vector3.new(0.15, 0.15, 8)
	beam.Color = Color3.fromRGB(255, 70, 70)
	beam.Material = Enum.Material.Neon
	beam.Transparency = 1
	beam.CanCollide = false
	beam.CanQuery = false
	beam.CanTouch = false
	beam.Massless = true
	beam.CFrame = eye.CFrame * CFrame.new(0, 0, -4)
	beam.Parent = rig
	local w6 = Instance.new("WeldConstraint")
	w6.Part0 = eye
	w6.Part1 = beam
	w6.Parent = beam
	local pos = Vector3.new(8, 2.9, 578)
	rig:PivotTo(CFrame.new(pos, pos + Vector3.new(0, 0, 1)))
	;(rig.HumanoidRootPart :: BasePart).Anchored = true
	for _, p in rig:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
			p.Anchored = false
		end
	end
	CollectionService:AddTag(rig, "ZetaGuard")
	rig.Parent = ent
	return rig
end

function ZetaBuilder.Build()
	local n = ZetaBuilder.Benches()
	ZetaBuilder.Branding()
	local g = ZetaBuilder.Guard()
	return string.format("benches rebuilt: %d | branding done | guard at %s", n, tostring(g:GetPivot().Position))
end

return ZetaBuilder
