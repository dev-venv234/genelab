--!strict
-- Stage A: graphics quality (Phone / PC) and the Settings menu (gear icon, top right).
-- Only cosmetic things change here: lighting effects, decorative lights, particles, reflections,
-- and decoration tagged in Config/Graphics.Tags. Gameplay objects are never hidden: anything
-- collidable or with a prompt/click detector is refused even if someone tags it by mistake.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Graphics = require(Shared:WaitForChild("Config"):WaitForChild("Graphics"))
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local DataController = require(script.Parent:WaitForChild("DataController"))
local UIUtil = require(script.Parent:WaitForChild("UIUtil"))

local GraphicsController = {}

local changedEvent = Instance.new("BindableEvent")
GraphicsController.Changed = changedEvent.Event -- fires after settings change (LightingController re-applies)

local localPlayer = Players.LocalPlayer
local TOGGLES = { "Shadows", "Particles", "PostProcessing", "AmbientSound" }

local saved: { [string]: any } = {} -- the player's saved overrides (server copy)
local detected = "PC"
local effective: { [string]: any } = {}
local gotServerSettings = false
local sendToken = 0

-- Tracked instances
-- (Plain tables: Roblox instance wrappers can vanish from weak tables. Entries are removed
-- when the instance is destroyed / streamed out - see forget().)
local emitters: { [ParticleEmitter]: boolean } = {}
local lights: { [Light]: boolean } = {}
local reflective: { [BasePart]: boolean } = {}
type Detail = { Parts: { BasePart }, Position: Vector3, Kind: string, Keep: boolean, Hidden: boolean }
local details: { [Instance]: Detail } = {}

local bloom: BloomEffect
local sunRays: SunRaysEffect
local dof: DepthOfFieldEffect
local ambientGroup: SoundGroup

------------------------------------------------------------------------
-- Mode + settings
------------------------------------------------------------------------

local function detect(): string
	local A = Graphics.AutoDetect
	if A.PhoneIfTouchWithoutKeyboard and UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return "Phone"
	end
	local ok, level = pcall(function()
		return (UserSettings():GetService("UserGameSettings") :: any).SavedQualityLevel
	 end)
	if ok and typeof(level) == "EnumItem" and level ~= Enum.SavedQualitySetting.Automatic then
		local n = tonumber(string.match(level.Name, "%d+"))
		if n and n <= A.PhoneIfQualityLevelAtOrBelow then
			return "Phone"
		end
	end
	return "PC"
end

local function compute()
	local mode = saved.Mode or detected
	local e = table.clone((Graphics.Profiles :: any)[mode])
	e.Mode = mode
	for _, key in TOGGLES do
		if saved[key] ~= nil then
			e[key] = saved[key]
		end
	end
	effective = e
end

function GraphicsController:GetDetected(): string
	return detected
end
function GraphicsController:IsAuto(): boolean
	return saved.Mode == nil
end
function GraphicsController:Get(): { [string]: any }
	return effective
end
function GraphicsController:ParticleScale(): number
	return (Graphics.ParticleRate :: any)[effective.Particles] or 1
end
-- Scales the area lighting presets (used by LightingController).
function GraphicsController:AtmosphereScale(): (number, number)
	return effective.AtmosphereDensityScale or 1, effective.AtmosphereHazeScale or 1
end
function GraphicsController:BloomScale(): number
	return effective.BloomScale or 1
end

------------------------------------------------------------------------
-- Applying
------------------------------------------------------------------------

local function applyEmitter(e: ParticleEmitter)
	local base = e:GetAttribute("GfxBaseRate")
	if type(base) ~= "number" then
		base = e.Rate
		e:SetAttribute("GfxBaseRate", base)
	end
	e.Rate = (base :: number) * GraphicsController:ParticleScale()
end

local function applyReflective(p: BasePart)
	local base = p:GetAttribute("GfxBaseReflectance")
	if type(base) ~= "number" then
		base = p.Reflectance
		p:SetAttribute("GfxBaseReflectance", base)
	end
	p.Reflectance = if effective.Reflections then math.max(base :: number, Graphics.Reflections.GlassReflectance) else base :: number
end

local function setHidden(d: Detail, hidden: boolean)
	if d.Hidden == hidden then
		return
	end
	d.Hidden = hidden
	local value = if hidden then 1 else 0
	for _, p in d.Parts do
		p.LocalTransparencyModifier = value
	end
end

