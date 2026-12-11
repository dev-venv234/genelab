--!strict
-- Builds, spawns and owns creatures. Runs lab AI (follow owner / attack dummy).
-- In battle, BattleService drives the creature; this service just switches modes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Genes = require(Shared.Config.Genes)
local Mutations = require(Shared.Config.Mutations)
local StatCalc = require(Shared.StatCalc)
local Types = require(Shared.Types)
local RemoteNames = require(Shared.RemoteNames)
local RemoteService = require(script.Parent.RemoteService)
local DummyService = require(script.Parent.DummyService)

local CreatureService = {}

export type Creature = {
	Owner: Player?, -- nil for practice bots
	Record: Types.CreatureRecord,
	Stats: Types.StatBlock,
	Model: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Reach: number, -- studs from body center to the creature's front edge
	BodyRadius: number, -- studs from body center to its side edge
	RootHeight: number, -- root center height above the floor
	State: string, -- "Follow" | "Attack" | "Battle"
	Moving: boolean,
	NextAttackAt: number,
}

local active: { [Player]: Creature } = {}

-- Set by EventService during a containment breach:
-- { Root: BasePart, Radius: number, IsAlive: () -> boolean, OnHit: (owner: Player, damage: number) -> () }
CreatureService.BreachTarget = nil :: any
local creaturesFolder: Folder
local V = Balance.CreatureVisuals

