--!strict
-- World-side client stuff: station prompts open UIs, incubator progress bar + glass pulse,
-- floating damage numbers, hatch burst, hiding other players' creature prompts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Config"):WaitForChild("Balance"))
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local InventoryController = require(script.Parent:WaitForChild("InventoryController"))
local SpliceController = require(script.Parent:WaitForChild("SpliceController"))
local StorageController = require(script.Parent:WaitForChild("StorageController"))
local UpgradeController = require(script.Parent:WaitForChild("UpgradeController"))

local WorldController = {}
local localPlayer = Players.LocalPlayer

local effectsFolder: Folder

local function setupIncubator(incubator: Model)
	-- Only animate our own lab's incubator (other labs are far away and private).
	local station = incubator
	while station:GetAttribute("OwnerUserId") == nil and station.Parent and station.Parent ~= workspace do
		task.wait(0.2)
	end
	if station:GetAttribute("OwnerUserId") ~= localPlayer.UserId then
		return
	end
	local glass = incubator:WaitForChild("Glass") :: BasePart
	local gui = glass:WaitForChild("ProgressGui") :: BillboardGui
	local fill = gui:WaitForChild("BarBack"):WaitForChild("Fill") :: Frame
	local status = gui:WaitForChild("Status") :: TextLabel
	local baseColor = glass.Color
	local brightColor = Color3.fromRGB(170, 255, 190)
	local baseTransparency = glass.Transparency
	-- Phase 7: growing silhouette, mutation cracks + leak, bubbles
	local silhouette = incubator:FindFirstChild("Silhouette") :: BasePart?
	local silBase = if silhouette then silhouette.Size else Vector3.one
	local silCF = if silhouette then silhouette.CFrame else CFrame.new()
	local cracks = incubator:FindFirstChild("Cracks")
	local leak = incubator:FindFirstChild("Leak", true) :: ParticleEmitter?
	local bubbles = incubator:FindFirstChild("Bubbles", true) :: ParticleEmitter?
	local function setCracks(visible: boolean, flicker: number)
		if cracks then
			for _, c in cracks:GetChildren() do
				if c:IsA("BasePart") then
					c.Transparency = if visible then flicker else 1
				end
			end
		end
	end

	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		if not incubator.Parent then
			conn:Disconnect()
			return
		end
		if incubator:GetAttribute("Active") then
			local startedAt = (incubator:GetAttribute("StartedAt") :: number?) or 0
			local duration = (incubator:GetAttribute("Duration") :: number?) or 1
			local pct = math.clamp((workspace:GetServerTimeNow() - startedAt) / math.max(duration, 0.01), 0, 1)
			fill.Size = UDim2.fromScale(pct, 1)
			if incubator:GetAttribute("Mode") == "Recovery" then
				status.Text = string.format("%s recovering... %ds", tostring(incubator:GetAttribute("OwnerName")), math.max(0, math.ceil(duration - (workspace:GetServerTimeNow() - startedAt))))
			else
				status.Text = string.format("Growing %s's specimen... %d%%", tostring(incubator:GetAttribute("OwnerName")), math.floor(pct * 100))
			end
			local wave = (math.sin(os.clock() * Balance.UI.IncubatorPulseSpeed * math.pi) + 1) / 2
			glass.Color = baseColor:Lerp(brightColor, wave)
			glass.Transparency = baseTransparency - 0.25 * wave
			local growing = incubator:GetAttribute("Mode") ~= "Recovery"
			local grow = if growing then 0.25 + 0.75 * pct else 1
			if silhouette then
				silhouette.Transparency = 0.2
				silhouette.Size = silBase * grow
				silhouette.CFrame = silCF * CFrame.new(0, (silBase.Y * grow - silBase.Y) / 2, 0) * CFrame.Angles(0, os.clock() * 0.5, 0)
			end
			local unstable = incubator:GetAttribute("Unstable") == true
			setCracks(unstable, if math.random() < 0.1 then 0.6 else 0)
			if leak then
				leak.Enabled = unstable
			end
			if bubbles then
				bubbles.Enabled = true
			end
		else
			if silhouette then
				silhouette.Transparency = 1
			end
			setCracks(false, 1)
			if leak then
				leak.Enabled = false
			end
			if bubbles then
				bubbles.Enabled = false
			end
			fill.Size = UDim2.fromScale(0, 1)
			status.Text = "Idle"
			glass.Color = baseColor
			glass.Transparency = baseTransparency
		end
	end)
