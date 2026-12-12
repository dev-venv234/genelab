--!strict
-- Arena spectating UI (Arena Expansion, stage 2). The server owns every rule; this is just the screen:
--  * walk up to a Spectate terminal -> list of live fights -> "Sit in the stands" or "Watch on screen"
--  * the spectator bar: camera views (remote only), reaction buttons, and a Leave button
--  * reaction bubbles floating above the stands
local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local RemoteNames = require(Shared.RemoteNames)
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local DataController = require(script.Parent:WaitForChild("DataController"))

local SpectateController = {}
local localPlayer = Players.LocalPlayer
local S = Balance.Arena.Spectate

local listFn: RemoteFunction, joinFn: RemoteFunction, leaveFn: RemoteFunction, emoteFn: RemoteFunction
local gui: ScreenGui
local panel: Frame
local listHolder: ScrollingFrame
local status: TextLabel
local bar: Frame
local barTitle: TextLabel
local camButtons: Frame
local emoteButtons: { [string]: TextButton } = {}
local emoteRow: Frame

local panelOpen = false
local matches: { any } = {}
local camMode = "Overview" -- "Overview" | "A" | "B"
local cameraOwned = false -- we've taken the camera (remote watching only)
local missingTicks = 0
local emoteReadyAt = 0

local function setStatus(text: string, good: boolean?)
	status.Text = text
	status.TextColor3 = if good then Color3.fromRGB(150, 255, 170) else Color3.fromRGB(255, 190, 120)
end

------------------------------------------------------------------------
-- Camera (remote watching only; in the stands you use your normal camera)
------------------------------------------------------------------------

local function matchById(id: number): any?
	for _, m in matches do
		if m.Id == id then
			return m
		end
	end
	return nil
end

local function stopCamera()
	cameraOwned = false
	local cam = workspace.CurrentCamera
	local humanoid = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
	cam.CameraType = Enum.CameraType.Custom
	if humanoid then
		cam.CameraSubject = humanoid
	end
end

local function rootOfModel(model: any): BasePart?
	if typeof(model) ~= "Instance" then
		return nil
	end
	return (model :: Model):FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- The SERVER says whether you are watching by camera and which fight (player attributes).
local function remoteWatchId(): number?
	if localPlayer:GetAttribute("SpectateMode") ~= "Remote" then
		return nil
	end
	local id = localPlayer:GetAttribute("Spectating")
	return if type(id) == "number" then id else nil
end

local function updateCamera()
	local id = remoteWatchId()
	if not id then
		if cameraOwned then
			stopCamera()
		end
		return
	end
	local m = matchById(id)
	if not m then
		return
	end
	local cam = workspace.CurrentCamera
	if not cameraOwned then
		cameraOwned = true
		camMode = "Overview"
	end
	cam.CameraType = Enum.CameraType.Scriptable
	local origin: Vector3 = m.Origin
	local goal: CFrame
	local fighter = if camMode == "A" then m.Fighters[1] elseif camMode == "B" then m.Fighters[2] else nil
	local root = if fighter then rootOfModel(fighter.Model) else nil
	if root then
		local back = -root.CFrame.LookVector * S.FollowBack
		local eye = root.Position + back + Vector3.new(0, S.FollowHeight, 0)
		goal = CFrame.lookAt(eye, root.Position + Vector3.new(0, 3, 0))
	else
		local eye = origin + Vector3.new(S.CameraBack, S.CameraHeight, 0)
		goal = CFrame.lookAt(eye, origin + Vector3.new(0, 2, 0))
	end
	cam.CFrame = cam.CFrame:Lerp(goal, 0.12)
end

------------------------------------------------------------------------
-- Terminal panel
------------------------------------------------------------------------

local function clearList()
	for _, c in listHolder:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function join(id: number, mode: string)
	local ok, success, msg = pcall(function()
		return joinFn:InvokeServer(id, mode)
	end)
	if not ok then
		setStatus("Couldn't reach the arena. Try again.")
		return
	end
	if success then
		panel.Visible = false
		panelOpen = false
		camMode = "Overview"
		missingTicks = 0
		barTitle.Text = msg
	else
		setStatus(tostring(msg))
	end
end