------------------------------------------------------------------------
-- Building (modular: each gene's Visual adds its own snap-on parts)
------------------------------------------------------------------------

local function makePart(name: string, size: Vector3, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.CanTouch = false
	part.Massless = true
	part.Anchored = false
	part.Parent = parent
	return part
end

-- Rigid attach (moves with `to`).
local function snap(part: BasePart, to: BasePart, offset: CFrame)
	part.CFrame = to.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = to
	weld.Part1 = part
	weld.Parent = part
end

-- Jointed attach (client animates the Motor6D).
local function joint(name: string, part: BasePart, root: BasePart, c0: CFrame, c1: CFrame): Motor6D
	local motor = Instance.new("Motor6D")
	motor.Name = name
	motor.Part0 = root
	motor.Part1 = part
	motor.C0 = c0
	motor.C1 = c1
	part.CFrame = root.CFrame * c0 * c1:Inverse()
	motor.Parent = root
	return motor
end

type BuildContext = {
	Model: Model,
	Root: BasePart,
	Head: BasePart,
	Scale: number,
	W: number,
	H: number,
	L: number,
	TopY: number, -- current top of the back (rises as plates stack)
}

-- Gene visuals are built in this order so stacking parts sit on top of each other.
local VISUAL_ORDER = { "Plates", "ShoulderBlocks", "SpineRow", "Spikes", "LongLegs", "CheekSacs", "FlankBulges", "GlowStripes", "SideFins", "EarDishes", "BreachCore", "ApexCrown" }

local function ball(name: string, diameter: number, color: Color3, parent: Instance): Part
	local p = makePart(name, Vector3.new(diameter, diameter, diameter), color, parent)
	p.Shape = Enum.PartType.Ball
	return p
end

-- One builder per gene Visual. count = how many copies of that gene.
local VisualBuilders: { [string]: (ctx: BuildContext, count: number, color: Color3) -> () } = {
	Plates = function(ctx, count, color)
		local t = V.PlateThickness * ctx.Scale
		local base = ctx.TopY
		for i = 1, count do
			local shrink = 1 - 0.12 * (i - 1)
			local plate = makePart("CarapacePlate" .. i, Vector3.new(ctx.W * 0.95 * shrink, t, ctx.L * 0.85 * shrink), color, ctx.Model)
			snap(plate, ctx.Root, CFrame.new(0, base + t * (i - 0.5), ctx.L * 0.05))
		end
		ctx.TopY = base + t * count
	end,
	ShoulderBlocks = function(ctx, count, color)
		local grow = 1 + 0.2 * (count - 1)
		for _, side in { -1, 1 } do
			local block = makePart("Shoulder", Vector3.new(ctx.W * 0.38, ctx.H * 0.6, ctx.L * 0.32) * grow, color, ctx.Model)
			snap(block, ctx.Root, CFrame.new(side * ctx.W * 0.36, ctx.H * 0.5, -ctx.L * 0.3))
		end
	end,
	SpineRow = function(ctx, count, color)
		local h = V.SpineHeight * ctx.Scale * (1 + 0.3 * (count - 1))
		local t = 0.35 * ctx.Scale
		for i = 0, 4 do
			local z = -ctx.L * 0.32 + i * ctx.L * 0.17
			local spine = makePart("BoneSpine", Vector3.new(t, h, t), color, ctx.Model)
			snap(spine, ctx.Root, CFrame.new(0, ctx.TopY + h * 0.4, z) * CFrame.Angles(math.rad(-25), 0, 0))
		end
	end,
	CheekSacs = function(ctx, count, color)
		local head = ctx.Head
		local hs = head.Size.X
		for _, side in { -1, 1 } do
			local sac = ball("VenomSac", 0.8 * ctx.Scale * (1 + 0.25 * (count - 1)), color, ctx.Model)
			sac.Material = Enum.Material.Neon
			sac.Transparency = 0.15
			snap(sac, head, CFrame.new(side * (hs / 2 + 0.1 * ctx.Scale), -hs * 0.2, -hs * 0.1))
		end
	end,
	FlankBulges = function(ctx, count, color)
		local d = 1.3 * ctx.Scale * (1 + 0.2 * (count - 1))
		for _, side in { -1, 1 } do
			for _, z in { -0.2, 0.2 } do
				local bulge = ball("RegenBulge", d, color, ctx.Model)
				snap(bulge, ctx.Root, CFrame.new(side * ctx.W / 2, -ctx.H * 0.05, z * ctx.L))
			end
		end
	end,
	GlowStripes = function(ctx, count, color)
		for _, side in { -1, 1 } do
			for i = 1, 1 + count do
				local stripe = makePart("GlowStripe", Vector3.new(0.12, 0.28 * ctx.Scale, ctx.L * 0.8), color, ctx.Model)
				stripe.Material = Enum.Material.Neon
				snap(stripe, ctx.Root, CFrame.new(side * (ctx.W / 2 + 0.06), ctx.H * (0.3 - 0.25 * (i - 1)), 0))
			end
		end
	end,
	SideFins = function(ctx, count, color)
		for _, side in { -1, 1 } do
			local fin = makePart("ChameleonFin", Vector3.new(0.15 * ctx.Scale, ctx.H * 0.7 * (1 + 0.2 * (count - 1)), ctx.L * 0.6), color, ctx.Model)
			snap(fin, ctx.Root, CFrame.new(side * (ctx.W / 2 + 0.25 * ctx.Scale), ctx.H * 0.25, 0) * CFrame.Angles(0, 0, math.rad(-side * 30)))
		end
	end,
	EarDishes = function(ctx, count, color)
		local head = ctx.Head
		local hs = head.Size.X
		local d = 1.6 * ctx.Scale * (1 + 0.2 * (count - 1))
		for _, side in { -1, 1 } do
			local dish = makePart("EarDish", Vector3.new(0.2 * ctx.Scale, d, d), color, ctx.Model)
			dish.Shape = Enum.PartType.Cylinder
			snap(dish, head, CFrame.new(side * (hs / 2 + 0.15 * ctx.Scale), hs * 0.4, 0.1 * hs) * CFrame.Angles(0, math.rad(side * 20), math.rad(side * 25)))
		end
	end,
	Spikes = function(ctx, count, color)
		local len = V.SpikeLength * ctx.Scale
		local thick = V.SpikeThickness * ctx.Scale
		for i = 1, count do
			local x = ctx.W * (0.38 - 0.2 * (i - 1))
			for _, side in { -1, 1 } do
				local spike = makePart("ClawSpike", Vector3.new(thick, thick, len), color, ctx.Model)
				snap(spike, ctx.Root, CFrame.new(side * x, -ctx.H * 0.45, -(ctx.L / 2 + len / 2)) * CFrame.Angles(math.rad(12), 0, 0))
			end
		end
	end,
	LongLegs = function()
		-- Handled while building legs (legs are longer/thinner and tinted).
	end,
	BreachCore = function(ctx, count, color)
		local core = makePart("BreachCore", Vector3.new(1.6, 1.6, 1.6) * ctx.Scale * (1 + 0.2 * (count - 1)), color, ctx.Model)
		core.Shape = Enum.PartType.Ball
		core.Material = Enum.Material.Neon
		snap(core, ctx.Root, CFrame.new(0, ctx.TopY + 0.5 * ctx.Scale, -ctx.L * 0.15))
		for _, a in { -35, 35 } do
			local shard = makePart("BreachShard", Vector3.new(0.4, 1.8, 0.4) * ctx.Scale, Color3.fromRGB(30, 10, 15), ctx.Model)
			snap(shard, ctx.Root, CFrame.new(0, ctx.TopY + 0.5 * ctx.Scale, -ctx.L * 0.15) * CFrame.Angles(0, 0, math.rad(a)) * CFrame.new(0, 1.1 * ctx.Scale, 0))
		end
	end,
	ApexCrown = function(ctx, count, color)
		-- a fan of glowing spikes across the front of the back
		for i, a in { -40, -20, 0, 20, 40 } do
			local h = (if i == 3 then 2.2 else 1.5) * ctx.Scale * (1 + 0.15 * (count - 1))
			local spike = makePart("ApexSpike", Vector3.new(0.35 * ctx.Scale, h, 0.35 * ctx.Scale), color, ctx.Model)
			spike.Material = Enum.Material.Neon
			snap(spike, ctx.Root, CFrame.new(0, ctx.TopY + 0.2 * ctx.Scale, -ctx.L * 0.3) * CFrame.Angles(0, 0, math.rad(a)) * CFrame.new(0, h / 2, 0))
		end
	end,
}

-- One extra body part per mutation (plus a glowing outline added in Build).
local MutationBuilders: { [string]: (ctx: BuildContext, color: Color3) -> () } = {
	Horns = function(ctx, color)
		local hs = ctx.Head.Size.X
		for _, side in { -1, 1 } do
			local horn = makePart("MutationHorn", Vector3.new(0.4, 1.6, 0.4) * ctx.Scale, color, ctx.Model)
			snap(horn, ctx.Head, CFrame.new(side * hs * 0.3, hs / 2 + 0.6 * ctx.Scale, 0.1 * hs) * CFrame.Angles(math.rad(20), 0, math.rad(-side * 20)))
		end
	end,
	TailGlow = function(ctx, color)
		local tip = ball("MutationTailGlow", 1 * ctx.Scale, color, ctx.Model)
		tip.Material = Enum.Material.Neon
		snap(tip, ctx.Root, CFrame.new(0, ctx.H * 0.2, ctx.L / 2) * CFrame.Angles(math.rad(25), 0, 0) * CFrame.new(0, 0, V.TailLength * ctx.Scale))
	end,
	MetalCrest = function(ctx, color)
		local hs = ctx.Head.Size.X
		local crest = makePart("MutationCrest", Vector3.new(0.35 * ctx.Scale, 0.9 * ctx.Scale, hs * 0.95), color, ctx.Model)
		crest.Material = Enum.Material.Metal
		snap(crest, ctx.Head, CFrame.new(0, hs / 2 + 0.4 * ctx.Scale, 0))
	end,
	Fangs = function(ctx, color)
		local hs = ctx.Head.Size.X
		for _, side in { -1, 1 } do
			local fang = makePart("MutationFang", Vector3.new(0.28, 0.8, 0.28) * ctx.Scale, color, ctx.Model)
			snap(fang, ctx.Head, CFrame.new(side * hs * 0.2, -hs / 2 - 0.3 * ctx.Scale, -hs / 2 + 0.2 * ctx.Scale))
		end
	end,
	ShellDome = function(ctx, color)
		local dome = ball("MutationDome", math.min(ctx.W, ctx.L) * 0.95, color, ctx.Model)
		dome.Material = Enum.Material.Glass
		dome.Transparency = 0.35
		snap(dome, ctx.Root, CFrame.new(0, ctx.TopY, ctx.L * 0.05))
	end,
	DrippingClaws = function(ctx, color)
		for _, x in { -0.38, -0.18, 0.18, 0.38 } do
			local drip = ball("MutationDrip", 0.45 * ctx.Scale, color, ctx.Model)
			drip.Material = Enum.Material.Neon
			snap(drip, ctx.Root, CFrame.new(x * ctx.W, -ctx.H * 0.75, -(ctx.L / 2 + 0.6 * ctx.Scale)))
		end
	end,
	GhostTrail = function(ctx, color)
		local a0 = Instance.new("Attachment")
		a0.Name = "TrailTop"
		a0.Position = Vector3.new(0, ctx.H / 2, ctx.L / 2)
		a0.Parent = ctx.Root
		local a1 = Instance.new("Attachment")
		a1.Name = "TrailBottom"
		a1.Position = Vector3.new(0, -ctx.H / 2, ctx.L / 2)
		a1.Parent = ctx.Root
		local trail = Instance.new("Trail")
		trail.Name = "MutationTrail"
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Color = ColorSequence.new(color)
		trail.Transparency = NumberSequence.new(0.3, 1)
		trail.Lifetime = 0.5
		trail.LightEmission = 1
		trail.Parent = ctx.Root
	end,
	Crown = function(ctx, color)
		local hs = ctx.Head.Size.X
		for i = 0, 4 do
			local a = i / 5 * math.pi * 2
			local gem = makePart("MutationCrown", Vector3.new(0.35, 0.6, 0.35) * ctx.Scale, color, ctx.Model)
			gem.Material = Enum.Material.Neon
			snap(gem, ctx.Head, CFrame.new(math.cos(a) * hs * 0.32, hs / 2 + 0.3 * ctx.Scale, math.sin(a) * hs * 0.32))
		end
	end,
}

local function buildNameTag(model: Model, record: Types.CreatureRecord, stats: Types.StatBlock, humanoid: Humanoid, head: BasePart)
	local gui = Instance.new("BillboardGui")
	gui.Name = "NameTag"
	gui.Size = UDim2.fromOffset(170, 46)
	gui.StudsOffset = Vector3.new(0, head.Size.Y / 2 + 1.8, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 50
	gui.Adornee = head

	local name = Instance.new("TextLabel")
	name.Name = "NameLabel"
	name.BackgroundTransparency = 1
	name.Size = UDim2.new(1, 0, 0, 18)
	name.Font = Enum.Font.BuilderSansBold
	name.TextSize = 16
	name.TextColor3 = Color3.new(1, 1, 1)
	name.TextStrokeTransparency = 0.4
	local mutation = if record.MutationId then Mutations[record.MutationId] else nil
	name.RichText = true
	name.Text = if mutation
		then string.format("%s  <font color='#%s'>★ %s</font>", record.Name, mutation.Color:ToHex(), mutation.Name)
		else record.Name
	name.Parent = gui

	local back = Instance.new("Frame")
	back.Name = "HPBack"
	back.Position = UDim2.fromOffset(25, 20)
	back.Size = UDim2.new(1, -50, 0, 9)
	back.BackgroundColor3 = Color3.fromRGB(30, 32, 38)
	back.BorderSizePixel = 0
	back.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 3)
	corner.Parent = back

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(80, 210, 90)
	fill.BorderSizePixel = 0
	fill.Parent = back
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0, 3)
	fillCorner.Parent = fill

	local statsLabel = Instance.new("TextLabel")
	statsLabel.Name = "StatsLabel"
	statsLabel.BackgroundTransparency = 1
	statsLabel.Position = UDim2.fromOffset(0, 31)
	statsLabel.Size = UDim2.new(1, 0, 0, 14)
	statsLabel.Font = Enum.Font.BuilderSansBold
	statsLabel.TextSize = 12
	statsLabel.TextColor3 = Color3.fromRGB(225, 228, 235)
	statsLabel.TextStrokeTransparency = 0.5
	statsLabel.Text = string.format("%d HP  ·  %g SPD  ·  %g DMG  ·  %g AS", stats.HP, stats.Speed, stats.Damage, stats.AttackSpeed)
	statsLabel.Parent = gui

	local function refresh()
		local ratio = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
		fill.Size = UDim2.fromScale(ratio, 1)
		fill.BackgroundColor3 = Color3.fromRGB(220, 60, 60):Lerp(Color3.fromRGB(80, 210, 90), ratio)
	end
	humanoid.HealthChanged:Connect(refresh)
	refresh()

	gui.Parent = head
end

-- Builds a creature model at the origin (not parented). Returns a Creature with Owner = nil.
function CreatureService:Build(record: Types.CreatureRecord): Creature
	local stats = StatCalc.Calculate(record.Genes, record.MutationId)
	local s = stats.Size
	local bodyColor = StatCalc.BlendColor(record.Genes):Lerp(Color3.new(1, 1, 1), V.BodyTintToWhite)

	local visualCounts: { [string]: number } = {}
	local visualColors: { [string]: Color3 } = {}
	for _, id in record.Genes do
		local gene = Genes[id]
		if gene then
			visualCounts[gene.Visual] = (visualCounts[gene.Visual] or 0) + 1
			visualColors[gene.Visual] = gene.Color
		end
	end

	local longLegs = visualCounts.LongLegs or 0
	local legLen = (V.LegLength + V.SprinterLegBonus * longLegs) * s
	local legThick = (if longLegs > 0 then V.SprinterLegThickness else V.LegThickness) * s
	local legColor = if longLegs > 0 then visualColors.LongLegs:Lerp(bodyColor, 0.3) else bodyColor:Lerp(Color3.new(0, 0, 0), 0.15)

	local W, H, L = V.BodyWidth * s, V.BodyHeight * s, V.BodyLength * s
	local headSize = V.HeadSize * s

	local model = Instance.new("Model")
	model.Name = record.Name
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- stream the whole creature at once

	local root = makePart("HumanoidRootPart", Vector3.new(W, H, L), bodyColor, model)
	root.CanCollide = true
	root.Massless = false
	root.CFrame = CFrame.new()
	model.PrimaryPart = root

	-- Phase 7: AI-generated body (ServerStorage.Templates.CreatureBody) when available.
	-- The box parts stay as invisible joints/colliders so animation + gene snap-ons keep working.
	local templates = ServerStorage:FindFirstChild("Templates")
	local meshTemplate = if V.UseMeshBody and templates then templates:FindFirstChild("CreatureBody") else nil
	local bodyTopY = H / 2

	-- Head on a neck joint (attack lunges animate this).
	local head: Part
	if meshTemplate then
		local hs = headSize * 0.85
		head = makePart("Head", Vector3.new(hs, hs, hs), bodyColor, model)
		head.Transparency = 1
		joint("NeckMotor", head, root, CFrame.new(0, H * 0.62, -L * 0.3), CFrame.new())
	else
		head = makePart("Head", Vector3.new(headSize, headSize, headSize), bodyColor, model)
		joint("NeckMotor", head, root, CFrame.new(0, H * 0.3, -(L / 2 - 0.2 * s)), CFrame.new(0, 0, headSize / 2))
		local eyeSize = V.EyeSize * s
		for _, side in { -1, 1 } do
			local eye = makePart("Eye", Vector3.new(eyeSize, eyeSize, eyeSize * 0.4), Color3.fromRGB(15, 15, 20), model)
			snap(eye, head, CFrame.new(side * headSize * 0.25, headSize * 0.18, -headSize / 2))
		end
		-- Tail
		local tail = makePart("Tail", Vector3.new(0.6 * s, 0.6 * s, V.TailLength * s), bodyColor, model)
		snap(tail, root, CFrame.new(0, H * 0.2, L / 2) * CFrame.Angles(math.rad(25), 0, 0) * CFrame.new(0, 0, V.TailLength * s / 2 - 0.2 * s))
	end

	if meshTemplate then
		root.Transparency = 1
		local tBody = meshTemplate:FindFirstChild("Body") :: MeshPart
		local tFace = meshTemplate:FindFirstChild("Face") :: MeshPart
		local target = Vector3.new(W * V.MeshBodyScale.X, H * V.MeshBodyScale.Y, L * V.MeshBodyScale.Z)
		local scale = target / tBody.Size
		local bodyCF = CFrame.new(0, H * 0.25, 0)
		local bodyMesh = tBody:Clone()
		bodyMesh.Name = "BodyMesh"
		bodyMesh.Size = target
		bodyMesh.Color = bodyColor
		bodyMesh.Anchored = false
		bodyMesh.Massless = true
		bodyMesh.Parent = model
		snap(bodyMesh, root, bodyCF)
		local faceMesh = tFace:Clone()
		faceMesh.Name = "FaceMesh"
		faceMesh.Size = tFace.Size * scale
		-- Eyes take a deep shade of the gene color (the texture is dropped so Color shows).
		local h, sat, _ = bodyColor:ToHSV()
		faceMesh.TextureID = ""
		faceMesh.Material = Enum.Material.Glass
		faceMesh.Color = Color3.fromHSV(h, math.clamp(sat + V.EyeTintSaturationBoost, 0, 1), V.EyeTintValue)
		faceMesh.Anchored = false
		faceMesh.Massless = true
		faceMesh.Parent = model
		local faceWorld = root.CFrame * bodyCF * CFrame.new(tFace.Position * scale + Vector3.new(0, 0, -0.05 * s))
		snap(faceMesh, head, head.CFrame:ToObjectSpace(faceWorld)) -- the face rides the neck joint (lunges)
		-- Small white highlights so the tinted eyes still read as shiny eyes.
		local eyeD = faceMesh.Size.Y
		for _, side in { -1, 1 } do
			local shine = makePart("EyeShine", Vector3.one * eyeD * V.EyeShineSize, Color3.new(1, 1, 1), model)
			shine.Shape = Enum.PartType.Ball
			shine.Material = Enum.Material.Neon
			local eyeX = side * (faceMesh.Size.X / 2 - eyeD / 2)
			snap(shine, faceMesh, CFrame.new(eyeX - eyeD * 0.14, eyeD * 0.2, -faceMesh.Size.Z * 0.42))
		end
		bodyTopY = H * 0.25 + target.Y * 0.42
	end

	-- Legs on hip joints (walk cycle animates these). Diagonal pairs swing together.
	local tLeg = if meshTemplate then meshTemplate:FindFirstChild("Leg") :: MeshPart? else nil
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local leg = makePart("Leg", Vector3.new(legThick, legLen, legThick), legColor, model)
			local hip = CFrame.new(sx * (W / 2 - legThick / 2 - 0.1 * s), -H / 2, sz * (L / 2 - legThick / 2 - 0.2 * s))
			local motor = joint("LegMotor", leg, root, hip, CFrame.new(0, legLen / 2, 0))
			motor:SetAttribute("StridePhase", if sx * sz > 0 then 0 else math.pi)
			if tLeg then
				leg.Transparency = 1
				local legMesh = tLeg:Clone()
				legMesh.Name = "LegMesh"
				legMesh.Size = Vector3.new(legThick * 1.15, legLen, legThick * 1.15)
				legMesh.Color = legColor
				legMesh.Anchored = false
				legMesh.Massless = true
				legMesh.Parent = model
				snap(legMesh, leg, CFrame.new())
			end
		end
	end

	local ctx: BuildContext = { Model = model, Root = root, Head = head, Scale = s, W = W, H = H, L = L, TopY = bodyTopY }
	for _, visual in VISUAL_ORDER do
		local count = visualCounts[visual]
		if count then
			VisualBuilders[visual](ctx, count, visualColors[visual])
		end
	end
	for visual in visualCounts do
		if not VisualBuilders[visual] then
			warn("[CreatureService] No visual builder for " .. visual)
		end
	end

	-- Mutation: glowing outline + its extra body part
	local mutation = if record.MutationId then Mutations[record.MutationId] else nil
	if mutation then
		local builder = MutationBuilders[mutation.Visual]
		if builder then
			builder(ctx, mutation.Color)
		end
		local outline = Instance.new("Highlight")
		outline.Name = "MutationOutline"
		outline.FillTransparency = 1
		outline.OutlineColor = mutation.Color
		outline.OutlineTransparency = 0
		outline.DepthMode = Enum.HighlightDepthMode.Occluded
		outline.Parent = model
		model:SetAttribute("MutationId", mutation.Id)
	end

	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = legLen
	humanoid.MaxHealth = stats.HP
	humanoid.Health = stats.HP
	humanoid.WalkSpeed = stats.Speed
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.AutoJumpEnabled = false
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false) -- HP 0 = defeated, handled by game code
	humanoid.Parent = model

	buildNameTag(model, record, stats, humanoid, head)
	model:SetAttribute("CreatureId", record.Id)
	model:SetAttribute("WalkSpeedBase", stats.Speed)

	return {
		Owner = nil,
		Record = record,
		Stats = stats,
		Model = model,
		Humanoid = humanoid,
		Root = root,
		Reach = L / 2 + headSize - 0.2 * s,
		BodyRadius = math.max(W, L) / 2,
		RootHeight = legLen + H / 2,
		State = "Follow",
		Moving = false,
		NextAttackAt = 0,
	}