end

local function onCreaturePrompt(prompt: ProximityPrompt)
	local model = prompt:FindFirstAncestorOfClass("Model")
	if model and model:GetAttribute("OwnerUserId") ~= localPlayer.UserId then
		prompt.Enabled = false -- only the owner sees "Attack Dummy" (server checks too)
	end
end

-- How each kind of popup looks: text, color, size.
local POPUP_STYLES: { [string]: { Text: string?, Color: Color3, Size: number, Sign: string? } } = {
	hit = { Color = Color3.fromRGB(255, 220, 80), Size = 30 },
	rend = { Color = Color3.fromRGB(255, 90, 40), Size = 42 },
	ambush = { Color = Color3.fromRGB(255, 140, 30), Size = 44 },
	bleed = { Color = Color3.fromRGB(200, 30, 40), Size = 22 },
	poison = { Color = Color3.fromRGB(150, 230, 60), Size = 22 },
	reflect = { Color = Color3.fromRGB(235, 228, 205), Size = 24 },
	slam = { Color = Color3.fromRGB(220, 80, 110), Size = 38 },
	stomp = { Color = Color3.fromRGB(255, 170, 60), Size = 34 },
	nova = { Color = Color3.fromRGB(120, 255, 220), Size = 40 },
	shell = { Color = Color3.fromRGB(140, 210, 255), Size = 24 },
	heal = { Color = Color3.fromRGB(110, 255, 140), Size = 26, Sign = "+" },
	dodge = { Text = "DODGE", Color = Color3.fromRGB(80, 230, 255), Size = 30 },
	dodgerend = { Text = "REND DODGED!", Color = Color3.fromRGB(80, 255, 220), Size = 36 },
	perfect = { Text = "PERFECT DODGE!", Color = Color3.fromRGB(190, 140, 255), Size = 32 },
	miss = { Text = "MISS", Color = Color3.fromRGB(190, 190, 190), Size = 24 },
	blocked = { Text = "BLOCKED", Color = Color3.fromRGB(190, 205, 220), Size = 32 },
	flash = { Text = "FLASH!", Color = Color3.fromRGB(120, 240, 255), Size = 34 },
	blink = { Text = "BLINK", Color = Color3.fromRGB(210, 225, 255), Size = 30 },
	revealed = { Text = "REVEALED!", Color = Color3.fromRGB(190, 140, 255), Size = 32 },
}

local function showDamage(position: Vector3, amount: number, kind: string?)
	local style = POPUP_STYLES[kind or "hit"] or POPUP_STYLES.hit
	local anchor = Instance.new("Part")
	anchor.Name = "DamageNumber"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = position + Vector3.new(math.random(-10, 10) / 10, 0, math.random(-10, 10) / 10)

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(220, 50)
	gui.LightInfluence = 0
	gui.AlwaysOnTop = true
	gui.Parent = anchor
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Enum.Font.BuilderSansBold
	text.TextSize = style.Size
	text.Text = style.Text
		or ((style.Sign or "-") .. string.format("%g", amount) .. (if kind == "rend" or kind == "ambush" then "!" else ""))
	text.TextColor3 = style.Color
	text.TextStrokeTransparency = 0
	text.Parent = gui
	anchor.Parent = effectsFolder

	local t = Balance.UI.DamageNumberSeconds
	TweenService:Create(gui, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { StudsOffset = Vector3.new(0, 3, 0) }):Play()
	TweenService:Create(text, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.delay(t, function()
		anchor:Destroy()
	end)
end

local function showHatchBurst(position: Vector3)
	local ball = Instance.new("Part")
	ball.Name = "HatchBurst"
	ball.Shape = Enum.PartType.Ball
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Material = Enum.Material.Neon
	ball.Color = Color3.fromRGB(150, 255, 170)
	ball.Size = Vector3.new(1, 1, 1)
	ball.Position = position + Vector3.new(0, 2.5, 0)
	ball.Parent = effectsFolder
	TweenService:Create(ball, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(12, 12, 12), Transparency = 1 }):Play()
	task.delay(0.55, function()
		ball:Destroy()
	end)
end