local function render()
	clearList()
	if #matches == 0 then
		setStatus("No fights right now. Queue at a Battle Terminal to start one!", true)
		return
	end
	setStatus("Pick a fight to watch.", true)
	for i, m in matches do
		local a, b = m.Fighters[1], m.Fighters[2]
		local card = UIUtil.new("Frame", { Name = "Match" .. m.Id, BackgroundColor3 = Color3.fromRGB(26, 32, 44), Size = UDim2.new(1, -8, 0, 96), LayoutOrder = i, Parent = listHolder }) :: Frame
		UIUtil.corner(card, 10)
		UIUtil.label({ Text = string.format("%s  vs  %s", a.Name, b.Name), Font = Enum.Font.GothamBlack, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 26), Parent = card })
		local hpA = math.floor(100 * a.Hp / math.max(1, a.MaxHp))
		local hpB = math.floor(100 * b.Hp / math.max(1, b.MaxHp))
		UIUtil.label({ Text = string.format("%s (Tier %d, %d%% HP)   -   %s (Tier %d, %d%% HP)", a.CreatureName, a.Tier, hpA, b.CreatureName, b.Tier, hpB), Font = Enum.Font.BuilderSans, TextSize = 14, TextColor3 = Color3.fromRGB(190, 205, 225), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(12, 32), Size = UDim2.new(1, -24, 0, 18), Parent = card })
		local phaseText = if m.Phase == "Countdown" then "STARTING" elseif m.Phase == "Fight" then "LIVE" else "FINISHED"
		UIUtil.label({ Text = phaseText .. (if m.InStadium then "  ·  main stadium" else "  ·  overflow arena"), Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = if m.Phase == "Fight" then Color3.fromRGB(255, 120, 110) else Color3.fromRGB(255, 220, 120), TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(12, 52), Size = UDim2.new(0.4, 0, 0, 18), Parent = card })
		if m.InStadium then
			local stands = UIUtil.new("TextButton", { Text = "SIT IN THE STANDS", Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = Color3.fromRGB(40, 140, 90), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -150, 1, -8), Size = UDim2.fromOffset(150, 28), Parent = card }) :: TextButton
			UIUtil.corner(stands, 6)
			stands.Activated:Connect(function()
				join(m.Id, "Stands")
			end)
		end
		local watch = UIUtil.new("TextButton", { Text = "WATCH ON SCREEN", Font = Enum.Font.GothamBlack, TextSize = 14, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = Color3.fromRGB(50, 110, 200), AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -8, 1, -8), Size = UDim2.fromOffset(136, 28), Parent = card }) :: TextButton
		UIUtil.corner(watch, 6)
		watch.Activated:Connect(function()
			join(m.Id, "Remote")
		end)
	end
end

local function refresh()
	local ok, success, list = pcall(function()
		return listFn:InvokeServer()
	end)
	if ok and success and type(list) == "table" then
		matches = list
	end
end

local function openPanel()
	if localPlayer:GetAttribute("SpectateMode") ~= nil then
		return
	end
	panelOpen = true
	panel.Visible = true
	UIUtil.announcePanelOpened("Spectate")
	task.spawn(function()
		while panelOpen do
			refresh()
			if panelOpen then
				render()
			end
			task.wait(2)
		end
	end)
end

local function closePanel()
	panelOpen = false
	panel.Visible = false
end

------------------------------------------------------------------------
-- Reactions
------------------------------------------------------------------------

local function showEmote(name: string, id: string, pos: Vector3)
	local def = (S.Emotes :: any)[id]
	if not def then
		for _, e in Balance.Predictions.Shop.StandEmotes do
			if e.Id == id then
				def = e
			end
		end
	end
	if not def then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "EmoteAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = pos
	anchor.Parent = workspace
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(190, 64)
	board.AlwaysOnTop = true
	board.MaxDistance = 260
	board.Adornee = anchor
	board.Parent = anchor
	local text = UIUtil.label({ Text = def.Text, Font = Enum.Font.GothamBlack, TextSize = 34, TextColor3 = def.Color, TextStrokeTransparency = 0.2, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0.62, 0), Parent = board })
	UIUtil.label({ Text = name, Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = Color3.new(1, 1, 1), TextStrokeTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Center, Position = UDim2.fromScale(0, 0.62), Size = UDim2.new(1, 0, 0.38, 0), Parent = board })
	TweenService:Create(anchor, TweenInfo.new(S.EmoteSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = pos + Vector3.new(0, 7, 0) }):Play()
	TweenService:Create(text, TweenInfo.new(S.EmoteSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1 }):Play()
	Debris:AddItem(anchor, S.EmoteSeconds + 0.2)