end

------------------------------------------------------------------------
-- Lab AI
------------------------------------------------------------------------

local function flat(v: Vector3, y: number): Vector3
	return Vector3.new(v.X, y, v.Z)
end

local function think(c: Creature)
	if c.State == "Battle" or not c.Owner or c.Humanoid.Health <= 0 or not c.Model.Parent then
		return
	end
	if c.Model:GetAttribute("PlayerControlled") then
		return -- the player is driving it (wild control mode)
	end
	local pos = c.Root.Position

	if c.State == "Attack" then
		local dummy = DummyService:Get(c.Owner)
		if not dummy or not dummy.Alive or (DummyService:GetPosition(dummy) - pos).Magnitude > Balance.Creature.DummyMaxDistance then
			c.State = "Follow"
		else
			local target = flat(DummyService:GetPosition(dummy), pos.Y)
			local edgeDistance = (target - pos).Magnitude - c.Reach - DummyService:GetRadius(dummy)
			if edgeDistance <= Balance.Creature.AttackRange then
				if c.Moving then
					c.Humanoid:MoveTo(pos)
					c.Moving = false
				end
				c.Root.CFrame = CFrame.lookAt(pos, target)
				local now = os.clock()
				if now >= c.NextAttackAt then
					-- Schedule from the previous hit (not from "now") so AI tick timing doesn't slow attacks down.
					local interval = 1 / c.Stats.AttackSpeed
					local from = if c.NextAttackAt > now - interval then c.NextAttackAt else now
					c.NextAttackAt = from + interval
					local windup = Balance.Combat.AttackWindup
					RemoteService:FireAllClients(RemoteNames.Events.CreatureAttack, c.Model, windup, false)
					local owner = c.Owner
					task.delay(windup, function()
						if c.State == "Attack" and c.Model.Parent then
							DummyService:ApplyDamage(dummy, c.Stats.Damage, owner)
						end
					end)
				end
			else
				c.Humanoid:MoveTo(target)
				c.Moving = true
			end
			return
		end
	end

	-- Containment breach: creatures near the boss fight it automatically (auto-attacks only).
	local breach = CreatureService.BreachTarget
	if breach and breach.Root.Parent and breach.IsAlive() and (breach.Root.Position - pos).Magnitude <= Balance.Breach.CreatureAggroRange then
		local target = flat(breach.Root.Position, pos.Y)
		local edgeDistance = (target - pos).Magnitude - c.Reach - breach.Radius
		if edgeDistance <= Balance.Creature.AttackRange then
			if c.Moving then
				c.Humanoid:MoveTo(pos)
				c.Moving = false
			end
			c.Root.CFrame = CFrame.lookAt(pos, target)
			local now = os.clock()
			if now >= c.NextAttackAt then
				local interval = 1 / c.Stats.AttackSpeed
				local from = if c.NextAttackAt > now - interval then c.NextAttackAt else now
				c.NextAttackAt = from + interval
				local windup = Balance.Combat.AttackWindup
				RemoteService:FireAllClients(RemoteNames.Events.CreatureAttack, c.Model, windup, false)
				local owner = c.Owner
				task.delay(windup, function()
					if owner and c.Model.Parent and c.Humanoid.Health > 0 and breach.IsAlive() then
						breach.OnHit(owner, c.Stats.Damage)
					end
				end)
			end
		else
			c.Humanoid:MoveTo(target)
			c.Moving = true
		end
		return
	end

	-- Follow the owner. Gap is measured from the owner to the creature's front edge (+1 stud for the owner's body).
	local character = c.Owner.Character
	local ownerRoot = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not ownerRoot then
		return
	end
	local ownerPos = flat(ownerRoot.Position, pos.Y)
	local offset = pos - ownerPos
	local distance = offset.Magnitude
	if (ownerRoot.Position - pos).Magnitude > Balance.Creature.TeleportIfFartherThan then
		-- Owner teleported / respawned: warp to them instead of walking across the map.
		local behind = ownerRoot.Position - flat(ownerRoot.CFrame.LookVector, 0) * (Balance.Creature.FollowDistance + c.Reach + 1)
		local groundY = ownerRoot.Position.Y - 3
		CreatureService:PlaceAt(c, CFrame.lookAt(Vector3.new(behind.X, groundY, behind.Z), Vector3.new(ownerRoot.Position.X, groundY, ownerRoot.Position.Z)))
		c.Moving = false
		return
	end
	local want = Balance.Creature.FollowDistance + c.Reach + 1
	if distance > want + Balance.Creature.FollowTolerance then
		local dir = if distance > 0.01 then offset.Unit else Vector3.new(0, 0, 1)
		c.Humanoid:MoveTo(ownerPos + dir * want)
		c.Moving = true
	elseif c.Moving then
		c.Humanoid:MoveTo(pos)
		c.Moving = false
	end
