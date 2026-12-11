--!strict
-- In-battle client: you drive your creature (WASD / thumbstick), over-the-shoulder camera,
-- Q/E/R/F abilities + Space dodge (and tappable HUD buttons for mobile), HP bars, timer.
-- Every action is a REQUEST; the server decides if it happens.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Config"):WaitForChild("Balance"))
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))
local ToastController = require(script.Parent:WaitForChild("ToastController"))

local BattleController = {}

local localPlayer = Players.LocalPlayer
local state: any = nil -- latest BattleState from the server
local phase = "None"
local renderConn: RBXScriptConnection? = nil
local savedZoom: { Min: number, Max: number }? = nil
local currentKind = "Arena" -- "Arena" | "Wild" (wild: WildController owns camera + movement)

-- In the wild, keys only work while you're controlling your creature (otherwise it's on autopilot).
local function wildAutopilot(): boolean
	return currentKind == "Wild" and localPlayer:GetAttribute("ControllingCreature") ~= true
end

local remotes: Folder
local useAbilityRemote: RemoteFunction
local dodgeRemote: RemoteFunction

-- HUD refs
local hud: ScreenGui
local youName: TextLabel
local youFill: Frame
local youHP: TextLabel
local youStatus: TextLabel
local oppName: TextLabel
local oppFill: Frame
local oppHP: TextLabel
local oppStatus: TextLabel
local timerLabel: TextLabel
local bigText: TextLabel
local buttonRow: Frame
local buttons: { [string]: { Frame: TextButton, Shade: Frame, Time: TextLabel, Cooldown: number, ReadyAt: number } } = {}
local warningFrame: Frame
local warningBar: Frame
local warningUntil = 0
local warningLength = 0
local pending: { [string]: boolean } = {}

------------------------------------------------------------------------
-- HUD
------------------------------------------------------------------------

local function hpPanel(parent: Instance, xScale: number, anchorX: number, align: Enum.TextXAlignment, color: Color3): (TextLabel, Frame, TextLabel, TextLabel)
	local panel = UIUtil.new("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(anchorX, 0),
		Position = UDim2.new(xScale, 0, 0, 0),
		Size = UDim2.fromOffset(300, 70),
		Parent = parent,
	})
	local name = UIUtil.label({
		Text = "",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 18,
		TextXAlignment = align,
		TextStrokeTransparency = 0.5,
		Size = UDim2.new(1, 0, 0, 22),
		Parent = panel,
	})
	local back = UIUtil.new("Frame", {
		BackgroundColor3 = Color3.fromRGB(25, 27, 32),
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 0, 20),
		Parent = panel,
	})
	UIUtil.corner(back, 5)
	local fill = UIUtil.new("Frame", {
		BackgroundColor3 = color,
		AnchorPoint = Vector2.new(anchorX, 0),
		Position = UDim2.fromScale(anchorX, 0),
		Size = UDim2.fromScale(1, 1),
		Parent = back,
	})
	UIUtil.corner(fill, 5)
	local hp = UIUtil.label({
		Text = "",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.4,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = back,
	})
	local status = UIUtil.label({
		Text = "",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 16,
		TextXAlignment = align,
		TextStrokeTransparency = 0.4,
		Position = UDim2.fromOffset(0, 46),
		Size = UDim2.new(1, 0, 0, 20),
		Parent = panel,
	})
	return name, fill, hp, status
end