end

local function sendEmote(id: string)
	if os.clock() < emoteReadyAt then
		return
	end
	emoteReadyAt = os.clock() + S.EmoteCooldown
	task.spawn(function()
		pcall(function()
			emoteFn:InvokeServer(id)
		end)
	end)
end

------------------------------------------------------------------------
-- UI
------------------------------------------------------------------------

local function buildUi()
	gui = UIUtil.screenGui("SpectateGui", 22)
	panel = UIUtil.new("Frame", { Name = "Panel", BackgroundColor3 = Color3.fromRGB(14, 18, 26), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0, 560, 0, 440), Visible = false, Parent = gui }) :: Frame
	UIUtil.corner(panel, 14)
	UIUtil.new("UIStroke", { Color = Color3.fromRGB(70, 220, 255), Thickness = 2, Parent = panel })
	UIUtil.label({ Text = "ARENA SCREENS", Font = Enum.Font.GothamBlack, TextSize = 28, TextColor3 = Color3.fromRGB(70, 220, 255), Position = UDim2.fromOffset(18, 10), Size = UDim2.new(1, -90, 0, 36), TextXAlignment = Enum.TextXAlignment.Left, Parent = panel })
	status = UIUtil.label({ Text = "", Font = Enum.Font.GothamMedium, TextSize = 16, Position = UDim2.fromOffset(18, 48), Size = UDim2.new(1, -36, 0, 22), TextXAlignment = Enum.TextXAlignment.Left, Parent = panel })
	local close = UIUtil.new("TextButton", { Text = "X", Font = Enum.Font.GothamBlack, TextSize = 20, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = Color3.fromRGB(170, 50, 60), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 12), Size = UDim2.fromOffset(40, 36), Parent = panel }) :: TextButton
	UIUtil.corner(close, 8)
	close.Activated:Connect(closePanel)
	listHolder = UIUtil.new("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(14, 82), Size = UDim2.new(1, -28, 1, -96), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, Parent = panel }) :: ScrollingFrame
	UIUtil.new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = listHolder })

	-- the spectator bar
	bar = UIUtil.new("Frame", { Name = "Bar", BackgroundColor3 = Color3.fromRGB(14, 18, 26), BackgroundTransparency = 0.15, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.fromOffset(640, 112), Visible = false, Parent = gui }) :: Frame
	UIUtil.corner(bar, 12)
	UIUtil.new("UIStroke", { Color = Color3.fromRGB(70, 220, 255), Thickness = 1.5, Parent = bar })
	barTitle = UIUtil.label({ Text = "", Font = Enum.Font.GothamBold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(14, 6), Size = UDim2.new(1, -120, 0, 22), Parent = bar })
	local leave = UIUtil.new("TextButton", { Text = "LEAVE", Font = Enum.Font.GothamBlack, TextSize = 15, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = Color3.fromRGB(170, 50, 60), AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 6), Size = UDim2.fromOffset(90, 28), Parent = bar }) :: TextButton
	UIUtil.corner(leave, 8)
	leave.Activated:Connect(function()
		stopCamera()
		task.spawn(function()
			pcall(function()
				leaveFn:InvokeServer()
			end)
		end)
	end)
	camButtons = UIUtil.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 34), Size = UDim2.new(1, -28, 0, 30), Parent = bar }) :: Frame
	UIUtil.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), Parent = camButtons })
	for _, def in { { "Overview", "OVERVIEW" }, { "A", "FIGHTER A" }, { "B", "FIGHTER B" } } do
		local b = UIUtil.new("TextButton", { Text = def[2], Font = Enum.Font.GothamBold, TextSize = 14, TextColor3 = Color3.new(1, 1, 1), BackgroundColor3 = Color3.fromRGB(50, 110, 200), Size = UDim2.fromOffset(120, 28), Parent = camButtons }) :: TextButton
		UIUtil.corner(b, 6)
		b.Activated:Connect(function()
			camMode = def[1]
		end)
	end
	local row = UIUtil.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 72), Size = UDim2.new(1, -28, 0, 32), Parent = bar }) :: Frame
	emoteRow = row
	UIUtil.new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), Parent = row })
	for _, id in S.EmoteOrder do
		local def = (S.Emotes :: any)[id]
		local b = UIUtil.new("TextButton", { Text = def.Text, Font = Enum.Font.GothamBlack, TextSize = 16, TextColor3 = Color3.fromRGB(20, 20, 24), BackgroundColor3 = def.Color, Size = UDim2.fromOffset(120, 30), Parent = row }) :: TextButton
		UIUtil.corner(b, 8)
		b.Activated:Connect(function()
			sendEmote(id)
		end)
		emoteButtons[id] = b
	end
