--!strict
-- Phase 7 game-feel: sounds for every interaction, hit sparks, big-hit screen shake,
-- splice / knockout / teleport particles, the spinning DNA hologram. All client-side and
-- purely visual - the server never trusts any of this.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Config"):WaitForChild("Balance"))
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))
local DataController = require(script.Parent:WaitForChild("DataController"))
local GraphicsController = require(script.Parent:WaitForChild("GraphicsController"))

-- Burst sizes follow the Particles setting (Low on Phone).
local function scaled(count: number): number
	return math.max(1, math.round(count * GraphicsController:ParticleScale()))
end

local FxController = {}
local localPlayer = Players.LocalPlayer
local A = Balance.Assets

local BIG_HITS = { rend = true, slam = true, nova = true, ambush = true, stomp = true }

------------------------------------------------------------------------
-- Sound helpers
------------------------------------------------------------------------

local soundCache: { [string]: Sound } = {}

-- 2D (UI) sound.
local function play2D(id: string, volume: number?)
	local s = soundCache[id]
	if not s then
		local new = Instance.new("Sound")
		new.SoundId = id
		new.Parent = SoundService
		soundCache[id] = new
		s = new
	end
	local sound = s :: Sound
	sound.Volume = volume or 0.5
	SoundService:PlayLocalSound(sound)
end

local fxFolder: Folder

local function anchorAt(position: Vector3): Part
	local p = Instance.new("Part")
	p.Name = "FxAnchor"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.new(0.2, 0.2, 0.2)
	p.Position = position
	p.Parent = fxFolder
	return p
end

-- 3D sound at a position (falls off with distance).
local function play3D(id: string, position: Vector3, volume: number?)
	local p = anchorAt(position)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.6
	s.RollOffMaxDistance = 120
	s.Parent = p
	s:Play()
	Debris:AddItem(p, 4)
end

-- One-shot particle burst.
local function burst(position: Vector3, color: Color3, count: number, speed: number, size: number, lifetime: number?)
	local p = anchorAt(position)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Color = ColorSequence.new(color)
	e.LightEmission = 0.8
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Lifetime = NumberRange.new((lifetime or 0.5) * 0.6, lifetime or 0.5)
	e.Size = NumberSequence.new(size, 0)
	e.Drag = 3
	e.Parent = p
	e:Emit(scaled(count))
	Debris:AddItem(p, (lifetime or 0.5) + 0.5)
end

local function smoke(position: Vector3)
	local p = anchorAt(position)
	local e = Instance.new("ParticleEmitter")
	e.Enabled = false
	e.Color = ColorSequence.new(Color3.fromRGB(90, 90, 95))
	e.Speed = NumberRange.new(2, 6)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Lifetime = NumberRange.new(1, 1.6)
	e.Size = NumberSequence.new(2, 6)
	e.Transparency = NumberSequence.new(0.3, 1)
	e.Parent = p
	e:Emit(scaled(25))
	Debris:AddItem(p, 2.2)
end

------------------------------------------------------------------------
-- Screen shake
------------------------------------------------------------------------

local shakeUntil = 0
local shakeMagnitude = 0

local function shake(magnitude: number, seconds: number)
	shakeMagnitude = math.max(shakeMagnitude, magnitude)
	shakeUntil = math.max(shakeUntil, os.clock() + seconds)
end

------------------------------------------------------------------------
-- My creature helpers
------------------------------------------------------------------------

local function myCreature(): Model?
	local folder = workspace:FindFirstChild("Creatures")
	if folder then
		for _, m in folder:GetChildren() do
			if m:GetAttribute("OwnerUserId") == localPlayer.UserId then
				return m :: Model
			end
		end
	end
	return nil
end

