--!strict
-- BUILD TOOL (edit time): makes the plants and trees fuller and more natural WITHOUT replacing them. Each existing plant keeps its
-- parts and gets extra leaf clusters, drooping fronds, flowers, fruit and moss with natural colour variation.
-- Every extra is tagged "FoliageExtra" so the Phone graphics mode thins them out. Run per folder: Upgrade(folder).
local CS = game:GetService("CollectionService")
local FoliageUpgrade = {}

local rng = Random.new(2026)

local function jitter(c: Color3, hv: number, sv: number, vv: number): Color3
	local h, s, v = c:ToHSV()
	return Color3.fromHSV((h + rng:NextNumber(-hv, hv)) % 1, math.clamp(s + rng:NextNumber(-sv, sv), 0, 1), math.clamp(v + rng:NextNumber(-vv, vv), 0, 1))
end

local function extra(parent: Instance, name: string, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Color = color
	p.Material = mat
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	CS:AddTag(p, "FoliageExtra")
	p.Parent = parent
	return p
end

local LEAF = Enum.Material.LeafyGrass

local function find(model: Model, name: string): { BasePart }
	local out = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name == name then
			table.insert(out, d)
		end
	end
	return out
end

-- a canopy disc: scatter leaf clusters through the disc volume so the flat top becomes a lumpy, layered crown
local function canopyTree(model: Model)
	for _, disc in find(model, "Canopy") do
		local thin = math.min(disc.Size.X, disc.Size.Y, disc.Size.Z)
		local axis = if disc.Size.X == thin then "X" elseif disc.Size.Y == thin then "Y" else "Z"
		local other: { number } = {}
		for _, v in { disc.Size.X, disc.Size.Y, disc.Size.Z } do
			if v ~= thin or #other == 2 then
				table.insert(other, v)
			end
		end
		local radius = math.max(other[1] or thin, other[2] or thin) / 2
		local base = disc.Color
		local count = 16
		for i = 1, count do
			local ang = rng:NextNumber(0, math.pi * 2)
			local r = radius * math.sqrt(rng:NextNumber(0.25, 1.0))
			local a, b = math.cos(ang) * r, math.sin(ang) * r
			local lift = rng:NextNumber(-thin * 0.4, thin * 0.9 + radius * 0.08)
			local off = if axis == "X" then Vector3.new(lift, a, b) elseif axis == "Y" then Vector3.new(a, lift, b) else Vector3.new(a, b, lift)
			local d = rng:NextNumber(radius * 0.3, radius * 0.52)
			-- crowns are lighter on top, darker underneath
			local tone = jitter(base, 0.03, 0.12, 0.1)
			if lift > thin * 0.3 then
				tone = tone:Lerp(Color3.fromRGB(150, 190, 70), 0.22)
			end
			extra(model, "LeafCluster", Enum.PartType.Ball, Vector3.new(d, d * rng:NextNumber(0.55, 0.8), d), CFrame.new(disc.Position + off) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), tone, LEAF)
		end
	end
	-- roots, moss and undergrowth around the base of the trunk
	local trunk = find(model, "Trunk")[1]
	if trunk then
		local tall = math.max(trunk.Size.X, trunk.Size.Y, trunk.Size.Z)
		local girth = math.min(trunk.Size.X, trunk.Size.Y, trunk.Size.Z)
		local gx = trunk.Position.X
		local gz = trunk.Position.Z
		local groundY = trunk.Position.Y - tall / 2
		-- the flat wedge "tent flaps" at the base become proper curved-looking roots (angled cylinders fading into the ground)
		for _, b in find(model, "Buttress") do
			local flat = Vector3.new(b.Position.X - gx, 0, b.Position.Z - gz)
			if flat.Magnitude < 0.1 then
				flat = Vector3.new(1, 0, 0)
			end
			local out = flat.Unit
			local rlen = girth * rng:NextNumber(1.3, 1.9)
			local start = Vector3.new(gx, groundY + girth * 0.55, gz) + out * (girth * 0.35)
			local dirv = (out * 1.0 + Vector3.new(0, -0.62, 0)).Unit
			local mid = start + dirv * rlen / 2
			local up = Vector3.new(0, 1, 0)
			local vy = (up - dirv * dirv:Dot(up)).Unit
			local thick = girth * rng:NextNumber(0.13, 0.2)
			local root = extra(model, "Root", Enum.PartType.Cylinder, Vector3.new(rlen, thick, thick), CFrame.fromMatrix(mid, dirv, vy), trunk.Color:Lerp(Color3.fromRGB(60, 46, 34), 0.25), Enum.Material.Wood)
			root.CanCollide = false
			b:Destroy()
		end
		extra(model, "MossRing", Enum.PartType.Cylinder, Vector3.new(3.2, girth * 1.06, girth * 1.06), CFrame.new(gx, groundY + 1.6, gz) * CFrame.Angles(0, 0, math.pi / 2), jitter(Color3.fromRGB(70, 110, 48), 0.03, 0.1, 0.08), Enum.Material.Grass)
		extra(model, "LeafLitter", Enum.PartType.Cylinder, Vector3.new(0.12, girth * 3.4, girth * 3.4), CFrame.new(gx, groundY + 0.1, gz) * CFrame.Angles(0, 0, math.pi / 2), jitter(Color3.fromRGB(88, 70, 40), 0.02, 0.1, 0.06), Enum.Material.Ground)
		for i = 1, 3 do
			local ang = (i / 3) * math.pi * 2 + rng:NextNumber(0, 1)
			local rr = girth * rng:NextNumber(1.3, 2.0)
			local d = rng:NextNumber(2.2, 3.6)
			extra(model, "Undergrowth", Enum.PartType.Ball, Vector3.new(d, d * 0.7, d), CFrame.new(gx + math.cos(ang) * rr, groundY + d * 0.3, gz + math.sin(ang) * rr), jitter(Color3.fromRGB(60, 112, 44), 0.04, 0.12, 0.1), LEAF)
		end
		for i = 1, 5 do
			local ang = rng:NextNumber(0, math.pi * 2)
			local y = groundY + tall * rng:NextNumber(0.12, 0.7)
			local pos = Vector3.new(gx + math.cos(ang) * (girth / 2 + 0.05), y, gz + math.sin(ang) * (girth / 2 + 0.05))
			extra(model, "TrunkMoss", Enum.PartType.Block, Vector3.new(rng:NextNumber(1.6, 3), rng:NextNumber(3, 7), 0.25), CFrame.lookAt(pos, pos + Vector3.new(math.cos(ang), 0, math.sin(ang))), jitter(Color3.fromRGB(78, 122, 52), 0.03, 0.1, 0.08), Enum.Material.Grass)
		end
	end
	-- hanging moss/epiphyte tufts on the branches
	for _, br in find(model, "Branch") do
		for _ = 1, 1 do
			local pos = br.Position + Vector3.new(rng:NextNumber(-3, 3), 0.8, rng:NextNumber(-3, 3))
			extra(model, "Epiphyte", Enum.PartType.Ball, Vector3.new(2.2, 1.2, 2.2), CFrame.new(pos), jitter(Color3.fromRGB(86, 140, 60), 0.03, 0.1, 0.08), LEAF)
		end
	end
	-- a few small flowers on the trunk vines
	for _, vine in find(model, "Vine") do
		if rng:NextNumber() < 0.35 then
			local pal = { Color3.fromRGB(255, 110, 150), Color3.fromRGB(255, 190, 70), Color3.fromRGB(190, 120, 255), Color3.fromRGB(255, 255, 255) }
			extra(model, "Flower", Enum.PartType.Ball, Vector3.new(0.9, 0.9, 0.9), vine.CFrame * CFrame.new(rng:NextNumber(-0.4, 0.4), rng:NextNumber(-vine.Size.Y / 3, vine.Size.Y / 3), 0.4), pal[rng:NextInteger(1, #pal)], Enum.Material.SmoothPlastic)
		end
	end
end

local function palm(model: Model)
	local fronds = find(model, "Frond")
	local trunks = find(model, "Trunk")
	local top: Vector3 = model:GetPivot().Position
	for _, t in trunks do
		if t.Position.Y + t.Size.Y / 2 > top.Y then
			top = t.Position + Vector3.new(0, t.Size.Y / 2, 0)
		end
	end
	if #trunks == 0 then
		return
	end
	local tint = if #fronds > 0 then fronds[1].Color else Color3.fromRGB(58, 110, 44)
	-- 4 more drooping fronds in a ring, each a long thin blade that tips down
	for i = 1, 4 do
		local ang = (i / 4) * math.pi * 2 + rng:NextNumber(0, 1.2)
		local len = rng:NextNumber(7, 11)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local mid = top + dir * (len * 0.42) + Vector3.new(0, -len * 0.12 + 0.6, 0)
		local cf = CFrame.lookAt(mid, mid + dir + Vector3.new(0, -0.6, 0))
		extra(model, "DroopFrond", Enum.PartType.Block, Vector3.new(rng:NextNumber(1.4, 2.4), 0.12, len), cf, jitter(tint, 0.03, 0.1, 0.1), LEAF)
	end
	-- coconuts / fruit cluster
	for _ = 1, 3 do
		extra(model, "Fruit", Enum.PartType.Ball, Vector3.new(0.9, 0.9, 0.9), CFrame.new(top + Vector3.new(rng:NextNumber(-0.8, 0.8), -0.9, rng:NextNumber(-0.8, 0.8))), Color3.fromRGB(110, 78, 40), Enum.Material.Wood)
	end
end

local function bush(model: Model)
	local leaves = find(model, "Leaves")
	if #leaves == 0 then
		return
	end
	local ref = leaves[1]
	local radius = math.max(ref.Size.X, ref.Size.Z) / 2
	for _ = 1, 4 do
		local ang = rng:NextNumber(0, math.pi * 2)
		local r = radius * rng:NextNumber(0.4, 0.95)
		local d = radius * rng:NextNumber(0.7, 1.1)
		extra(model, "LeafPuff", Enum.PartType.Ball, Vector3.new(d, d * 0.75, d), CFrame.new(ref.Position + Vector3.new(math.cos(ang) * r, rng:NextNumber(-0.4, 0.8), math.sin(ang) * r)), jitter(ref.Color, 0.03, 0.12, 0.1), LEAF)
	end
	-- berries / blossoms on about half the bushes
	if rng:NextNumber() < 0.55 then
		local pal = { Color3.fromRGB(235, 70, 90), Color3.fromRGB(255, 200, 60), Color3.fromRGB(180, 110, 240), Color3.fromRGB(255, 140, 200) }
		local c = pal[rng:NextInteger(1, #pal)]
		for _ = 1, 4 do
			local ang = rng:NextNumber(0, math.pi * 2)
			extra(model, "Blossom", Enum.PartType.Ball, Vector3.new(0.7, 0.7, 0.7), CFrame.new(ref.Position + Vector3.new(math.cos(ang) * radius * 0.8, ref.Size.Y * 0.35 + rng:NextNumber(0, 0.6), math.sin(ang) * radius * 0.8)), c, Enum.Material.SmoothPlastic)
		end
	end
end

local function fern(model: Model)
	local leaves = find(model, "Leaf")
	if #leaves == 0 then
		return
	end
	local center = model:GetPivot().Position
	local tint = leaves[1].Color
	for _ = 1, 2 do
		local ang = rng:NextNumber(0, math.pi * 2)
		local len = rng:NextNumber(4, 6.5)
		local dir = Vector3.new(math.cos(ang), 0, math.sin(ang))
		local tip = center + dir * len * 0.5 + Vector3.new(0, 1.6, 0)
		extra(model, "FernArch", Enum.PartType.Block, Vector3.new(rng:NextNumber(1.2, 1.9), 0.1, len), CFrame.lookAt(tip, tip + dir + Vector3.new(0, -0.55, 0)), jitter(tint, 0.03, 0.1, 0.1), LEAF)
	end
end

local function planter(model: Model)
	-- Hall planters: add drooping fronds and a few blossoms
	for _, f in find(model, "Frond") do
		local dir = f.CFrame.LookVector
		extra(model, "DroopFrond", Enum.PartType.Block, Vector3.new(f.Size.X * 0.9, 0.1, f.Size.Z * 0.8), CFrame.lookAt(f.Position + dir * f.Size.Z * 0.45 + Vector3.new(0, -0.6, 0), f.Position + dir * f.Size.Z + Vector3.new(0, -2.2, 0)), jitter(f.Color, 0.03, 0.1, 0.08), LEAF)
	end
	local bushes = find(model, "Bush")
	if bushes[1] then
		for _ = 1, 3 do
			local ang = rng:NextNumber(0, math.pi * 2)
			local b = bushes[1]
			extra(model, "Blossom", Enum.PartType.Ball, Vector3.new(0.7, 0.7, 0.7), CFrame.new(b.Position + Vector3.new(math.cos(ang) * b.Size.X * 0.4, b.Size.Y * 0.3, math.sin(ang) * b.Size.X * 0.4)), Color3.fromRGB(255, 120, 170), Enum.Material.SmoothPlastic)
		end
	end
end

local HANDLERS: { [string]: (Model) -> () } = {
	CanopyTree = canopyTree,
	Palm = palm,
	Bush = bush,
	Fern = fern,
	Planter = planter,
}

-- Upgrades every plant model under `root` (idempotent: a plant is only upgraded once). Returns counts.
function FoliageUpgrade.Upgrade(root: Instance): { [string]: number }
	local counts: { [string]: number } = {}
	for _, m in root:GetDescendants() do
		local handler = HANDLERS[m.Name]
		if handler and m:IsA("Model") and not m:GetAttribute("Upgraded") then
			handler(m)
			m:SetAttribute("Upgraded", true)
			counts[m.Name] = (counts[m.Name] or 0) + 1
		end
	end
	return counts
end

-- Removes everything this tool added under `root` so it can be run again with new settings.
function FoliageUpgrade.Reset(root: Instance): number
	local n = 0
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") and CS:HasTag(d, "FoliageExtra") then
			d:Destroy()
			n += 1
		end
	end
	for _, m in root:GetDescendants() do
		if m:IsA("Model") and m:GetAttribute("Upgraded") then
			m:SetAttribute("Upgraded", nil)
		end
	end
	return n
end

return FoliageUpgrade