local function buildHud()
	hud = UIUtil.screenGui("BattleHUD", 15)
	hud.Enabled = false
	local top = UIUtil.new("Frame", {
		Name = "Top",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 16),
		Size = UDim2.fromOffset(820, 74),
		Parent = hud,
	})
	youName, youFill, youHP, youStatus = hpPanel(top, 0, 0, Enum.TextXAlignment.Left, Color3.fromRGB(80, 200, 255))
	oppName, oppFill, oppHP, oppStatus = hpPanel(top, 1, 1, Enum.TextXAlignment.Right, Color3.fromRGB(255, 90, 90))
	timerLabel = UIUtil.label({
		Name = "Timer",
		Text = "1:30",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 38,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.4,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(160, 44),
		Parent = top,
	})
	bigText = UIUtil.label({
		Name = "BigText",
		Text = "",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 110,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.2,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(600, 140),
		Parent = hud,
	})
	buttonRow = UIUtil.new("Frame", {
		Name = "Buttons",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -20),
		Size = UDim2.fromOffset(600, 92),
		Parent = hud,
	})
	UIUtil.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = buttonRow,
	})
	-- Echo Sense: shows the enemy's wind-up so you can time a perfect dodge.
	warningFrame = UIUtil.new("Frame", {
		Name = "WindupWarning",
		Visible = false,
		BackgroundColor3 = Color3.fromRGB(25, 27, 32),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -128),
		Size = UDim2.fromOffset(260, 30),
		Parent = hud,
	})
	UIUtil.corner(warningFrame, 6)
	UIUtil.new("UIStroke", { Color = Color3.fromRGB(170, 110, 255), Thickness = 2, Parent = warningFrame })
	warningBar = UIUtil.new("Frame", {
		Name = "Bar",
		BackgroundColor3 = Color3.fromRGB(170, 110, 255),
		Size = UDim2.fromScale(1, 1),
		Parent = warningFrame,
	})
	UIUtil.corner(warningBar, 6)
	UIUtil.label({
		Name = "Text",
		Text = "ECHO: DODGE WHEN THE BAR EMPTIES",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Parent = warningFrame,
	})
end

local function makeButton(id: string, keyText: string, name: string, cooldown: number, order: number, onPress: () -> ())
	local button = UIUtil.new("TextButton", {
		Name = id,
		Text = "",
		AutoButtonColor = true,
		BackgroundColor3 = UIUtil.Colors.Card,
		Size = UDim2.fromOffset(92, 92),
		LayoutOrder = order,
		Parent = buttonRow,
	})
	UIUtil.corner(button, 12)
	UIUtil.new("UIStroke", { Color = UIUtil.Colors.Subtle, Thickness = 1.5, Parent = button })
	UIUtil.label({
		Name = "Key",
		Text = keyText,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 15,
		TextColor3 = UIUtil.Colors.Accent,
		Position = UDim2.fromOffset(8, 4),
		Size = UDim2.new(1, -16, 0, 18),
		Parent = button,
	})
	UIUtil.label({
		Name = "AbilityName",
		Text = name,
		Font = Enum.Font.BuilderSansBold,
		TextSize = 17,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(4, 26),
		Size = UDim2.new(1, -8, 0, 44),
		Parent = button,
	})
	local shade = UIUtil.new("Frame", {
		Name = "CooldownShade",
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0),
		ZIndex = 3,
		Parent = button,
	})
	UIUtil.corner(shade, 12)
	local time = UIUtil.label({
		Name = "CooldownTime",
		Text = "",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 28,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextStrokeTransparency = 0.3,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 4,
		Parent = button,
	})
	button.Activated:Connect(onPress)
	buttons[id] = { Frame = button, Shade = shade, Time = time, Cooldown = cooldown, ReadyAt = 0 }
end

local function flashBig(text: string, color: Color3)
	bigText.Text = text
	bigText.TextColor3 = color
	bigText.TextTransparency = 0
	bigText.TextStrokeTransparency = 0.2
end

------------------------------------------------------------------------
-- Actions
------------------------------------------------------------------------