local function applyAll()
	compute()
	Lighting.GlobalShadows = effective.Shadows
	local post = effective.PostProcessing
	bloom.Enabled = post and effective.Bloom
	sunRays.Enabled = post and effective.SunRays
	dof.Enabled = post and effective.DepthOfField
	ambientGroup.Volume = if effective.AmbientSound then 1 else 0
	local terrain = workspace:FindFirstChildOfClass("Terrain")
	if terrain then
		terrain.WaterReflectance = if effective.Reflections then Graphics.Reflections.WaterReflectance else 0
	end
	for e in emitters do
		if e.Parent then
			applyEmitter(e)
		end
	end
	for p in reflective do
		if p.Parent then
			applyReflective(p)
		end
	end
	for light in lights do
		light.Shadows = effective.Shadows and effective.LightShadows
	end
	-- Foliage thinning is fixed per mode, so re-decide it now.
	for _, d in details do
		if d.Kind == "FoliageExtra" then
			local h = (math.floor(d.Position.X) * 92821 + math.floor(d.Position.Z) * 68917) % 1000
			d.Keep = h < effective.FoliageFraction * 1000
			setHidden(d, not d.Keep)
		end
	end
	changedEvent:Fire(effective)
end

local function scheduleSave()
	sendToken += 1
	local token = sendToken
	task.delay(Graphics.SettingsSendDelay, function()
		if token ~= sendToken then
			return
		end
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local fn = remotes and remotes:FindFirstChild(RemoteNames.Functions.UpdateSettings) :: RemoteFunction?
		if fn then
			pcall(function()
				fn:InvokeServer(saved)
			end)
		end
	end)
end

function GraphicsController:SetMode(mode: string)
	if not table.find(Graphics.Modes, mode) then
		return
	end
	saved = { Mode = mode } -- switching mode resets the toggles to that mode's defaults
	applyAll()
	scheduleSave()
end

function GraphicsController:SetToggle(key: string, value: any)
	if not table.find(TOGGLES, key) then
		return
	end
	saved[key] = value
	if saved.Mode == nil then
		saved.Mode = effective.Mode -- changing a toggle locks in the current mode
	end
	applyAll()
	scheduleSave()
end

------------------------------------------------------------------------
-- Tracking (works with streaming: things are picked up as they stream in)
------------------------------------------------------------------------

local function safeToHide(inst: Instance): boolean
	if inst:FindFirstChildWhichIsA("ProximityPrompt", true) or inst:FindFirstChildWhichIsA("ClickDetector", true) then
		return false
	end
	local list = if inst:IsA("BasePart") then { inst } else inst:GetDescendants()
	for _, p in list do
		if p:IsA("BasePart") and p.CanCollide then
			return false
		end
	end
	return true
end

local warned: { [Instance]: boolean } = {}
local function addDetail(inst: Instance, kind: string)
	if details[inst] or not inst:IsDescendantOf(workspace) then
		return
	end
	if not safeToHide(inst) then
		if not warned[inst] then
			warned[inst] = true
			warn("[Graphics] Not hiding " .. inst:GetFullName() .. " (tagged " .. kind .. " but collidable or interactive)")
		end
		return
	end
	local parts: { BasePart } = {}
	local pos: Vector3
	if inst:IsA("BasePart") then
		parts = { inst }
		pos = inst.Position
	else
		for _, p in inst:GetDescendants() do
			if p:IsA("BasePart") then
				table.insert(parts, p)
			end
		end
		pos = if inst:IsA("Model") then inst:GetPivot().Position elseif parts[1] then parts[1].Position else Vector3.zero
	end
	local d: Detail = { Parts = parts, Position = pos, Kind = kind, Keep = true, Hidden = false }
	details[inst] = d
	if kind == "FoliageExtra" then
		local h = (math.floor(pos.X) * 92821 + math.floor(pos.Z) * 68917) % 1000
		d.Keep = h < (effective.FoliageFraction or 1) * 1000
		setHidden(d, not d.Keep)
	end
end

local function forget(inst: Instance)
	emitters[inst :: any] = nil
	lights[inst :: any] = nil
	reflective[inst :: any] = nil
end

local function track(inst: Instance)
	if inst:IsA("ParticleEmitter") then
		if not emitters[inst] then
			emitters[inst] = true
			inst.Destroying:Once(function()
				forget(inst)
			end)
		end
		applyEmitter(inst)
	elseif inst:IsA("Light") and CollectionService:HasTag(inst, Graphics.Tags.LightDecor) then
		if not lights[inst] then
			lights[inst] = true
			inst.Destroying:Once(function()
				forget(inst)
			end)
		end
		inst.Shadows = effective.Shadows and effective.LightShadows
	end
