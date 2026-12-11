--!strict
-- BUILD TOOL (edit time only): shared helpers for building jungle landmarks.
local CS = game:GetService("CollectionService")
local K = {}

K.rng = Random.new(77)

function K.P(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material?, props: { [string]: any }?, cls: string?): BasePart
	local p = Instance.new(cls or "Part") :: BasePart
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.CanTouch = false
	p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in props do
			if k == "Tag" then
				CS:AddTag(p, v)
			else
				(p :: any)[k] = v
			end
		end
	end
	p.Parent = parent
	return p
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
function K.GroundY(x: number, z: number, fromY: number?): number
	rayParams.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(Vector3.new(x, fromY or 240, z), Vector3.new(0, -320, 0), rayParams)
	return if hit then hit.Position.Y else 0
end

-- Flatten a pad of terrain (for buildings) and return its top Y.
function K.Flatten(center: Vector3, size: Vector3, material: Enum.Material?): number
	local y = K.GroundY(center.X, center.Z)
	local t = workspace.Terrain
	t:FillBlock(CFrame.new(center.X, y + 30, center.Z), Vector3.new(size.X, 60, size.Z), Enum.Material.Air)
	t:FillBlock(CFrame.new(center.X, y - 6, center.Z), Vector3.new(size.X + 4, 12, size.Z + 4), material or Enum.Material.Ground)
	return y
end

function K.Landmark(id: string, name: string): Model
	local folder = workspace.Wild:FindFirstChild("Landmarks")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Landmarks"
		folder.Parent = workspace.Wild
	end
	local old = folder:FindFirstChild(id)
	if old then
		old:Destroy()
	end
	local m = Instance.new("Model")
	m.Name = id
	m:SetAttribute("LandmarkId", id)
	m:SetAttribute("LandmarkName", name)
	CS:AddTag(m, "Landmark")
	m.Parent = folder
	return m
end

function K.Sign(parent: Instance, cf: CFrame, w: number, h: number, lines: { string }, color: Color3?, bg: Color3?)
	local board = K.P(parent, "Sign", Vector3.new(w, h, 0.3), cf, bg or Color3.fromRGB(60, 50, 38), Enum.Material.Wood, { CanCollide = false })
	local g = Instance.new("SurfaceGui")
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 30
	g.LightInfluence = 0.6
	g.Parent = board
	local lay = Instance.new("UIListLayout")
	lay.VerticalAlignment = Enum.VerticalAlignment.Center
	lay.Parent = g
	for i, l in lines do
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.new(1, 0, 1 / #lines * 0.9, 0)
		t.Text = l
		t.TextScaled = true
		t.Font = Enum.Font.GothamBlack
		t.TextColor3 = color or Color3.fromRGB(240, 220, 160)
		t.LayoutOrder = i
		t.Parent = g
	end
	for _, s in { -1, 1 } do
		K.P(parent, "SignPost", Vector3.new(0.5, cf.Position.Y - K.GroundY(cf.Position.X, cf.Position.Z) + h / 2, 0.5), cf * CFrame.new(s * (w / 2 - 0.6), -(cf.Position.Y - K.GroundY(cf.Position.X, cf.Position.Z)) / 2, 0.25), Color3.fromRGB(70, 56, 40), Enum.Material.Wood, { CanCollide = false })
	end
	return board
end

function K.Crate(parent: Instance, cf: CFrame, s: number)
	K.P(parent, "Crate", Vector3.new(s, s, s), cf * CFrame.new(0, s / 2, 0), Color3.fromRGB(150, 118, 70), Enum.Material.WoodPlanks)
	K.P(parent, "CrateBand", Vector3.new(s + 0.1, 0.3, s + 0.1), cf * CFrame.new(0, s * 0.8, 0), Color3.fromRGB(60, 60, 64), Enum.Material.Metal, { CanCollide = false, Tag = "DetailHigh" })
end

function K.Light(part: BasePart, color: Color3, range: number, brightness: number?)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness or 1.5
	l.Parent = part
	CS:AddTag(l, "LightDecor")
	return l
end

return K