end

local function syncShopEmotes()
	local d = DataController:Get()
	local owned = (d and d.Cosmetics and d.Cosmetics.Owned) or {}
	for _, e in Balance.Predictions.Shop.StandEmotes do
		if owned[e.Id] and not emoteButtons[e.Id] then
			local b = UIUtil.new("TextButton", { Text = e.Text, Font = Enum.Font.GothamBlack, TextSize = 16, TextColor3 = Color3.fromRGB(20, 20, 24), BackgroundColor3 = e.Color, Size = UDim2.fromOffset(96, 30), Parent = emoteRow }) :: TextButton
			UIUtil.corner(b, 8)
			b.Activated:Connect(function()
				sendEmote(e.Id)
			end)
			emoteButtons[e.Id] = b
		end
	end
end

function SpectateController:Init()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	listFn = remotes:WaitForChild(RemoteNames.Functions.SpectateList) :: RemoteFunction
	joinFn = remotes:WaitForChild(RemoteNames.Functions.SpectateJoin) :: RemoteFunction
	leaveFn = remotes:WaitForChild(RemoteNames.Functions.SpectateLeave) :: RemoteFunction
	emoteFn = remotes:WaitForChild(RemoteNames.Functions.SpectateEmote) :: RemoteFunction
	buildUi()
end

local function bindTerminal(base: Instance)
	local prompt = base:FindFirstChild("SpectatePrompt") :: ProximityPrompt?
	if prompt then
		prompt.Triggered:Connect(function(player)
			if player == localPlayer then
				openPanel()
			end
		end)
	end
end

function SpectateController:Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	;(remotes:WaitForChild(RemoteNames.Events.SpectatorEmote) :: RemoteEvent).OnClientEvent:Connect(showEmote)
	for _, t in CollectionService:GetTagged("SpectateTerminal") do
		bindTerminal(t)
	end
	CollectionService:GetInstanceAddedSignal("SpectateTerminal"):Connect(function(t)
		task.defer(bindTerminal, t)
	end)
	-- the bar follows the server's word about whether you're spectating
	local function sync()
		local mode = localPlayer:GetAttribute("SpectateMode")
		bar.Visible = mode ~= nil
		camButtons.Visible = mode == "Remote"
		if mode ~= "Remote" and cameraOwned then
			stopCamera()
		end
		if mode == "Stands" and barTitle.Text == "" then
			barTitle.Text = "In the stands"
		end
	end
	localPlayer:GetAttributeChangedSignal("SpectateMode"):Connect(sync)
	sync()
	DataController.Changed:Connect(syncShopEmotes)
	syncShopEmotes()
	RunService.Heartbeat:Connect(updateCamera)
	-- while watching by camera, keep the match list fresh and stop if the fight is gone
	task.spawn(function()
		while true do
			task.wait(1)
			if localPlayer:GetAttribute("SpectateMode") ~= nil then
				refresh()
				local id = localPlayer:GetAttribute("Spectating")
				if type(id) == "number" and not matchById(id) then
					missingTicks += 1
					if missingTicks >= 4 then
						stopCamera()
						pcall(function()
							leaveFn:InvokeServer()
						end)
					end
				else
					missingTicks = 0
				end
			end
		end
	end)
end

return SpectateController