end

local function watchTag(tag: string, onAdd: (Instance) -> ())
	for _, inst in CollectionService:GetTagged(tag) do
		onAdd(inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(onAdd)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
		details[inst] = nil
	end)
end

-- Distance culling + nearest-N decorative lights. Spread across frames.
local function cullLoop()
	while true do
		task.wait(Graphics.CullIntervalSeconds)
		local cam = workspace.CurrentCamera
		if cam then
			local here = cam.CFrame.Position
			local highSq = effective.DetailHighDistance ^ 2
			local medSq = effective.DetailMedDistance ^ 2
			local n = 0
			for inst, d in details do
				if not inst.Parent then
					details[inst] = nil
				elseif d.Kind ~= "FoliageExtra" then
					local limit = if d.Kind == "DetailHigh" then highSq else medSq
					local dist = (d.Position - here)
					setHidden(d, dist:Dot(dist) > limit)
				end
				n += 1
				if n % Graphics.CullBatchSize == 0 then
					task.wait()
				end
			end
			-- Decorative lights: keep only the nearest N on.
			local list = {}
			for light in lights do
				local holder = light.Parent
				if holder and holder:IsA("BasePart") then
					table.insert(list, { Light = light, Dist = (holder.Position - here).Magnitude })
				elseif holder and holder:IsA("Attachment") then
					table.insert(list, { Light = light, Dist = (holder.WorldPosition - here).Magnitude })
				elseif not holder then
					lights[light] = nil
				end
			end
			local max = effective.MaxActiveLights
			if #list > max then
				table.sort(list, function(a, b)
					return a.Dist < b.Dist
				end)
			end
			for i, item in list do
				item.Light.Enabled = i <= max
			end
		end
	end
end

------------------------------------------------------------------------
-- Settings menu
------------------------------------------------------------------------

local refreshMenu: () -> () = function() end

local function buildMenu()
	local C = UIUtil.Colors
	local gearGui = UIUtil.screenGui("SettingsButton", 5)
	local gear = UIUtil.new("TextButton", {
		Name = "Gear",
		Text = "\u{2699}",
		Font = Enum.Font.BuilderSansBold,
		TextSize = 28,
		TextColor3 = C.Text,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 66),
		Size = UDim2.fromOffset(46, 46),
		Parent = gearGui,
	})
	UIUtil.corner(gear, 23)

	local gui = UIUtil.screenGui("SettingsMenu", 20)
	gui.Enabled = false
	local panel, close = UIUtil.panel(gui, "Settings", UDim2.fromOffset(420, 380))
	panel.Size = UDim2.new(0.95, 0, 0.9, 0) -- capped at 420x380 by the panel's size constraint

	local body = UIUtil.new("ScrollingFrame", {
		Name = "Body",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(16, 54),
		Size = UDim2.new(1, -32, 1, -64),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4,
		Parent = panel,
	})
	UIUtil.new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = body })

	local refreshers: { () -> () } = {}
	local function row(order: number, title: string, options: { { Label: string, Value: any } }, current: () -> any, choose: (any) -> ())
		local r = UIUtil.new("Frame", { Name = "Row_" .. title:gsub("[^%w]", ""), BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = order, Parent = body })
		UIUtil.label({ Text = title, TextSize = 18, Size = UDim2.new(0.45, 0, 1, 0), Parent = r })
		local buttons = {}
		local width = 0.55 / #options
		for i, opt in options do
			local b = UIUtil.new("TextButton", {
				Name = "Option_" .. opt.Label,
				Text = opt.Label,
				Font = Enum.Font.BuilderSansBold,
				TextSize = 16,
				TextColor3 = C.Text,
				BackgroundColor3 = C.Card,
				Position = UDim2.new(0.45 + width * (i - 1), 3, 0, 2),
				Size = UDim2.new(width, -6, 1, -4),
				Parent = r,
			})
			UIUtil.corner(b, 6)
			b.Activated:Connect(function()
				choose(opt.Value)
			end)
			buttons[i] = b
		end
		table.insert(refreshers, function()
			for i, opt in options do
				buttons[i].BackgroundColor3 = if current() == opt.Value then C.Accent else C.Card
			end
		end)
	end

	row(1, "Graphics", { { Label = "Phone", Value = "Phone" }, { Label = "PC", Value = "PC" } }, function()
		return effective.Mode
	end, function(v)
		GraphicsController:SetMode(v)
	end)
	local note = UIUtil.label({
		Name = "ModeNote",
		TextSize = 14,
		TextColor3 = C.Subtle,
		TextWrapped = true,
		Size = UDim2.new(1, 0, 0, 34),
		LayoutOrder = 2,
		Parent = body,
	})
	local onOff = { { Label = "On", Value = true }, { Label = "Off", Value = false } }
	row(3, "Shadows", onOff, function()
		return effective.Shadows
	end, function(v)
		GraphicsController:SetToggle("Shadows", v)
	end)
	row(4, "Particles", { { Label = "Low", Value = "Low" }, { Label = "High", Value = "High" } }, function()
		return effective.Particles
	end, function(v)
		GraphicsController:SetToggle("Particles", v)
	end)
	row(5, "Post-processing", onOff, function()
		return effective.PostProcessing
	end, function(v)
		GraphicsController:SetToggle("PostProcessing", v)
	end)
	row(6, "Ambient sounds", onOff, function()
		return effective.AmbientSound
	end, function(v)
		GraphicsController:SetToggle("AmbientSound", v)
	end)

	refreshMenu = function()
		for _, f in refreshers do
			f()
		end
		local how = if saved.Mode == nil then "Picked automatically for this device." else "Your choice (saved)."
		note.Text = how .. "  Phone: best look at 30+ FPS.  PC: maximum quality."
	end

	local function setOpen(open: boolean)
		gui.Enabled = open
		if open then
			refreshMenu()
			UIUtil.announcePanelOpened("Settings")
		end
	end
	gear.Activated:Connect(function()
		setOpen(not gui.Enabled)
	end)
	close.Activated:Connect(function()
		setOpen(false)
	end)
	UIUtil.PanelOpened:Connect(function(name)
		if name ~= "Settings" then
			setOpen(false)
		end
	end)
	GraphicsController.Changed:Connect(function()
		refreshMenu()
	end)