-- Full-screen color flash (blind, mutation reveal).
local function screenFlash(color: Color3, hold: number, fade: number)
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gui = playerGui:FindFirstChild("ScreenFx") :: ScreenGui?
	if not gui then
		local g = Instance.new("ScreenGui")
		g.Name = "ScreenFx"
		g.IgnoreGuiInset = true
		g.ResetOnSpawn = false
		g.DisplayOrder = 100
		g.Parent = playerGui
		gui = g
	end
	local frame = Instance.new("Frame")
	frame.Name = "Flash"
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = 0
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromScale(1, 1)
	frame.Parent = gui
	task.delay(hold, function()
		TweenService:Create(frame, TweenInfo.new(fade), { BackgroundTransparency = 1 }):Play()
		task.wait(fade)
		frame:Destroy()
	end)
end
WorldController.ScreenFlash = screenFlash

local function cameraShake(duration: number, magnitude: number)
	local started = os.clock()
	local name = "GeneLabShake" .. tostring(started)
	RunService:BindToRenderStep(name, Enum.RenderPriority.Camera.Value + 1, function()
		local e = os.clock() - started
		if e > duration then
			RunService:UnbindFromRenderStep(name)
			return
		end
		local m = magnitude * (1 - e / duration)
		local cam = workspace.CurrentCamera
		cam.CFrame = cam.CFrame * CFrame.new((math.random() - 0.5) * m, (math.random() - 0.5) * m, 0)
	end)
end

local function showMutationReveal(position: Vector3, info: any)
	-- Everyone nearby sees a big colored burst.
	local color = if typeof(info.Color) == "Color3" then info.Color else Color3.new(1, 1, 1)
	for i = 1, 3 do
		local ring = Instance.new("Part")
		ring.Name = "MutationBurst"
		ring.Shape = Enum.PartType.Ball
		ring.Anchored = true
		ring.CanCollide = false
		ring.CanQuery = false
		ring.CanTouch = false
		ring.Material = Enum.Material.Neon
		ring.Color = color
		ring.Size = Vector3.new(1, 1, 1)
		ring.Position = position + Vector3.new(0, 3, 0)
		ring.Parent = effectsFolder
		TweenService:Create(ring, TweenInfo.new(0.7 + i * 0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(14 + i * 8, 14 + i * 8, 14 + i * 8),
			Transparency = 1,
		}):Play()
		task.delay(0.8 + i * 0.25, function()
			ring:Destroy()
		end)
	end
	if info.OwnerUserId ~= localPlayer.UserId then
		return
	end

	-- Owner: flash, shake and the banner.
	screenFlash(Color3.new(1, 1, 1), 0.05, 0.25)
	task.delay(0.25, function()
		screenFlash(color, 0.05, 0.6)
	end)
	cameraShake(0.7, 1.2)

	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("MutationBanner")
	if old then
		old:Destroy()
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "MutationBanner"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 90
	gui.Parent = playerGui
	local frame = Instance.new("Frame")
	frame.Name = "Banner"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.3)
	frame.Size = UDim2.fromOffset(620, 190)
	frame.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
	frame.BackgroundTransparency = 0.1
	frame.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 3
	stroke.Parent = frame
	local scale = Instance.new("UIScale")
	scale.Scale = 0.4
	scale.Parent = frame
	local function line(text: string, y: number, size: number, textColor: Color3, bold: boolean)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromOffset(0, y)
		l.Size = UDim2.new(1, 0, 0, size + 6)
		l.Font = if bold then Enum.Font.BuilderSansBold else Enum.Font.BuilderSans
		l.TextSize = size
		l.TextColor3 = textColor
		l.TextStrokeTransparency = 0.5
		l.Text = text
		l.Parent = frame
	end
	line("MUTATION DETECTED", 14, 44, color, true)
	line(string.format("%s  ★ %s", tostring(info.CreatureName), tostring(info.Name)), 70, 26, Color3.new(1, 1, 1), true)
	line(tostring(info.Description), 104, 18, Color3.fromRGB(210, 210, 215), false)
	line("Secret ability: " .. tostring(info.SecretName) .. "  [G]", 130, 18, color, true)
	if info.IsNew then
		line("NEW DISCOVERY!", 156, 20, Color3.fromRGB(255, 215, 80), true)
	end
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.delay(Balance.Mutations.RevealSeconds, function()
		TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = 0 }):Play()
		task.wait(0.32)
		gui:Destroy()
	end)
end