end

------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------

function CreatureService:Init()
	local old = workspace:FindFirstChild("Creatures")
	if old then
		old:Destroy()
	end
	creaturesFolder = Instance.new("Folder")
	creaturesFolder.Name = "Creatures"
	creaturesFolder.Parent = workspace
end

function CreatureService:Start()
	Players.PlayerRemoving:Connect(function(player)
		CreatureService:Despawn(player)
	end)

	task.spawn(function()
		while true do
			task.wait(Balance.Creature.ThinkInterval)
			for _, c in active do
				local ok, err = pcall(think, c)
				if not ok then
					warn("[CreatureService] think error: " .. tostring(err))
				end
			end
		end
	end)
end

function CreatureService:GetActive(player: Player): Creature?
	return active[player]
end

function CreatureService:HasActive(player: Player): boolean
	return active[player] ~= nil
end

function CreatureService:Despawn(player: Player)
	local c = active[player]
	if c then
		active[player] = nil
		c.Model:Destroy()
	end
end

function CreatureService:StartAttack(player: Player)
	local c = active[player]
	if not c or c.State == "Battle" then
		return
	end
	local dummy = DummyService:Get(player)
	if not dummy or (DummyService:GetPosition(dummy) - c.Root.Position).Magnitude > Balance.Creature.DummyMaxDistance then
		RemoteService:Notify(player, "Your Test Dummy is in your lab. Go there first!", "error")
		return
	end
	if not dummy.Alive then
		RemoteService:Notify(player, "The dummy is respawning. Try again in a moment.", "error")
		return
	end
	c.State = "Attack"