local watchedCreature: Model? = nil
local function watchCreature(model: Model)
	if watchedCreature == model then
		return
	end
	watchedCreature = model
	-- abilities + dodges: the server writes ReadyAt_* when one is used
	model.AttributeChanged:Connect(function(name)
		if name:sub(1, 8) == "ReadyAt_" then
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				if name == "ReadyAt_Dodge" then
					play3D(A.SwingSoundId, root.Position, 0.7)
					burst(root.Position, Color3.fromRGB(120, 230, 255), 14, 18, 0.6)
				else
					play3D(A.AbilitySoundId, root.Position, 0.6)
					burst(root.Position + Vector3.new(0, 2, 0), Color3.fromRGB(190, 140, 255), 22, 22, 0.8)
				end
			end
		end
	end)
	-- knockout puff
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local lastPos = model:GetPivot().Position
	if humanoid then
		humanoid.HealthChanged:Connect(function(hp)
			lastPos = model:GetPivot().Position
			if hp <= 0 then
				smoke(lastPos)
				play3D(A.BigImpactSoundId, lastPos, 0.8)
				shake(Balance.Lighting.ScreenShakeBigHit, 0.4)
			end
		end)
	end
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

function FxController:Init()
	local f = Instance.new("Folder")
	f.Name = "ClientFx"
	f.Parent = workspace
	fxFolder = f
end

