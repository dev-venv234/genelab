--!strict
-- Minimap for the four new biomes (Stage H): Tundra, Volcanic, Ocean, Toxic. (The Jungle has its own, in
-- JungleController.) One map per biome is built from the biome's config: zone bands, big terrain features,
-- the landmarks you've discovered, and your arrow. Press M (or tap the map) for the big version.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Biomes = require(Config:WaitForChild("Biomes"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local DataController = require(script.Parent:WaitForChild("DataController"))

local BiomeMapController = {}
local localPlayer = Players.LocalPlayer

type MapState = { Biome: any, Gui: ScreenGui, Frame: Frame, Dots: { [string]: Frame }, You: Frame }
local maps: { [string]: MapState } = {}
local activeId = ""
local big = false

local TINTS: { [string]: { Color3 } } = {
	tundra = { Color3.fromRGB(190, 215, 235), Color3.fromRGB(150, 190, 220), Color3.fromRGB(110, 160, 205), Color3.fromRGB(80, 120, 190) },
	volcanic = { Color3.fromRGB(70, 50, 44), Color3.fromRGB(86, 48, 38), Color3.fromRGB(110, 50, 30), Color3.fromRGB(130, 40, 20) },
	ocean = { Color3.fromRGB(60, 150, 180), Color3.fromRGB(40, 110, 150), Color3.fromRGB(24, 70, 120), Color3.fromRGB(10, 30, 70) },
	toxic = { Color3.fromRGB(110, 120, 80), Color3.fromRGB(96, 112, 60), Color3.fromRGB(86, 120, 40), Color3.fromRGB(70, 130, 30) },
}

local function toUV(b: any, x: number, z: number): (number, number)
	local bounds = b.Bounds
	return math.clamp((x - bounds.MinX) / (bounds.MaxX - bounds.MinX), 0, 1), math.clamp((z - bounds.MinZ) / (bounds.MaxZ - bounds.MinZ), 0, 1)
end

local function circle(parent: Instance, b: any, center: Vector3, radius: number, color: Color3, z: number)
	local u, v = toUV(b, center.X, center.Z)
	local w = radius * 2 / (b.Bounds.MaxX - b.Bounds.MinX)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(u, v)
	f.Size = UDim2.fromScale(w, w * (b.Bounds.MaxX - b.Bounds.MinX) / (b.Bounds.MaxZ - b.Bounds.MinZ))
	f.ZIndex = z
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(1, 0); c.Parent = f
	f.Parent = parent
end

local function line(parent: Instance, b: any, a: Vector3, c: Vector3, color: Color3, thick: number, z: number)
	local u1, v1 = toUV(b, a.X, a.Z)
	local u2, v2 = toUV(b, c.X, c.Z)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale((u1 + u2) / 2, (v1 + v2) / 2)
	f.ZIndex = z
	f:SetAttribute("U1", u1); f:SetAttribute("V1", v1); f:SetAttribute("U2", u2); f:SetAttribute("V2", v2); f:SetAttribute("Thick", thick)
	f:AddTag("BiomeMapLine")
	f.Parent = parent
end

local function layoutLines(frame: Frame)
	local size = frame.AbsoluteSize
	for _, f in frame:GetDescendants() do
		if f:IsA("Frame") and f:HasTag("BiomeMapLine") then
			local dx = ((f:GetAttribute("U2") :: number) - (f:GetAttribute("U1") :: number)) * size.X
			local dy = ((f:GetAttribute("V2") :: number) - (f:GetAttribute("V1") :: number)) * size.Y
			f.Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + 1, f:GetAttribute("Thick") :: number)
			f.Rotation = math.deg(math.atan2(dy, dx))
		end
	end
end

local function smallSize(b: any): UDim2
	local ratio = (b.Bounds.MaxZ - b.Bounds.MinZ) / (b.Bounds.MaxX - b.Bounds.MinX)
	return UDim2.fromOffset(110, 110 * ratio)
end

