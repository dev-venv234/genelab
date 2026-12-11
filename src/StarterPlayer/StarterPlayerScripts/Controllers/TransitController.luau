--!strict
-- Biome Transit, client side (Stage F). Purely visual: nothing here decides who can travel.
--  * each gate's screen shows your LIVE progress (wins and key mutation) and its lock/glow state
--  * the flash + loading screen while the server moves you
--  * the BIOME UNLOCKED banner
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes)
local Mutations = require(Shared.Config.Mutations)
local RemoteNames = require(Shared.RemoteNames)
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local DataController = require(script.Parent:WaitForChild("DataController"))

local TransitController = {}
local T = Biomes.Transit
local localPlayer = Players.LocalPlayer
local rng = Random.new()

local gui: ScreenGui
local flash: Frame
local loading: Frame
local loadingName: TextLabel
local loadingTag: TextLabel
local loadingTip: TextLabel
local banner: Frame
local bannerTitle: TextLabel
local bannerName: TextLabel
local bannerSub: TextLabel
local loadingToken = 0
local bannerToken = 0

local LOCK_TRANSPARENCY = 0.25

------------------------------------------------------------------------
-- Gate visuals
------------------------------------------------------------------------

local function refreshGate(model: Instance)
	local data = DataController:Get()
	local gate = Biomes.GateById(tostring(model:GetAttribute("BiomeId")))
	if not data or not gate then
		return
	end
	local p = Biomes.GateProgress(gate, data)
	local open = p.Eligible
	local fill = model:FindFirstChild("PortalFill") :: BasePart?
	if fill then
		fill.Transparency = if open then 0.3 else 0.93
		fill.Color = if open then gate.Color else Color3.fromRGB(40, 44, 54)
		local light = fill:FindFirstChildOfClass("PointLight")
		if light then
			light.Enabled = open
		end
		local prompt = fill:FindFirstChildOfClass("ProximityPrompt")
		if prompt then
			prompt.ActionText = if open then "Travel" else "Locked"
		end
	end
	local lock = model:FindFirstChild("Lock")
	if lock then
		for _, part in lock:GetChildren() do
			if part:IsA("BasePart") then
				part.Transparency = if open then 1 else LOCK_TRANSPARENCY
			end
		end
	end
	local screen = model:FindFirstChild("InfoScreen")
	local info = screen and screen:FindFirstChild("Info")
	if not info then
		return
	end
	local status = info:FindFirstChild("Status") :: TextLabel
	local detail = info:FindFirstChild("Detail") :: TextLabel
	local bar = info:FindFirstChild("BarBack") and info.BarBack:FindFirstChild("Bar") :: Frame?
	if open then
		status.Text = "UNLOCKED"
		status.TextColor3 = Color3.fromRGB(110, 255, 140)
		detail.Text = gate.Tagline
		if bar then
			bar.Size = UDim2.fromScale(1, 1)
		end
	else
		status.Text = "LOCKED"
		status.TextColor3 = Color3.fromRGB(255, 100, 100)
		local lines = { string.format("Wins: %d/%d", math.min(p.Wins, p.NeedWins), p.NeedWins) }
		local m = gate.Mutation and Mutations[gate.Mutation]
		if m then
			table.insert(lines, "or own the mutation: " .. string.upper(m.Name))
		end
		detail.Text = table.concat(lines, "\n")
		if bar then
			bar.Size = UDim2.fromScale(math.clamp(p.Wins / math.max(1, p.NeedWins), 0, 1), 1)
		end
	end
end

local function refreshAll()
	for _, model in CollectionService:GetTagged("TransitGate") do
		refreshGate(model)
	end
end

------------------------------------------------------------------------
-- Loading screen / flash / banner
------------------------------------------------------------------------

