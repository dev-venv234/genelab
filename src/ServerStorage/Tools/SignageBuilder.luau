--!nocheck
-- BUILD TOOL (edit time only): hanging wayfinding signs over the Grand Hall's main aisle (Stage H).
local CS = game:GetService("CollectionService")
local M = {}

local DARK = Color3.fromRGB(16, 22, 32)
local CYAN = Color3.fromRGB(110, 225, 255)
local GOLD = Color3.fromRGB(255, 210, 90)
local GREEN = Color3.fromRGB(120, 255, 150)
local PURPLE = Color3.fromRGB(200, 160, 255)
local ORANGE = Color3.fromRGB(255, 160, 80)
local WHITE = Color3.fromRGB(235, 240, 245)

-- each gantry: z, then { left, center, right } = { text, color }
M.Gantries = {
	{ z = 548, left = { "← LABS 1–12", CYAN }, center = { "↑ THE GRAND HALL", WHITE }, right = { "LABS 13–24 →", CYAN } },
	{ z = 468, left = { "← LABS", CYAN }, center = { "↑ CONTAINMENT TANK", GREEN }, right = { "LABS →", CYAN } },
	{ z = 300, left = { "← HALL OF FAME", GOLD }, center = { "↑ ARENA · TRANSIT · JUNGLE", WHITE }, right = { "TRADING HALL →", ORANGE } },
	{ z = 130, left = { "← HALL OF FAME", GOLD }, center = { "↑ ARENA · TRANSIT · JUNGLE", WHITE }, right = { "GENE EXCHANGE →", ORANGE } },
	{ z = -5, left = { "← ARENA GATE", Color3.fromRGB(255, 120, 110) }, center = { "↑ THE JUNGLE", GREEN }, right = { "DISCOVERY BOARD →", PURPLE } },
	{ z = -95, left = { "← ARENA GATE", Color3.fromRGB(255, 120, 110) }, center = { "↑ THE JUNGLE", GREEN }, right = { "BIOME TRANSIT STATION →", CYAN } },
	{ z = -215, left = { "", WHITE }, center = { "↑ THE JUNGLE GATE ↑", GREEN }, right = { "", WHITE } },
}

local function label(gui, text, color, x, w)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position = UDim2.fromScale(x, 0)
	t.Size = UDim2.fromScale(w, 1)
	t.Font = Enum.Font.GothamBlack
	t.TextScaled = true
	t.TextColor3 = color
	t.Text = text
	t.Parent = gui
end

function M.Build()
	local hall = workspace.Hall
	local old = hall:FindFirstChild("Signage")
	if old then old:Destroy() end
	local folder = Instance.new("Folder"); folder.Name = "Signage"; folder.Parent = hall
	local Y = 56
	for _, g in M.Gantries do
		local board = Instance.new("Part")
		board.Name = "Gantry"
		board.Size = Vector3.new(76, 8, 1)
		board.CFrame = CFrame.new(0, Y, g.z)
		board.Anchored = true
		board.CanCollide = false
		board.CanTouch = false
		board.CanQuery = false
		board.Color = DARK
		board.Material = Enum.Material.Metal
		board.Parent = folder
		for _, face in { Enum.NormalId.Back, Enum.NormalId.Front } do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
			gui.CanvasSize = Vector2.new(1900, 200)
			gui.LightInfluence = 0
			gui.MaxDistance = 300
			gui.Parent = board
			-- on the back face the left/right sides read mirrored relative to the walker, so swap them
			local L, R = g.left, g.right
			if face == Enum.NormalId.Front then L, R = R, L end
			label(gui, L[1], L[2], 0.01, 0.3)
			label(gui, g.center[1], g.center[2], 0.31, 0.38)
			label(gui, R[1], R[2], 0.69, 0.3)
		end
		local strip = Instance.new("Part")
		strip.Name = "GantryGlow"
		strip.Size = Vector3.new(76, 0.4, 1.2)
		strip.CFrame = CFrame.new(0, Y - 4.2, g.z)
		strip.Anchored = true
		strip.CanCollide = false
		strip.CanTouch = false
		strip.CanQuery = false
		strip.Color = CYAN
		strip.Material = Enum.Material.Neon
		strip.Parent = folder
		for _, s in { -34, 34 } do
			local cable = Instance.new("Part")
			cable.Name = "Cable"
			cable.Size = Vector3.new(0.5, 66, 0.5)
			cable.CFrame = CFrame.new(s, Y + 33, g.z)
			cable.Anchored = true
			cable.CanCollide = false
			cable.CanTouch = false
			cable.CanQuery = false
			cable.Color = Color3.fromRGB(70, 76, 86)
			cable.Material = Enum.Material.Metal
			cable.Parent = folder
		end
	end
	return #folder:GetChildren()
end

return M