local function features(state: MapState)
	local b, f = state.Biome, state.Frame
	if b.Id == "tundra" then
		for _, l in b.Lakes do circle(f, b, l.Center, l.Radius, Color3.fromRGB(190, 235, 255), 2) end
		for _, m in b.IceMountains do circle(f, b, m.Center, m.Radius * 0.8, Color3.fromRGB(235, 245, 255), 2) end
		for _, c in b.Crevasses do line(f, b, c.From, c.To, Color3.fromRGB(30, 50, 90), 3, 3) end
	elseif b.Id == "volcanic" then
		circle(f, b, b.Volcano.Center, b.Volcano.Radius * 0.85, Color3.fromRGB(70, 56, 56), 2)
		circle(f, b, b.Volcano.Center, b.Volcano.CraterRadius, Color3.fromRGB(255, 120, 30), 3)
		for _, lk in b.LavaLakes do circle(f, b, lk.Center, lk.Radius, Color3.fromRGB(255, 110, 30), 3) end
		for _, r in b.LavaRivers do
			for i = 1, #r.Points - 1 do line(f, b, r.Points[i], r.Points[i + 1], Color3.fromRGB(255, 120, 30), 3, 3) end
		end
		for _, v in b.Vents.Positions do circle(f, b, v, 9, Color3.fromRGB(255, 190, 80), 3) end
	elseif b.Id == "ocean" then
		circle(f, b, b.Base.Center, b.Base.Radius, Color3.fromRGB(200, 240, 255), 3)
		for _, p in b.AirPockets do circle(f, b, p, 12, Color3.fromRGB(230, 250, 255), 3) end
	elseif b.Id == "toxic" then
		for _, p in b.ToxicPools do circle(f, b, p.Center, p.Radius, Color3.fromRGB(140, 255, 60), 3) end
		for _, d in b.DeconStations do circle(f, b, d, 14, Color3.fromRGB(120, 210, 255), 4) end
		circle(f, b, b.Pit.Center, b.Pit.Radius, Color3.fromRGB(40, 10, 10), 3)
	end
end

local function build(b: any): MapState
	local gui = UIUtil.screenGui("BiomeMap_" .. b.Id, 7)
	gui.Enabled = false
	local frame = UIUtil.new("Frame", {
		Name = "Map",
		BackgroundColor3 = Color3.fromRGB(24, 30, 36),
		BackgroundTransparency = 0.12,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -18, 0, 128),
		Size = smallSize(b),
		ClipsDescendants = true,
		Parent = gui,
	}) :: Frame
	UIUtil.corner(frame, 8)
	UIUtil.new("UIStroke", { Color = Color3.fromRGB(170, 200, 220), Thickness = 1.5, Transparency = 0.3, Parent = frame })
	local tints = TINTS[b.Id] or TINTS.tundra
	for i, zone in b.Zones do
		local _, vTop = toUV(b, 0, zone.ZEnd)
		local _, vBottom = toUV(b, 0, zone.ZStart)
		local band = UIUtil.new("Frame", { BorderSizePixel = 0, BackgroundColor3 = tints[i] or tints[1], BackgroundTransparency = 0.25, Position = UDim2.fromScale(0, math.min(vTop, vBottom)), Size = UDim2.fromScale(1, math.abs(vBottom - vTop)), ZIndex = 1, Parent = frame }) :: Frame
		UIUtil.label({ Text = string.upper(zone.Title), TextSize = 9, Font = Enum.Font.BuilderSansBold, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.5, TextTransparency = 0.1, Position = UDim2.fromOffset(3, 1), Size = UDim2.new(1, -6, 0, 11), ZIndex = 2, Parent = band })
	end
	local state: MapState = { Biome = b, Gui = gui, Frame = frame, Dots = {}, You = frame } -- You replaced below
	features(state)
	for _, lm in b.Landmarks do
		local u, v = toUV(b, lm.Position.X, lm.Position.Z)
		local dot = UIUtil.new("Frame", { Name = lm.Id, BackgroundColor3 = Color3.fromRGB(255, 215, 90), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(u, v), Size = UDim2.fromOffset(7, 7), Visible = false, ZIndex = 6, Parent = frame }) :: Frame
		UIUtil.corner(dot, 4)
		UIUtil.new("UIStroke", { Color = Color3.new(0, 0, 0), Thickness = 1, Parent = dot })
		UIUtil.label({ Name = "Label", Text = lm.Name, TextSize = 11, Font = Enum.Font.BuilderSansBold, TextStrokeTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -2), Size = UDim2.fromOffset(150, 12), Visible = false, ZIndex = 7, Parent = dot })
		state.Dots[lm.Id] = dot
	end
	local you = UIUtil.new("Frame", { Name = "You", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(14, 14), ZIndex = 9, Parent = frame }) :: Frame
	UIUtil.label({ Text = "▲", TextSize = 14, Font = Enum.Font.BuilderSansBold, TextColor3 = Color3.fromRGB(80, 220, 255), TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 9, Parent = you })
	UIUtil.label({ Name = "Hint", Text = "[M] MAP", TextSize = 10, Font = Enum.Font.BuilderSansBold, TextColor3 = Color3.fromRGB(220, 235, 245), TextXAlignment = Enum.TextXAlignment.Right, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -4, 1, -2), Size = UDim2.fromOffset(60, 12), ZIndex = 9, Parent = frame })
	state.You = you
	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() layoutLines(frame) end)
	layoutLines(frame)
	return state