function FxController:Start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")

	-- UI clicks: every button anywhere in my GUIs
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local function hookButton(b: Instance)
		if b:IsA("GuiButton") then
			b.Activated:Connect(function()
				play2D(A.ClickSoundId, 0.35)
			end)
		end
	end
	playerGui.DescendantAdded:Connect(hookButton)
	for _, d in playerGui:GetDescendants() do
		hookButton(d)
	end

	-- Hits: sparks + sound everywhere; big hits shake the screen when close to my camera
	local damageRemote = remotes:WaitForChild(RemoteNames.Events.DamagePopup) :: RemoteEvent
	damageRemote.OnClientEvent:Connect(function(position: any, amount: any, kind: any)
		if typeof(position) ~= "Vector3" then
			return
		end
		local k = if type(kind) == "string" then kind else "hit"
		if k == "heal" then
			burst(position, Color3.fromRGB(110, 255, 140), 10, 6, 0.5, 0.8)
			return
		end
		if k == "dodge" or k == "dodgerend" or k == "miss" or k == "perfect" or k == "revealed" then
			return
		end
		local big = BIG_HITS[k] == true
		local color = if k == "poison" then Color3.fromRGB(150, 230, 60)
			elseif k == "bleed" then Color3.fromRGB(200, 30, 40)
			elseif big then Color3.fromRGB(255, 120, 50)
			else Color3.fromRGB(255, 220, 120)
		burst(position, color, if big then 30 else 10, if big then 30 else 16, if big then 0.9 else 0.45)
		if k ~= "poison" and k ~= "bleed" then
			play3D(if big then A.BigImpactSoundId else A.HitSoundId, position, if big then 0.8 else 0.5)
		end
		if big and (workspace.CurrentCamera.CFrame.Position - position).Magnitude < 45 then
			shake(Balance.Lighting.ScreenShakeBigHit, 0.35)
		end
	end)

	-- Attack wind-ups: a swing sound
	local attackRemote = remotes:WaitForChild(RemoteNames.Events.CreatureAttack) :: RemoteEvent
	attackRemote.OnClientEvent:Connect(function(model: any)
		if typeof(model) == "Instance" and model:IsA("Model") then
			local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				play3D(A.SwingSoundId, root.Position, 0.35)
			end
		end
	end)

	-- Success chime for good news (hatch, upgrade, trade, rewards)
	local notifyRemote = remotes:WaitForChild(RemoteNames.Events.Notify) :: RemoteEvent
	notifyRemote.OnClientEvent:Connect(function(_message: any, kind: any)
		if kind == "success" then
			play2D(A.SuccessSoundId, 0.5)
		end
	end)

	-- Pickup sound when my gene count goes up (samples, drops, rewards, trades)
	local lastGenes = -1
	DataController.Changed:Connect(function(view: any)
		local total = 0
		for _, n in view.Genes or {} do
			total += n
		end
		if lastGenes >= 0 and total > lastGenes then
			play2D(A.PickupSoundId, 0.6)
		end
		lastGenes = total
	end)

	local lastRootPos: Vector3? = nil
	local lastSpliceState: { [Instance]: boolean } = {}
	local elapsed = 0
	RunService:BindToRenderStep("GeneLabFx", Enum.RenderPriority.Camera.Value + 2, function(dt)
		-- screen shake
		local now = os.clock()
		if now < shakeUntil then
			local m = shakeMagnitude * ((shakeUntil - now) / 0.4)
			local cam = workspace.CurrentCamera
			cam.CFrame = cam.CFrame * CFrame.new((math.random() - 0.5) * m, (math.random() - 0.5) * m, 0)
		else
			shakeMagnitude = 0
		end

		-- teleports (doors, pads, exits, arena): whoosh + mist burst
		local root = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			if lastRootPos and (root.Position - lastRootPos).Magnitude > 60 then
				play2D(A.TeleportSoundId, 0.5)
				burst(root.Position, Color3.fromRGB(200, 240, 255), 30, 14, 1.2, 1)
			end
			lastRootPos = root.Position
		end

		elapsed += dt
		local labs = workspace:FindFirstChild("Labs")
		local myLab = labs and labs:FindFirstChild("Lab_" .. localPlayer.UserId)
		-- spinning DNA hologram in my lab
		if myLab then
			local helix = myLab:FindFirstChild("Helix", true) :: Model?
			if helix and helix.PrimaryPart then
				local tint = localPlayer:GetAttribute("HelixColor") :: Color3?
				helix:PivotTo(helix:GetPivot() * CFrame.Angles(0, dt * (if tint then 2.2 else 0.8), 0))
				-- remember each node's own color once, then lerp toward the selected genes' blend
				for _, p in helix:GetChildren() do
					if p:IsA("BasePart") and p.Name == "Node" then
						local base = p:GetAttribute("BaseColor") :: Color3?
						if not base then
							base = p.Color
							p:SetAttribute("BaseColor", base)
						end
						local target = if tint then tint else base :: Color3
						p.Color = p.Color:Lerp(target, math.min(1, dt * 4))
					end
				end
			end
			-- level 1 labs: a few ceiling panels flicker (fixed at level 2)
			local flicker = myLab:GetAttribute("Flicker") == true
			for _, panel in CollectionService:GetTagged("FlickerPanel") do
				if panel:IsDescendantOf(myLab) and panel:IsA("BasePart") then
					local off = flicker and math.random() < 0.12
					panel.Transparency = if off then 0.85 else 0
					local light = panel:FindFirstChildOfClass("SurfaceLight")
					if light then
						light.Enabled = not off
					end
				end
			end
			-- level 5 holo table spins
			for _, p in CollectionService:GetTagged("HoloSpin") do
				if p:IsDescendantOf(myLab) and p:IsA("BasePart") then
					p.CFrame = p.CFrame * CFrame.Angles(0, dt * 0.6, 0)
				end
			end
		end

		if elapsed < 0.2 then
			return
		end
		elapsed = 0
		-- my creature (ability / dodge / knockout effects)
		local mine = myCreature()
		if mine then
			watchCreature(mine)
		end
		-- splicing: burst at my splice table when my incubator starts growing
		if myLab then
			local stations = myLab:FindFirstChild("Stations")
			local incubator = stations and stations:FindFirstChild("Incubator")
			local tableModel = stations and stations:FindFirstChild("SpliceTable") :: Model?
			if incubator and tableModel then
				local growing = incubator:GetAttribute("Active") == true and incubator:GetAttribute("Mode") ~= "Recovery"
				if growing and not lastSpliceState[incubator] then
					local p = tableModel:GetPivot().Position + Vector3.new(0, 2, 0)
					burst(p, Color3.fromRGB(0, 220, 255), 40, 20, 0.7, 0.9)
					burst(p, Color3.fromRGB(120, 255, 170), 25, 12, 0.5, 1.2)
					play3D(A.AbilitySoundId, p, 0.7)
				end
				lastSpliceState[incubator] = growing
			end
		end
	end)

	-- hatch: sparkle burst on top of the existing pop + flash
	local hatchRemote = remotes:WaitForChild(RemoteNames.Events.CreatureHatched) :: RemoteEvent
	hatchRemote.OnClientEvent:Connect(function(position: any, mutationInfo: any)
		if typeof(position) == "Vector3" then
			local color = if type(mutationInfo) == "table" and typeof(mutationInfo.Color) == "Color3" then mutationInfo.Color else Color3.fromRGB(150, 255, 170)
			burst(position + Vector3.new(0, 3, 0), color, if mutationInfo then 70 else 35, 28, 0.8, 1.2)
		end
	end)
end

return FxController
