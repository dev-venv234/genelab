-- BUILD TOOL (edit time): places ZETA scooter docks around the hall. Each dock has two display scooters, a sign and an E prompt
-- that ScooterService listens to (tag "ScooterDock"). Skips any spot that would clip into something solid.
local CS = game:GetService("CollectionService")
local ScooterModel = require(game.ReplicatedStorage.Shared.ScooterModel)

local Builder = {}

local FLOOR_TOP = 2.606
local CYAN = Color3.fromRGB(70, 225, 255)
local NAVY = Color3.fromRGB(14, 26, 48)

-- candidate spots (x, z, facing yaw in degrees)
local SPOTS = {
	{ -76, 585, 0 }, { 64, 585, 0 }, { -76, 440, 0 }, { 64, 440, 0 }, { -76, 300, 0 }, { 64, 300, 0 },
	{ -76, 160, 0 }, { 64, 160, 0 }, { -76, 20, 0 }, { 64, 20, 0 }, { -76, -110, 0 }, { 64, -110, 0 },
	{ -96, -32, 90 },
}

local function solid(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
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
	p.Parent = parent
	return p
end

local function free(cf: CFrame, size: Vector3, ignore: { Instance }): boolean
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = ignore
	for _, p in workspace:GetPartBoundsInBox(cf, size, op) do
		local n = p.Name
		if n ~= "FloorWest" and n ~= "FloorEast" and n ~= "CenterInlay" and p.CanCollide then
			return false
		end
	end
	return true
end

function Builder.Build(): string
	local hall = workspace.Hall
	local old = hall:FindFirstChild("ScooterDocks")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "ScooterDocks"
	local built, skipped = 0, 0
	for _, s in SPOTS do
		local cf = CFrame.new(s[1], FLOOR_TOP, s[2]) * CFrame.Angles(0, math.rad(s[3]), 0)
		if not free(cf * CFrame.new(0, 4, 0), Vector3.new(9, 7, 8), { root }) then
			skipped += 1
			continue
		end
		local dock = Instance.new("Model")
		dock.Name = "ScooterDock"
		local pad = solid(dock, "Pad", Vector3.new(8, 0.3, 6.5), cf * CFrame.new(0, 0.15, 0), NAVY, Enum.Material.Metal)
		pad.CanQuery = true
		solid(dock, "PadGlow", Vector3.new(7.6, 0.06, 0.25), cf * CFrame.new(0, 0.32, 2.9), CYAN, Enum.Material.Neon)
		solid(dock, "PadGlow", Vector3.new(7.6, 0.06, 0.25), cf * CFrame.new(0, 0.32, -2.9), CYAN, Enum.Material.Neon)
		-- two display scooters
		for _, sx in { -2, 2 } do
			local sc = ScooterModel.new(cf * CFrame.new(sx, 0.3 + 0.6, 0) * CFrame.Angles(0, math.rad(90), 0))
			for _, d in sc:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = true
				end
				if d:IsA("WeldConstraint") then
					d:Destroy()
				end
			end
			sc.Name = "DisplayScooter"
			sc.Parent = dock
		end
		-- sign post
		local postCF = cf * CFrame.new(0, 0, 3.6)
		solid(dock, "SignPost", Vector3.new(0.4, 6, 0.4), postCF * CFrame.new(0, 3, 0), Color3.fromRGB(60, 70, 90), Enum.Material.Metal)
		local sign = solid(dock, "Sign", Vector3.new(6.5, 1.8, 0.3), postCF * CFrame.new(0, 6.4, 0), NAVY, Enum.Material.SmoothPlastic)
		solid(dock, "SignTrim", Vector3.new(6.7, 0.12, 0.35), postCF * CFrame.new(0, 7.35, 0), CYAN, Enum.Material.Neon)
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local g = Instance.new("SurfaceGui")
			g.Face = face
			g.CanvasSize = Vector2.new(520, 144)
			g.Parent = sign
			local t = Instance.new("TextLabel")
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 1
			t.Text = "\u{03B6}  SCOOTERS"
			t.Font = Enum.Font.ArialBold
			t.TextScaled = true
			t.TextColor3 = CYAN
			t.Parent = g
		end
		-- the prompt
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Take / return scooter"
		prompt.ObjectText = "ZETA Scooter"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0.25
		prompt.MaxActivationDistance = 18
		prompt.RequiresLineOfSight = false
		prompt.Parent = pad
		CS:AddTag(pad, "ScooterDock")
		dock.Parent = root
		built += 1
	end
	root.Parent = hall
	return string.format("scooter docks built: %d, skipped (blocked): %d", built, skipped)
end

return Builder