end

local function refreshLandmarks()
	local data = DataController:Get()
	local found = if data then (data :: any).Landmarks or {} else {}
	for _, state in maps do
		for id, dot in state.Dots do
			dot.Visible = found[id] == true
			local label = dot:FindFirstChild("Label") :: TextLabel?
			if label then label.Visible = found[id] == true and big end
		end
	end
end

local function setBig(on: boolean)
	big = on
	for _, state in maps do
		local b = state.Biome
		if on then
			local ratio = (b.Bounds.MaxZ - b.Bounds.MinZ) / (b.Bounds.MaxX - b.Bounds.MinX)
			local h = math.min(workspace.CurrentCamera.ViewportSize.Y - 120, 640)
			local w = math.min(h / ratio, workspace.CurrentCamera.ViewportSize.X - 80)
			state.Frame.AnchorPoint = Vector2.new(0.5, 0.5)
			state.Frame.Position = UDim2.fromScale(0.5, 0.52)
			state.Frame.Size = UDim2.fromOffset(w, w * ratio)
		else
			state.Frame.AnchorPoint = Vector2.new(1, 0)
			state.Frame.Position = UDim2.new(1, -18, 0, 128)
			state.Frame.Size = smallSize(b)
		end
	end
	refreshLandmarks()
end

function BiomeMapController:Init()
	for _, biome in { Biomes.Tundra, Biomes.Volcanic, Biomes.Ocean, Biomes.Toxic } do
		maps[biome.Id] = build(biome)
	end
end

function BiomeMapController:Start()
	DataController.Changed:Connect(refreshLandmarks)
	refreshLandmarks()
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.M and activeId ~= "" then
			setBig(not big)
		end
	end)
	for _, state in maps do
		state.Frame.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
				setBig(not big)
			end
		end)
	end
	RunService.Heartbeat:Connect(function()
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local biome = if root then Biomes.BiomeAt(root.Position) else nil
		local id = if biome and maps[biome.Id] then biome.Id else ""
		if id ~= activeId then
			activeId = id
			for bid, state in maps do
				state.Gui.Enabled = bid == id
			end
			if id == "" and big then
				setBig(false)
			end
		end
		local state = maps[activeId]
		if state and root then
			local u, v = toUV(state.Biome, root.Position.X, root.Position.Z)
			state.You.Position = UDim2.fromScale(u, v)
			local look = workspace.CurrentCamera.CFrame.LookVector
			state.You.Rotation = math.deg(math.atan2(look.X, -look.Z))
		end
	end)
end

return BiomeMapController