-- "[Name] DISCOVERED [Mutation]" banner for everyone in the server.
local function showDiscoveryBanner(playerName: string, mutationName: string, color: Color3)
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "DiscoveryBanner"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 80
	gui.Parent = playerGui
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0, -80)
	frame.Size = UDim2.fromOffset(640, 64)
	frame.BackgroundColor3 = Color3.fromRGB(18, 20, 24)
	frame.BackgroundTransparency = 0.1
	frame.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 3
	stroke.Parent = frame
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.Font = Enum.Font.BuilderSansBold
	text.TextSize = 28
	text.RichText = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.Text = string.format("🧬 %s DISCOVERED <font color='#%s'>%s</font>", playerName:upper(), color:ToHex(), mutationName:upper())
	text.Parent = frame
	TweenService:Create(frame, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0, 120) }):Play()
	task.delay(Balance.Discovery.BannerSeconds, function()
		TweenService:Create(frame, TweenInfo.new(0.3), { Position = UDim2.new(0.5, 0, 0, -80) }):Play()
		task.wait(0.35)
		gui:Destroy()
	end)
end

-- Door status lights: "Mutation" pulses purple (server sets the base color).
local function startDoorPulse()
	local hall = workspace:WaitForChild("Hall")
	local doors = hall:WaitForChild("Doors")
	-- Door slide + hiss whenever the server pulses "OpenPulse" (owner walking in).
	local function hookDoor(door: Instance)
		door:GetAttributeChangedSignal("OpenPulse"):Connect(function()
			local panel = door:FindFirstChild("Panel") :: BasePart?
			if not panel then
				return
			end
			local moving = {}
			for _, p in door:GetChildren() do
				if p:IsA("BasePart") and (p.Name == "Panel" or string.sub(p.Name, 1, 6) == "Window") then
					table.insert(moving, { Part = p, Home = p.CFrame })
				end
			end
			local lift = Vector3.new(0, panel.Size.Y - 1, 0)
			for _, m in moving do
				TweenService:Create(m.Part, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = m.Home + lift }):Play()
			end
			local hiss = Instance.new("Sound")
			hiss.SoundId = "rbxassetid://6695868929"
			hiss.Volume = 0.5
			hiss.RollOffMaxDistance = 80
			hiss.Parent = panel
			hiss:Play()
			game:GetService("Debris"):AddItem(hiss, 3)
			task.delay(1.6, function()
				for _, m in moving do
					TweenService:Create(m.Part, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = m.Home }):Play()
				end
			end)
		end)
	end
	for _, door in doors:GetChildren() do
		hookDoor(door)
	end
	doors.ChildAdded:Connect(hookDoor)

	-- Hall ambience: scanner light sweeps + spinning warning beacons near the tank.
	local sweeps, beacons = {}, {}
	for _, p in CollectionService:GetTagged("ScannerSweep") do
		if p:IsA("BasePart") then
			table.insert(sweeps, { Part = p, Home = p.CFrame, Phase = p.Position.X * 0.1 })
		end
	end
	for _, p in CollectionService:GetTagged("WarningBeacon") do
		if p:IsA("BasePart") then
			table.insert(beacons, p)
		end
	end

	-- The specimen silhouette drifts and sways inside the tank (hidden by the server during a breach).
	local tankModel = hall:FindFirstChild("ContainmentTank")
	local silhouette = tankModel and tankModel:FindFirstChild("Silhouette") :: Model?
	local silhouetteHome = silhouette and silhouette:GetPivot()

	RunService.RenderStepped:Connect(function()
		local wave = (math.sin(os.clock() * 6) + 1) / 2
		local t = os.clock()
		if silhouette and silhouetteHome and silhouette.Parent then
			silhouette:PivotTo(silhouetteHome * CFrame.new(math.sin(t * 0.15) * 4, math.sin(t * 0.4) * 1.5, 0) * CFrame.Angles(0, math.sin(t * 0.1) * 0.6, math.sin(t * 0.3) * 0.04))
		end
		for _, s in sweeps do
			if s.Part.Parent then
				s.Part.CFrame = s.Home - Vector3.new(0, 6 + 6 * math.sin(t * 1.6 + s.Phase), 0)
			end
		end
		local blink = (math.sin(t * 4) + 1) / 2
		for _, b in beacons do
			b.Transparency = 0.7 * blink
		end
		for _, door in doors:GetChildren() do
			local light = door:FindFirstChild("StatusLight") :: BasePart?
			if light then
				light.Transparency = if door:GetAttribute("Status") == "Mutation" then 0.6 * wave else 0
			end
		end
	end)
end

function WorldController:Init()
	effectsFolder = Instance.new("Folder")
	effectsFolder.Name = "ClientEffects"
	effectsFolder.Parent = workspace
