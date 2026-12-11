--!strict
-- Test Dummies: one per private lab (created by LabService). Health, health bar,
-- hit flash, death, respawn. The server calculates all damage.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local RemoteNames = require(Shared.RemoteNames)
local RemoteService = require(script.Parent.RemoteService)

local DummyService = {}

export type Dummy = {
	Owner: Player,
	Model: Model,
	Health: number,
	Alive: boolean,
	LifeStartedAt: number?,
	Parts: { BasePart },
	BaseColors: { [BasePart]: Color3 },
	FlashToken: number,
}

local dummies: { [Player]: Dummy } = {}

local function updateBar(d: Dummy)
	local gui = d.Model:FindFirstChild("HealthGui", true)
	if not gui then
		return
	end
	local fill = gui:FindFirstChild("Fill", true) :: Frame?
	local label = gui:FindFirstChild("HealthText", true) :: TextLabel?
	local ratio = math.clamp(d.Health / Balance.Dummy.MaxHP, 0, 1)
	if fill then
		fill.Size = UDim2.fromScale(ratio, 1)
		fill.BackgroundColor3 = Color3.fromRGB(220, 60, 60):Lerp(Color3.fromRGB(80, 210, 90), ratio)
	end
	if label then
		label.Text = string.format("%d / %d", math.ceil(d.Health), Balance.Dummy.MaxHP)
	end
	d.Model:SetAttribute("Health", d.Health)
end

local function setVisible(d: Dummy, visible: boolean)
	for _, part in d.Parts do
		part.Transparency = if visible then 0 else 0.85
		part.CanCollide = visible
	end
end

local function respawn(d: Dummy)
	d.Health = Balance.Dummy.MaxHP
	d.Alive = true
	d.LifeStartedAt = nil
	setVisible(d, true)
	updateBar(d)
end

local function hitFlash(d: Dummy)
	d.FlashToken += 1
	local myToken = d.FlashToken
	for _, part in d.Parts do
		part.Color = Color3.fromRGB(255, 90, 90)
	end
	task.delay(Balance.UI.HitFlashSeconds, function()
		if d.FlashToken == myToken and d.Model.Parent then
			for _, part in d.Parts do
				part.Color = d.BaseColors[part]
			end
		end
	end)
end

function DummyService:Init() end
function DummyService:Start() end

-- Register the dummy model inside a player's lab copy.
function DummyService:Create(owner: Player, model: Model): Dummy
	local d: Dummy = {
		Owner = owner,
		Model = model,
		Health = Balance.Dummy.MaxHP,
		Alive = true,
		LifeStartedAt = nil,
		Parts = {},
		BaseColors = {},
		FlashToken = 0,
	}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			table.insert(d.Parts, part)
			d.BaseColors[part] = part.Color
		end
	end
	model:SetAttribute("MaxHealth", Balance.Dummy.MaxHP)
	dummies[owner] = d
	respawn(d)
	return d
end

function DummyService:Remove(owner: Player)
	dummies[owner] = nil
end

function DummyService:Get(owner: Player): Dummy?
	return dummies[owner]
end

function DummyService:GetPosition(d: Dummy): Vector3
	return d.Model:GetPivot().Position
end

-- Half-width of the dummy on the ground plane (for range checks).
function DummyService:GetRadius(d: Dummy): number
	local _, size = d.Model:GetBoundingBox()
	return math.max(size.X, size.Z) / 2
end

-- Returns true if the hit landed.
function DummyService:ApplyDamage(d: Dummy, amount: number, attacker: Player?): boolean
	if not d.Alive or amount <= 0 or not d.Model.Parent then
		return false
	end
	d.LifeStartedAt = d.LifeStartedAt or os.clock()
	d.Health = math.max(0, d.Health - amount)
	updateBar(d)
	hitFlash(d)

	local head = d.Model:FindFirstChild("Head") :: BasePart?
	local popPos = if head then head.Position + Vector3.new(0, 1.5, 0) else DummyService:GetPosition(d)
	if d.Owner.Parent then
		RemoteService:FireClient(RemoteNames.Events.DamagePopup, d.Owner, popPos, amount, "hit")
	end

	if d.Health <= 0 then
		d.Alive = false
		local elapsed = os.clock() - (d.LifeStartedAt or os.clock())
		setVisible(d, false)
		if attacker then
			RemoteService:Notify(attacker, string.format("Dummy destroyed in %.1fs!", elapsed), "success")
		end
		print(string.format("[DummyService] %s's dummy destroyed in %.1fs", d.Owner.Name, elapsed))
		task.delay(Balance.Dummy.RespawnSeconds, function()
			if dummies[d.Owner] == d then
				respawn(d)
			end
		end)
	end
	return true
end

return DummyService