local function myCreature(): (Model?, Humanoid?, BasePart?)
	local model = state and state.You and state.You.Model
	if typeof(model) ~= "Instance" or not model.Parent then
		return nil, nil, nil
	end
	return model, model:FindFirstChildOfClass("Humanoid"), model:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function cameraAxes(): (Vector3, Vector3)
	local look = workspace.CurrentCamera.CFrame.LookVector
	look = Vector3.new(look.X, 0, look.Z)
	if look.Magnitude < 0.01 then
		look = Vector3.new(0, 0, -1)
	end
	look = look.Unit
	return look, Vector3.new(-look.Z, 0, look.X)
end

-- World-space movement wish (camera-relative). Roblox's built-in controls still write the
-- player's input into their (frozen) character's MoveDirection - that covers keyboard,
-- gamepad and the mobile thumbstick. WASD via UserInputService is a fallback.
local function moveDirection(): Vector3
	local character = localPlayer.Character
	local charHumanoid = character and character:FindFirstChildOfClass("Humanoid")
	if charHumanoid then
		local md = charHumanoid.MoveDirection
		md = Vector3.new(md.X, 0, md.Z)
		if md.Magnitude > 0.05 then
			return md
		end
	end
	if UserInputService:GetFocusedTextBox() then
		return Vector3.zero
	end
	local x, z = 0, 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
		z -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
		z += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) or UserInputService:IsKeyDown(Enum.KeyCode.Left) then
		x -= 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) or UserInputService:IsKeyDown(Enum.KeyCode.Right) then
		x += 1
	end
	if x == 0 and z == 0 then
		return Vector3.zero
	end
	local look, right = cameraAxes()
	return (right * x + look * -z).Unit
end

-- Physics burst on our own (client-owned) creature. The server already approved it.
local function burst(root: BasePart, velocity: Vector3, duration: number)
	local attachment = Instance.new("Attachment")
	attachment.Name = "BurstAttachment"
	attachment.Parent = root
	local lv = Instance.new("LinearVelocity")
	lv.Name = "Burst"
	lv.Attachment0 = attachment
	lv.MaxForce = 1e7
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VectorVelocity = velocity
	lv.Parent = root
	task.delay(duration, function()
		lv:Destroy()
		attachment:Destroy()
	end)
end

local function useAbility(slot: number)
	local id = "Ability" .. slot
	if phase ~= "Fight" or pending[id] then
		return
	end
	local info
	for _, a in state.Abilities do
		if a.Slot == slot then
			info = a
		end
	end
	if not info then
		return
	end
	local b = buttons[id]
	if b and workspace:GetServerTimeNow() < b.ReadyAt then
		return -- still on cooldown (server would refuse anyway)
	end
	pending[id] = true
	local ok, message, readyAt = useAbilityRemote:InvokeServer(slot)
	pending[id] = false
	if b and type(readyAt) == "number" then
		b.ReadyAt = readyAt
	end
	if ok and info.AbilityId == "Dash" then
		local _, humanoid, root = myCreature()
		if humanoid and root then
			local dir = humanoid.MoveDirection
			dir = Vector3.new(dir.X, 0, dir.Z)
			if dir.Magnitude < 0.1 then
				dir = root.CFrame.LookVector
				dir = Vector3.new(dir.X, 0, dir.Z)
			end
			local duration = info.Duration or 0.2
			burst(root, dir.Unit * ((info.Distance or 20) / duration), duration)
		end
	elseif not ok and type(message) == "string" then
		ToastController:Show(message, "error")
	end
end

local function dodge()
	if phase ~= "Fight" or pending.Dodge then
		return
	end
	local b = buttons.Dodge
	if b and workspace:GetServerTimeNow() < b.ReadyAt then
		return
	end
	pending.Dodge = true
	local ok, message, readyAt = dodgeRemote:InvokeServer()
	pending.Dodge = false
	if b and type(readyAt) == "number" then
		b.ReadyAt = readyAt
	end
	if ok then
		local _, _, root = myCreature()
		if root then
			local d = state.Dodge
			local _, right = cameraAxes()
			local side = if moveDirection():Dot(right) < -0.1 then -right else right
			burst(root, side * (d.Distance / d.Duration) + Vector3.new(0, d.HopVelocity, 0), d.Duration)
		end
	elseif type(message) == "string" then
		ToastController:Show(message, "error")
	end