end

------------------------------------------------------------------------

local function ensure(className: string, name: string): any
	local e = Lighting:FindFirstChild(name)
	if not e then
		e = Instance.new(className)
		e.Name = name
		e.Parent = Lighting
	end
	return e
end

function GraphicsController:Init()
	detected = detect()
	compute()
	bloom = ensure("BloomEffect", "Bloom")
	sunRays = ensure("SunRaysEffect", "SunRays")
	dof = ensure("DepthOfFieldEffect", "DepthOfField")
	for key, value in Graphics.DepthOfField :: any do
		(dof :: any)[key] = value
	end
	ambientGroup = SoundService:FindFirstChild(Graphics.AmbientSoundGroup) :: SoundGroup
	if not ambientGroup then
		ambientGroup = Instance.new("SoundGroup")
		ambientGroup.Name = Graphics.AmbientSoundGroup
		ambientGroup.Parent = SoundService
	end
end

function GraphicsController:Start()
	for _, d in workspace:GetDescendants() do
		track(d)
	end
	workspace.DescendantAdded:Connect(track)
	workspace.DescendantRemoving:Connect(forget) -- streamed out or deleted
	watchTag(Graphics.Tags.DetailHigh, function(i)
		addDetail(i, "DetailHigh")
	end)
	watchTag(Graphics.Tags.DetailMed, function(i)
		addDetail(i, "DetailMed")
	end)
	watchTag(Graphics.Tags.FoliageExtra, function(i)
		addDetail(i, "FoliageExtra")
	end)
	watchTag(Graphics.Tags.LightDecor, track)
	watchTag(Graphics.Tags.Reflective, function(i)
		if i:IsA("BasePart") and i:IsDescendantOf(workspace) then
			reflective[i] = true
			applyReflective(i)
		end
	end)

	buildMenu()
	applyAll()
	refreshMenu()
	task.spawn(cullLoop)

	-- Saved settings arrive with the first data sync; later syncs never overwrite local changes.
	local function onData(view: any)
		if gotServerSettings or type(view) ~= "table" then
			return
		end
		gotServerSettings = true
		saved = if type(view.Settings) == "table" then table.clone(view.Settings) else {}
		applyAll()
		refreshMenu()
	end
	DataController.Changed:Connect(onData)
	local now = DataController:Get()
	if now then
		onData(now)
	end
end

return GraphicsController
