--!strict
-- The ZETA LABS scooter model, shared by the docks (display copies) and the one a player rides.
-- Built facing -Z (front wheel at -Z), deck centred on the origin. Nothing here is collidable.
local CollectionService = game:GetService("CollectionService")

local ScooterModel = {}

ScooterModel.DeckThickness = 0.35

local STEEL = Color3.fromRGB(58, 66, 84)
local LIGHT = Color3.fromRGB(205, 214, 226)
local CYAN = Color3.fromRGB(70, 225, 255)

local function part(model: Model, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	p.Anchored = false
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

-- cf = where the deck centre goes (deck top surface is DeckThickness/2 above it)
function ScooterModel.new(cf: CFrame): Model
	local m = Instance.new("Model")
	m.Name = "ZetaScooter"
	local T = ScooterModel.DeckThickness
	local deck = part(m, "Deck", Vector3.new(1.5, T, 4.2), cf, STEEL, Enum.Material.Metal)
	m.PrimaryPart = deck
	local parts: { BasePart } = {}
	-- glowing underside strip and edge lines
	parts[#parts + 1] = part(m, "Underglow", Vector3.new(1.2, 0.08, 3.6), cf * CFrame.new(0, -T / 2 - 0.02, 0), CYAN, Enum.Material.Neon)
	parts[#parts + 1] = part(m, "GripTop", Vector3.new(1.3, 0.06, 2.6), cf * CFrame.new(0, T / 2 + 0.02, 0.5), Color3.fromRGB(24, 28, 38), Enum.Material.SmoothPlastic)
	parts[#parts + 1] = part(m, "EdgeL", Vector3.new(0.08, 0.1, 4.0), cf * CFrame.new(-0.74, T / 2 + 0.02, 0), CYAN, Enum.Material.Neon)
	parts[#parts + 1] = part(m, "EdgeR", Vector3.new(0.08, 0.1, 4.0), cf * CFrame.new(0.74, T / 2 + 0.02, 0), CYAN, Enum.Material.Neon)
	-- wheels (cylinders turned so they roll along Z)
	for _, z in { -1.75, 1.8 } do
		parts[#parts + 1] = part(m, "Wheel", Vector3.new(0.45, 1.1, 1.1), cf * CFrame.new(0, -T / 2 + 0.05, z) * CFrame.Angles(0, 0, 0), Color3.fromRGB(22, 24, 30), Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
		parts[#parts + 1] = part(m, "Hub", Vector3.new(0.5, 0.5, 0.5), cf * CFrame.new(0, -T / 2 + 0.05, z), CYAN, Enum.Material.Neon, Enum.PartType.Ball)
	end
	-- steering column + handlebar at the front
	parts[#parts + 1] = part(m, "Column", Vector3.new(0.28, 3.1, 0.28), cf * CFrame.new(0, 1.55, -1.85) * CFrame.Angles(math.rad(-12), 0, 0), LIGHT, Enum.Material.Metal)
	parts[#parts + 1] = part(m, "Handlebar", Vector3.new(1.9, 0.22, 0.22), cf * CFrame.new(0, 3.05, -2.2), LIGHT, Enum.Material.Metal)
	parts[#parts + 1] = part(m, "GripL", Vector3.new(0.4, 0.3, 0.3), cf * CFrame.new(-1.0, 3.05, -2.2), Color3.fromRGB(24, 28, 38), Enum.Material.SmoothPlastic)
	parts[#parts + 1] = part(m, "GripR", Vector3.new(0.4, 0.3, 0.3), cf * CFrame.new(1.0, 3.05, -2.2), Color3.fromRGB(24, 28, 38), Enum.Material.SmoothPlastic)
	parts[#parts + 1] = part(m, "Headlight", Vector3.new(0.5, 0.35, 0.2), cf * CFrame.new(0, 2.6, -2.1), Color3.fromRGB(255, 250, 220), Enum.Material.Neon)
	-- zeta mark on the deck
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.CanvasSize = Vector2.new(100, 100)
	gui.Parent = parts[2]
	local mark = Instance.new("TextLabel")
	mark.Size = UDim2.fromScale(1, 1)
	mark.BackgroundTransparency = 1
	mark.Text = "\u{03B6}"
	mark.Font = Enum.Font.ArialBold
	mark.TextScaled = true
	mark.TextColor3 = CYAN
	mark.Parent = gui
	for _, p in parts do
		weld(deck, p)
	end
	CollectionService:AddTag(parts[1], "LightDecor")
	return m
end

return ScooterModel