end

------------------------------------------------------------------------
-- Enter / exit
------------------------------------------------------------------------

local function formatTime(seconds: number): string
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function onRender()
	local model, humanoid, root = myCreature()
	local camera = workspace.CurrentCamera
	if currentKind ~= "Wild" and humanoid and camera.CameraSubject ~= humanoid then
		camera.CameraSubject = humanoid -- (re)lock the camera behind our creature
	end

	-- Drive our creature (camera-relative). Only works while the server lets us own it.
	-- (In the wild, WildController drives it while you're in control.)
	if currentKind ~= "Wild" and humanoid and root and phase == "Fight" then
		humanoid:Move(moveDirection(), false)
	end

	-- HP bars + statuses
	local oppModel = state.Opponent and state.Opponent.Model
	local oppHum = typeof(oppModel) == "Instance" and oppModel:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local r = math.clamp(humanoid.Health / math.max(humanoid.MaxHealth, 1), 0, 1)
		youFill.Size = UDim2.fromScale(r, 1)
		youHP.Text = string.format("%d / %d", math.ceil(humanoid.Health), humanoid.MaxHealth)
	end
	if oppHum then
		local r = math.clamp(oppHum.Health / math.max(oppHum.MaxHealth, 1), 0, 1)
		oppFill.Size = UDim2.fromScale(r, 1)
		oppHP.Text = string.format("%d / %d", math.ceil(oppHum.Health), oppHum.MaxHealth)
	end
	local function statusOf(m: any, isOpponent: boolean): (string, Color3)
		if typeof(m) ~= "Instance" then
			return "", UIUtil.Colors.Text
		end
		if m:GetAttribute("RendPrimed") then
			return if isOpponent then "REND LOADED - DODGE IT!" else "REND READY", Color3.fromRGB(255, 110, 60)
		end
		local status = m:GetAttribute("StatusText")
		if type(status) == "string" and status ~= "" then
			return status, Color3.fromRGB(140, 210, 255)
		end
		return "", UIUtil.Colors.Text
	end
	youStatus.Text, youStatus.TextColor3 = statusOf(model, false)
	oppStatus.Text, oppStatus.TextColor3 = statusOf(oppModel, true)

	-- Timer / countdown
	local serverNow = workspace:GetServerTimeNow()
	if phase == "Countdown" and state.CountdownEndsAt then
		local left = state.CountdownEndsAt - serverNow
		bigText.Text = tostring(math.max(1, math.ceil(left)))
		timerLabel.Text = formatTime(Balance.Battle.MatchSeconds)
	elseif phase == "Fight" and state.EndsAt then
		timerLabel.Text = formatTime(state.EndsAt - serverNow)
		timerLabel.TextColor3 = if state.EndsAt - serverNow <= 10 then UIUtil.Colors.Bad else UIUtil.Colors.Text
	end

	-- Echo Sense wind-up warning
	if warningUntil > 0 then
		local left = warningUntil - os.clock()
		if left <= -0.15 then
			warningUntil = 0
			warningFrame.Visible = false
		else
			warningBar.Size = UDim2.fromScale(math.clamp(left / math.max(warningLength, 0.01), 0, 1), 1)
			warningBar.BackgroundColor3 = if left <= Balance.Dodge.PerfectWindow then Color3.fromRGB(95, 255, 140) else Color3.fromRGB(170, 110, 255)
		end
	end

	-- Cooldown sweeps (server writes the exact ready time onto our creature)
	for id, b in buttons do
		local attr = model and model:GetAttribute("ReadyAt_" .. id)
		if type(attr) == "number" then
			b.ReadyAt = attr
		end
	end
	for _, b in buttons do
		local left = b.ReadyAt - serverNow
		local nameLabel = b.Frame:FindFirstChild("AbilityName") :: TextLabel?
		if left > 0 then
			b.Shade.Size = UDim2.fromScale(1, math.clamp(left / math.max(b.Cooldown, 0.01), 0, 1))
			b.Time.Text = string.format("%.1f", left)
			if nameLabel then
				nameLabel.TextTransparency = 0.8
			end
		else
			b.Shade.Size = UDim2.fromScale(1, 0)
			b.Time.Text = ""
			if nameLabel then
				nameLabel.TextTransparency = 0
			end
		end
	end
end

local function bindInputs()
	local priority = Enum.ContextActionPriority.High.Value + 10
	for _, a in state.Abilities do
		local keyCode = (Enum.KeyCode :: any)[a.Key]
		local gamepad = ({ Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonR1, Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonL2 })[a.Slot]
		ContextActionService:BindActionAtPriority("GeneLabAbility" .. a.Slot, function(_, inputState)
			if wildAutopilot() then
				return Enum.ContextActionResult.Pass
			end
			if inputState == Enum.UserInputState.Begin then
				task.spawn(useAbility, a.Slot)
			end
			return Enum.ContextActionResult.Sink
		end, false, priority, keyCode, gamepad)
	end
	ContextActionService:BindActionAtPriority("GeneLabDodge", function(_, inputState)
		if wildAutopilot() then
			return Enum.ContextActionResult.Pass -- Space jumps normally while you walk yourself
		end
		if inputState == Enum.UserInputState.Begin then
			task.spawn(dodge)
		end
		return Enum.ContextActionResult.Sink -- Space dodges instead of jumping
	end, false, priority, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
end

local function unbindInputs()
	for i = 1, #Balance.Controls.AbilityKeys + 1 do
		ContextActionService:UnbindAction("GeneLabAbility" .. i)
	end
	ContextActionService:UnbindAction("GeneLabDodge")
end

local function enter()
	-- HUD
	for _, child in buttonRow:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	table.clear(buttons)
	for _, a in state.Abilities do
		makeButton("Ability" .. a.Slot, a.Key, a.Name, a.Cooldown, a.Slot, function()
			task.spawn(useAbility, a.Slot)
		end)
		if a.IsSecret then
			local b = buttons["Ability" .. a.Slot].Frame
			b.BackgroundColor3 = Color3.fromRGB(60, 40, 90)
			local stroke = b:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = Color3.fromRGB(200, 140, 255)
				stroke.Thickness = 2.5
			end
		end
	end
	makeButton("Dodge", "SPACE", "Dodge", state.Dodge.Cooldown, 99, function()
		task.spawn(dodge)
	end)
	youName.Text = "YOU  ·  " .. tostring(state.You.Name)
	oppName.Text = tostring(state.Opponent.OwnerName) .. "  ·  " .. tostring(state.Opponent.Name)
	timerLabel.TextColor3 = UIUtil.Colors.Text
	hud.Enabled = true
	local labHud = localPlayer.PlayerGui:FindFirstChild("LabHud") :: ScreenGui?
	if labHud then
		labHud.Enabled = false -- the battle HUD uses that corner
	end

	currentKind = if state.Kind == "Wild" then "Wild" else "Arena"
	if currentKind == "Wild" then
		timerLabel.Text = "WILD"
		bindInputs()
		if renderConn then
			renderConn:Disconnect()
		end
		renderConn = RunService.RenderStepped:Connect(onRender)
		return
	end

	-- Camera: over-the-shoulder behind our creature
	savedZoom = { Min = localPlayer.CameraMinZoomDistance, Max = localPlayer.CameraMaxZoomDistance }
	localPlayer.CameraMinZoomDistance = Balance.Battle.CameraMinZoom
	localPlayer.CameraMaxZoomDistance = Balance.Battle.CameraMaxZoom
	local model, humanoid = myCreature()
	if humanoid then
		humanoid.CameraOffset = Balance.Battle.CameraOffset
		workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		workspace.CurrentCamera.CameraSubject = humanoid
	end
	-- Our own name tag would sit in the middle of the screen; the HUD shows our HP instead.
	local tag = model and model:FindFirstChild("NameTag", true) :: BillboardGui?
	if tag then
		tag.Enabled = false
	end

	bindInputs()
	if renderConn then
		renderConn:Disconnect()
	end
	renderConn = RunService.RenderStepped:Connect(onRender)
end

local function exit()
	unbindInputs()
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
	hud.Enabled = false
	bigText.Text = ""
	local labHud = localPlayer.PlayerGui:FindFirstChild("LabHud") :: ScreenGui?
	if labHud then
		labHud.Enabled = true
	end
	if savedZoom then
		localPlayer.CameraMaxZoomDistance = savedZoom.Max
		localPlayer.CameraMinZoomDistance = savedZoom.Min
		savedZoom = nil
	end
	if currentKind == "Wild" then
		currentKind = "Arena"
		state = nil
		return -- WildController keeps managing the camera in the wild
	end
	local model, humanoid = myCreature()
	if humanoid then
		humanoid.CameraOffset = Vector3.zero
	end
	local tag = model and model:FindFirstChild("NameTag", true) :: BillboardGui?
	if tag then
		tag.Enabled = true
	end
	local character = localPlayer.Character
	local charHumanoid = character and character:FindFirstChildOfClass("Humanoid")
	if charHumanoid then
		workspace.CurrentCamera.CameraSubject = charHumanoid
	end
	state = nil
end

------------------------------------------------------------------------

function BattleController:Init()
	remotes = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	useAbilityRemote = remotes:WaitForChild(RemoteNames.Functions.UseAbility) :: RemoteFunction
	dodgeRemote = remotes:WaitForChild(RemoteNames.Functions.Dodge) :: RemoteFunction
	buildHud()
end

function BattleController:Start()
	local stateRemote = remotes:WaitForChild(RemoteNames.Events.BattleState) :: RemoteEvent
	stateRemote.OnClientEvent:Connect(function(newState: any)
		if type(newState) ~= "table" then
			return
		end
		local newPhase = newState.Phase
		if newPhase == "None" then
			phase = "None"
			if state then
				exit()
			end
			return
		end
		local wasActive = state ~= nil
		state = newState
		phase = newPhase
		if not wasActive then
			enter()
		end
		if newPhase == "Countdown" then
			flashBig("3", Color3.new(1, 1, 1))
		elseif newPhase == "Fight" then
			flashBig("FIGHT!", Color3.fromRGB(255, 200, 60))
			TweenService:Create(bigText, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.4), {
				TextTransparency = 1,
				TextStrokeTransparency = 1,
			}):Play()
		end
	end)

	-- Echo Sense: warn about enemy wind-ups.
	local attackRemote = remotes:WaitForChild(RemoteNames.Events.CreatureAttack) :: RemoteEvent
	attackRemote.OnClientEvent:Connect(function(model: any, windup: any)
		if state and state.You and state.You.WindupWarning and state.Opponent and model == state.Opponent.Model and type(windup) == "number" then
			warningLength = windup
			warningUntil = os.clock() + windup
			warningFrame.Visible = true
		end
	end)

	-- Fight over: stop driving the creature and hide the HUD (results screen takes over).
	local resultRemote = remotes:WaitForChild(RemoteNames.Events.BattleResult) :: RemoteEvent
	resultRemote.OnClientEvent:Connect(function()
		phase = "Results"
		if hud then
			hud.Enabled = false
		end
		local _, humanoid = myCreature()
		if humanoid then
			humanoid:Move(Vector3.zero, false)
		end
	end)
end

function BattleController:GetPhase(): string
	return phase
end

return BattleController
