--!strict
-- Visual-only creature animation, done in code (no animation assets):
-- walk cycle on the leg joints, head lunge on attacks, glowing claws when Rend is loaded.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared:WaitForChild("Config"):WaitForChild("Balance"))
local RemoteNames = require(Shared:WaitForChild("RemoteNames"))

local CreatureAnimController = {}
local A = Balance.CreatureAnimation

type LegInfo = { Motor: Motor6D, Phase: number }
type AnimState = {
	Model: Model,
	Root: BasePart,
	Neck: Motor6D?,
	Legs: { LegInfo },
	Stride: number,
	AttackStart: number?,
	Windup: number,
	GlowParts: { BasePart },
	GlowOriginal: { [BasePart]: { Color: Color3, Material: Enum.Material } },
}

local states: { [Model]: AnimState } = {}
local localPlayer = Players.LocalPlayer

-- Vanish / Phantom: near-invisible to the enemy, see-through to the owner.
local function applyInvisible(model: Model)
	local on = model:GetAttribute("Invisible") == true
	local mine = model:GetAttribute("OwnerUserId") == localPlayer.UserId
	local amount = if not on then 0 elseif mine then 0.6 else 0.95
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = amount
		elseif not mine and (d:IsA("BillboardGui") or d:IsA("Highlight")) then
			local toggle: any = d
			toggle.Enabled = not on
		end
	end
end

local function setGlow(s: AnimState, on: boolean)
	for _, part in s.GlowParts do
		if on then
			s.GlowOriginal[part] = s.GlowOriginal[part] or { Color = part.Color, Material = part.Material }
			part.Color = Color3.fromRGB(255, 60, 30)
			part.Material = Enum.Material.Neon
		elseif s.GlowOriginal[part] then
			part.Color = s.GlowOriginal[part].Color
			part.Material = s.GlowOriginal[part].Material
		end
	end
end

local function track(model: Instance)
	if not model:IsA("Model") or states[model] then
		return
	end
	local root = model:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not root or not model.Parent then
		return
	end
	local s: AnimState = {
		Model = model,
		Root = root,
		Neck = root:FindFirstChild("NeckMotor") :: Motor6D?,
		Legs = {},
		Stride = 0,
		AttackStart = nil,
		Windup = 0,
		GlowParts = {},
		GlowOriginal = {},
	}
	for _, child in root:GetChildren() do
		if child:IsA("Motor6D") and child.Name == "LegMotor" then
			table.insert(s.Legs, { Motor = child, Phase = (child:GetAttribute("StridePhase") :: number?) or 0 })
		end
	end
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and part.Name == "ClawSpike" then
			table.insert(s.GlowParts, part)
		end
	end
	if #s.GlowParts == 0 then
		local head = (model:FindFirstChild("FaceMesh") or model:FindFirstChild("Head")) :: BasePart?
		if head then
			table.insert(s.GlowParts, head)
		end
	end
	model:GetAttributeChangedSignal("RendPrimed"):Connect(function()
		setGlow(s, model:GetAttribute("RendPrimed") == true)
	end)
	model:GetAttributeChangedSignal("Invisible"):Connect(function()
		applyInvisible(model)
	end)
	setGlow(s, model:GetAttribute("RendPrimed") == true)
	states[model] = s
end

local function step(dt: number)
	local now = os.clock()
	for model, s in states do
		if not model.Parent then
			states[model] = nil
			continue
		end
		-- Walk cycle: legs swing in proportion to ground speed.
		local v = s.Root.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		s.Stride += speed * dt * A.StrideRate * math.pi * 2
		local amp = math.rad(A.LegSwingDegrees) * math.clamp(speed / 8, 0, 1)
		for _, leg in s.Legs do
			leg.Motor.Transform = CFrame.Angles(math.sin(s.Stride + leg.Phase) * amp, 0, 0)
		end
		-- Attack lunge: pull the head back during the wind-up, snap forward on the hit.
		if s.Neck then
			local z = 0
			if s.AttackStart then
				local e = now - s.AttackStart
				if e < s.Windup then
					z = A.LungePullBack * (e / math.max(s.Windup, 0.01))
				elseif e < s.Windup + A.LungeRecoverSeconds then
					local k = (e - s.Windup) / A.LungeRecoverSeconds
					z = -A.LungeThrust * (1 - k)
				else
					s.AttackStart = nil
				end
			end
			s.Neck.Transform = CFrame.new(0, 0, z)
		end
	end
end

function CreatureAnimController:Init() end

function CreatureAnimController:Start()
	local folder = workspace:WaitForChild("Creatures")
	folder.ChildAdded:Connect(function(child)
		task.spawn(track, child)
	end)
	for _, child in folder:GetChildren() do
		task.spawn(track, child)
	end

	local attackRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(RemoteNames.Events.CreatureAttack) :: RemoteEvent
	attackRemote.OnClientEvent:Connect(function(model: any, windup: any, _isRend: any)
		local s = typeof(model) == "Instance" and states[model :: Model]
		if s and type(windup) == "number" then
			s.AttackStart = os.clock()
			s.Windup = windup
		end
	end)

	RunService.PreSimulation:Connect(step)
end

return CreatureAnimController