end

-- Place a creature so its feet touch the floor at groundCFrame (position + facing).
function CreatureService:PlaceAt(c: Creature, groundCFrame: CFrame)
	c.Model:PivotTo(CFrame.new(groundCFrame.Position + Vector3.new(0, c.RootHeight, 0)) * groundCFrame.Rotation)
	c.Root.AssemblyLinearVelocity = Vector3.zero
	c.Root.AssemblyAngularVelocity = Vector3.zero
end

-- Full HP. multiplier is used in battle (Balance.Battle.HealthMultiplier).
function CreatureService:Heal(c: Creature, multiplier: number?)
	local maxHealth = c.Stats.HP * (multiplier or 1)
	c.Humanoid.MaxHealth = maxHealth
	c.Humanoid.Health = maxHealth
end

-- Spawns (or replaces) a player's lab creature.
function CreatureService:Spawn(owner: Player, record: Types.CreatureRecord, groundCFrame: CFrame): Model
	CreatureService:Despawn(owner)

	local c = CreatureService:Build(record)
	c.Owner = owner
	c.Model:SetAttribute("OwnerUserId", owner.UserId)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "AttackPrompt"
	prompt.ActionText = "Attack Dummy"
	prompt.ObjectText = record.Name
	prompt.HoldDuration = Balance.Prompts.HoldDuration
	prompt.MaxActivationDistance = Balance.Creature.PromptDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = c.Root
	prompt.Triggered:Connect(function(player: Player)
		if player ~= owner then
			RemoteService:Notify(player, "That's not your specimen.", "error")
			return
		end
		CreatureService:StartAttack(owner)
	end)

	CreatureService:PlaceAt(c, groundCFrame)
	c.Model.Parent = creaturesFolder
	c.Root:SetNetworkOwner(nil) -- server controls creatures in the lab
	active[owner] = c
	return c.Model