end

function WorldController:Start()
	-- Station prompts open screens by station type (the server still checks it's YOUR station).
	local OPENERS: { [string]: () -> () } = {
		GeneShelf = function()
			InventoryController:Open()
		end,
		SpliceTable = function()
			SpliceController:Open()
		end,
		StoragePod = function()
			StorageController:Open()
		end,
		UpgradeTerminal = function()
			UpgradeController:Open()
		end,
	}
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player?)
		if player and player ~= localPlayer then
			return
		end
		local ownerId = prompt:GetAttribute("OwnerUserId")
		if ownerId ~= nil and ownerId ~= localPlayer.UserId then
			return
		end
		local opener = OPENERS[prompt:GetAttribute("Station") :: any]
		if opener then
			opener()
		end
		-- Gene Vault: frosted doors swing open with a puff of cold mist
		if prompt:GetAttribute("Station") == "GeneShelf" then
			local myLab = prompt:FindFirstAncestor("Lab_" .. localPlayer.UserId)
			if myLab then
				for _, e in CollectionService:GetTagged("VaultMist") do
					if e:IsDescendantOf(myLab) and e:IsA("ParticleEmitter") then
						e:Emit(40)
					end
				end
				for _, d in CollectionService:GetTagged("VaultDoor") do
					if d:IsDescendantOf(myLab) and d:IsA("BasePart") and not d:GetAttribute("Swinging") then
						d:SetAttribute("Swinging", true)
						local home = d.CFrame
						local side = (d:GetAttribute("Side") :: number?) or 1
						-- hinge on the outer edge
						local hinge = home * CFrame.new(side * d.Size.X / 2, 0, 0)
						local open = hinge * CFrame.Angles(0, side * math.rad(70), 0) * CFrame.new(-side * d.Size.X / 2, 0, 0)
						TweenService:Create(d, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { CFrame = open }):Play()
						task.delay(2.5, function()
							TweenService:Create(d, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { CFrame = home }):Play()
							task.wait(0.55)
							d:SetAttribute("Swinging", nil)
						end)
					end
				end
			end
		end
	end)

	CollectionService:GetInstanceAddedSignal("GeneLabIncubator"):Connect(function(inst)
		task.spawn(setupIncubator, inst :: Model)
	end)
	for _, inst in CollectionService:GetTagged("GeneLabIncubator") do
		task.spawn(setupIncubator, inst :: Model)
	end
	task.spawn(startDoorPulse)

	local creatures = workspace:WaitForChild("Creatures")
	creatures.DescendantAdded:Connect(function(d)
		if d:IsA("ProximityPrompt") then
			onCreaturePrompt(d)
		end
	end)
	for _, d in creatures:GetDescendants() do
		if d:IsA("ProximityPrompt") then
			onCreaturePrompt(d)
		end
	end

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local damageRemote = remotes:WaitForChild(RemoteNames.Events.DamagePopup) :: RemoteEvent
	damageRemote.OnClientEvent:Connect(function(position: any, amount: any, kind: any)
		if typeof(position) == "Vector3" and type(amount) == "number" then
			showDamage(position, amount, if type(kind) == "string" then kind else nil)
		end
	end)
	local hatchRemote = remotes:WaitForChild(RemoteNames.Events.CreatureHatched) :: RemoteEvent
	hatchRemote.OnClientEvent:Connect(function(position: any, mutationInfo: any)
		if typeof(position) == "Vector3" then
			showHatchBurst(position)
			if type(mutationInfo) == "table" then
				showMutationReveal(position, mutationInfo)
			end
		end
	end)
	local discoveryRemote = remotes:WaitForChild(RemoteNames.Events.DiscoveryAnnounced) :: RemoteEvent
	discoveryRemote.OnClientEvent:Connect(function(playerName: any, mutationName: any, color: any)
		if type(playerName) == "string" and type(mutationName) == "string" then
			showDiscoveryBanner(playerName, mutationName, if typeof(color) == "Color3" then color else Color3.new(1, 1, 1))
		end
	end)
	local fxRemote = remotes:WaitForChild(RemoteNames.Events.ScreenEffect) :: RemoteEvent
	fxRemote.OnClientEvent:Connect(function(kind: any, seconds: any)
		if kind == "blind" and type(seconds) == "number" then
			screenFlash(Color3.new(1, 1, 1), seconds * 0.6, seconds * 0.4)
		end
	end)
end

return WorldController