local function showLoading(biomeId: string, seconds: number)
	loadingToken += 1
	local token = loadingToken
	local gate = Biomes.GateById(biomeId)
	local color = if gate then gate.Color else Color3.fromRGB(80, 220, 255)
	loadingName.Text = if gate then string.upper(gate.Name) else "BIOME TRANSIT STATION"
	loadingName.TextColor3 = color
	loadingTag.Text = if gate then gate.Tagline else "Welcome back."
	loadingTip.Text = "TIP: " .. T.Tips[rng:NextInteger(1, #T.Tips)]
	loading.BackgroundColor3 = Color3.fromRGB(6, 8, 12):Lerp(color, 0.12)
	flash.BackgroundTransparency = 0
	TweenService:Create(flash, TweenInfo.new(T.FlashSeconds), { BackgroundTransparency = 1 }):Play()
	loading.Visible = true
	loading.BackgroundTransparency = 1
	TweenService:Create(loading, TweenInfo.new(T.FlashSeconds), { BackgroundTransparency = 0 }):Play()
	for _, child in loading:GetChildren() do
		if child:IsA("TextLabel") then
			child.TextTransparency = 0
		end
	end
	-- safety: never leave the screen up if the server's "done" never arrives
	task.delay(seconds + 6, function()
		if loadingToken == token then
			loading.Visible = false
		end
	end)
end

local function hideLoading()
	loadingToken += 1
	local token = loadingToken
	flash.BackgroundTransparency = 0.2
	TweenService:Create(flash, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
	TweenService:Create(loading, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
	for _, child in loading:GetChildren() do
		if child:IsA("TextLabel") then
			TweenService:Create(child, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		end
	end
	task.delay(0.6, function()
		if loadingToken == token then
			loading.Visible = false
		end
	end)
end

local function showBanner(playerName: string, biomeName: string, color: Color3, how: string)
	bannerToken += 1
	local token = bannerToken
	local mine = playerName == localPlayer.DisplayName
	bannerTitle.Text = "BIOME UNLOCKED"
	bannerTitle.TextColor3 = color
	bannerName.Text = string.upper(biomeName)
	bannerName.TextColor3 = Color3.new(1, 1, 1)
	bannerSub.Text = if mine then (if how == "wins" then "You earned it with your wins!" else "Your mutation opened the way!") else (playerName .. " unlocked it")
	banner.Visible = true
	banner.Position = UDim2.new(0.5, 0, 0, -160)
	TweenService:Create(banner, TweenInfo.new(0.5, Enum.EasingStyle.Back), { Position = UDim2.new(0.5, 0, 0, 90) }):Play()
	task.delay(if mine then 6 else 3.5, function()
		if bannerToken == token then
			local t = TweenService:Create(banner, TweenInfo.new(0.4), { Position = UDim2.new(0.5, 0, 0, -160) })
			t:Play()
			t.Completed:Once(function()
				if bannerToken == token then
					banner.Visible = false
				end
			end)
		end
	end)
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

function TransitController:Init()
	gui = UIUtil.screenGui("TransitGui", 40)
	flash = UIUtil.new("Frame", { Name = "Flash", BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = gui }) :: Frame
	loading = UIUtil.new("Frame", { Name = "Loading", BackgroundColor3 = Color3.fromRGB(6, 8, 12), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 4, Parent = gui }) :: Frame
	loadingName = UIUtil.label({ Name = "Name", Text = "", Font = Enum.Font.GothamBlack, TextSize = 56, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.new(0.9, 0, 0, 70), ZIndex = 4, Parent = loading })
	loadingTag = UIUtil.label({ Name = "Tag", Text = "", Font = Enum.Font.GothamMedium, TextSize = 26, TextColor3 = Color3.fromRGB(215, 225, 235), TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.9, 0, 0, 36), ZIndex = 4, Parent = loading })
	loadingTip = UIUtil.label({ Name = "Tip", Text = "", Font = Enum.Font.GothamMedium, TextSize = 20, TextColor3 = Color3.fromRGB(150, 165, 180), TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Center, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -50), Size = UDim2.new(0.8, 0, 0, 50), ZIndex = 4, Parent = loading })

	banner = UIUtil.new("Frame", { Name = "Banner", BackgroundColor3 = Color3.fromRGB(10, 14, 22), BackgroundTransparency = 0.1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -160), Size = UDim2.fromOffset(520, 130), Visible = false, ZIndex = 6, Parent = gui }) :: Frame
	UIUtil.corner(banner, 14)
	UIUtil.new("UIStroke", { Color = Color3.fromRGB(255, 215, 90), Thickness = 2, Parent = banner })
	bannerTitle = UIUtil.label({ Name = "Title", Text = "BIOME UNLOCKED", Font = Enum.Font.GothamBlack, TextSize = 24, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 0, 30), ZIndex = 6, Parent = banner })
	bannerName = UIUtil.label({ Name = "BiomeName", Text = "", Font = Enum.Font.GothamBlack, TextSize = 40, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 42), Size = UDim2.new(1, 0, 0, 48), ZIndex = 6, Parent = banner })
	bannerSub = UIUtil.label({ Name = "Sub", Text = "", Font = Enum.Font.GothamMedium, TextSize = 18, TextColor3 = Color3.fromRGB(200, 210, 220), TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(0, 94), Size = UDim2.new(1, 0, 0, 24), ZIndex = 6, Parent = banner })
end

function TransitController:Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	;(remotes:WaitForChild(RemoteNames.Events.TransitSequence) :: RemoteEvent).OnClientEvent:Connect(showLoading)
	;(remotes:WaitForChild(RemoteNames.Events.TransitDone) :: RemoteEvent).OnClientEvent:Connect(hideLoading)
	;(remotes:WaitForChild(RemoteNames.Events.BiomeUnlocked) :: RemoteEvent).OnClientEvent:Connect(showBanner)

	DataController.Changed:Connect(refreshAll)
	CollectionService:GetInstanceAddedSignal("TransitGate"):Connect(function(model)
		task.defer(refreshGate, model)
		model.DescendantAdded:Connect(function()
			task.defer(refreshGate, model) -- streamed in piece by piece
		end)
	end)
	for _, model in CollectionService:GetTagged("TransitGate") do
		task.defer(refreshGate, model)
		model.DescendantAdded:Connect(function()
			task.defer(refreshGate, model)
		end)
	end
	refreshAll()
end

return TransitController