end

-- Practice-bot creature (Studio only, used by BattleService).
function CreatureService:SpawnBot(record: Types.CreatureRecord, groundCFrame: CFrame): Creature
	local c = CreatureService:Build(record)
	c.State = "Battle"
	c.Model:SetAttribute("OwnerUserId", 0)
	CreatureService:Heal(c, Balance.Battle.HealthMultiplier)
	CreatureService:PlaceAt(c, groundCFrame)
	c.Model.Parent = creaturesFolder
	c.Root:SetNetworkOwner(nil)
	return c
end

-- Switch a player's creature into battle mode at the given arena spot.
function CreatureService:EnterBattle(player: Player, groundCFrame: CFrame): Creature?
	local c = active[player]
	if not c then
		return nil
	end
	c.State = "Battle"
	c.Moving = false
	CreatureService:Heal(c, Balance.Battle.HealthMultiplier)
	c.Humanoid.WalkSpeed = c.Stats.Speed
	local prompt = c.Root:FindFirstChild("AttackPrompt") :: ProximityPrompt?
	if prompt then
		prompt.Enabled = false
	end
	CreatureService:PlaceAt(c, groundCFrame)
	return c
end

-- Move a player's creature (lab <-> hall teleports).
function CreatureService:TeleportTo(player: Player, groundCFrame: CFrame)
	local c = active[player]
	if not c or c.State == "Battle" then
		return
	end
	c.State = "Follow"
	c.Moving = false
	CreatureService:PlaceAt(c, groundCFrame)
end

-- Back to the lab: server control, full HP, next to the owner.
function CreatureService:ExitBattle(player: Player, groundCFrame: CFrame)
	local c = active[player]
	if not c then
		return
	end
	c.Root.Anchored = false
	c.State = "Follow"
	c.Moving = false
	CreatureService:Heal(c)
	c.Humanoid.WalkSpeed = c.Stats.Speed
	local prompt = c.Root:FindFirstChild("AttackPrompt") :: ProximityPrompt?
	if prompt then
		prompt.Enabled = true
	end
	CreatureService:PlaceAt(c, groundCFrame)
	if c.Root:CanSetNetworkOwnership() then
		c.Root:SetNetworkOwner(nil)
	end
end

return CreatureService
