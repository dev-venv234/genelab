--!strict
-- Containment breaches. Every 25-40 min (Balance.Breach) the Breach Creature smashes out of
-- the hall's central tank. Every player's creature in the hall fights it automatically.
-- Damage is tracked per player. Contain it within 5 min: everyone with >= 2% of its HP gets a
-- reward roll (chance at the breach-only gene) and the top 3 go on a banner. Otherwise it
-- escapes: no rewards, and the hall stays in alarm lighting for 30s.
-- Clients read workspace attributes: BreachState ("None"|"Active"|"Alarm"), BreachEndsAt,
-- BreachBossHP, BreachBossMaxHP; and player attribute BreachDamage.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Genes = require(Shared.Config.Genes)
local RemoteNames = require(Shared.RemoteNames)
local RemoteService = require(script.Parent.RemoteService)
local DataService = require(script.Parent.DataService)
local CreatureService = require(script.Parent.CreatureService)
local LabService = require(script.Parent.LabService)

local EventService = {}

type Boss = {
	Model: Model,
	Root: BasePart,
	Humanoid: Humanoid,
	MaxHP: number,
	HP: number,
	Alive: boolean,
	EndsAt: number,
	NextSlamAt: number,
	Damage: { [number]: { Name: string, Damage: number } }, -- by UserId
	Token: number,
}

local B = Balance.Breach
local boss: Boss? = nil
local state = "None"
local nextBreachAt = 0
local token = 0
local rng = Random.new()
local tank: Instance
local tankSaved: { [BasePart]: { Transparency: number, CanCollide: boolean } } = {}
local breachHealed: { [Model]: boolean } = {} -- creatures already boosted to battle HP this breach

local function inHall(p: Vector3): boolean
	local b = Balance.Hall.Bounds
	return p.X > b.MinX and p.X < b.MaxX and p.Z > b.MinZ and p.Z < b.MaxZ and p.Y < b.MaxY
end

local function setState(newState: string)
	state = newState
	workspace:SetAttribute("BreachState", newState)
end

------------------------------------------------------------------------
-- The tank
------------------------------------------------------------------------

local function shatterTank()
	table.clear(tankSaved)
	local glass = tank:FindFirstChild("Glass") :: BasePart?
	local silhouette = tank:FindFirstChild("Silhouette")
	local parts: { BasePart } = {}
	if glass then
		table.insert(parts, glass)
	end
	if silhouette then
		for _, p in silhouette:GetDescendants() do
			if p:IsA("BasePart") then
				table.insert(parts, p)
			end
		end
	end
	for _, p in parts do
		tankSaved[p] = { Transparency = p.Transparency, CanCollide = p.CanCollide }
		p.Transparency = 1
		p.CanCollide = false
	end
	-- glass shards flying out
	if glass then
		for _ = 1, 16 do
			local shard = Instance.new("Part")
			shard.Name = "GlassShard"
			shard.Size = Vector3.new(rng:NextNumber(1, 3), rng:NextNumber(2, 5), 0.3)
			shard.Material = Enum.Material.Glass
			shard.Color = glass.Color
			shard.Transparency = 0.4
			shard.CanCollide = false
			local a = rng:NextNumber(0, math.pi * 2)
			shard.CFrame = CFrame.new(glass.Position + Vector3.new(math.cos(a) * 19, rng:NextNumber(-20, 20), math.sin(a) * 19))
			shard.AssemblyLinearVelocity = Vector3.new(math.cos(a), 0.6, math.sin(a)) * rng:NextNumber(30, 60)
			shard.Parent = workspace
			game:GetService("Debris"):AddItem(shard, 4)
		end
	end
end

local function repairTank()
	for p, saved in tankSaved do
		if p.Parent then
			p.Transparency = saved.Transparency
			p.CanCollide = saved.CanCollide
		end
	end
	table.clear(tankSaved)
end

------------------------------------------------------------------------
-- The Breach Creature
------------------------------------------------------------------------

local function buildBoss(position: Vector3, hp: number): Boss
	local model = Instance.new("Model")
	model.Name = "BreachCreature"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local BLACK = Color3.fromRGB(14, 12, 18)
	local legLen = 10
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(14, 18, 10)
	root.Color = BLACK
	root.Material = Enum.Material.SmoothPlastic
	root.CFrame = CFrame.new(position + Vector3.new(0, legLen + 9, 0))
	root.Parent = model
	model.PrimaryPart = root
	local function limb(name: string, size: Vector3, offset: CFrame, color: Color3?, neon: boolean?)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color or BLACK
		p.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.Massless = true
		p.CFrame = root.CFrame * offset
		local w = Instance.new("WeldConstraint")
		w.Part0 = root
		w.Part1 = p
		w.Parent = p
		p.Parent = model
		return p
	end
	local head = limb("Head", Vector3.new(8, 7, 8), CFrame.new(0, 12, -2))
	limb("Jaw", Vector3.new(7, 2, 5), CFrame.new(0, 8, -5.5))
	limb("EyeL", Vector3.new(1.4, 0.9, 0.5), CFrame.new(-2, 13, -6.2), Color3.fromRGB(255, 40, 40), true)
	limb("EyeR", Vector3.new(1.4, 0.9, 0.5), CFrame.new(2, 13, -6.2), Color3.fromRGB(255, 40, 40), true)
	for _, sx in { -1, 1 } do
		limb("Arm", Vector3.new(4, 16, 4), CFrame.new(sx * 10, 0, -1) * CFrame.Angles(0, 0, math.rad(sx * 18)))
		limb("Claw", Vector3.new(2, 5, 2), CFrame.new(sx * 13, -9, -3))
		limb("Leg", Vector3.new(5, legLen + 1, 5), CFrame.new(sx * 4, -9 - legLen / 2, 0))
		limb("Spine", Vector3.new(1.5, 6, 1.5), CFrame.new(sx * 3, 11, 5) * CFrame.Angles(math.rad(-25), 0, 0))
	end
	limb("CoreGlow", Vector3.new(3, 3, 3), CFrame.new(0, 2, -5.2), Color3.fromRGB(255, 50, 60), true)
	local humanoid = Instance.new("Humanoid")
	humanoid.HipHeight = legLen
	humanoid.WalkSpeed = B.WalkSpeed
	humanoid.MaxHealth = 1e6
	humanoid.Health = 1e6
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	humanoid.Parent = model
	-- name + HP bar above its head
	local gui = Instance.new("BillboardGui")
	gui.Name = "BossTag"
	gui.Size = UDim2.fromOffset(320, 44)
	gui.StudsOffset = Vector3.new(0, 7, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 400
	gui.Adornee = head
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 22)
	title.Font = Enum.Font.BuilderSansBold
	title.TextSize = 22
	title.TextColor3 = Color3.fromRGB(255, 80, 80)
	title.TextStrokeTransparency = 0.3
	title.Text = "BREACH CREATURE"
	title.Parent = gui
	local back = Instance.new("Frame")
	back.Position = UDim2.fromOffset(10, 26)
	back.Size = UDim2.new(1, -20, 0, 14)
	back.BackgroundColor3 = Color3.fromRGB(30, 20, 24)
	back.BorderSizePixel = 0
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(230, 40, 50)
	fill.BorderSizePixel = 0
	fill.Parent = back
	gui.Parent = head
	model:SetAttribute("OwnerUserId", -2)
	model.Parent = workspace
	root:SetNetworkOwner(nil)
	return {
		Model = model,
		Root = root,
		Humanoid = humanoid,
		MaxHP = hp,
		HP = hp,
		Alive = true,
		EndsAt = 0,
		NextSlamAt = 0,
		Damage = {},
		Token = 0,
	}
end

local function updateBossHP(b: Boss)
	workspace:SetAttribute("BreachBossHP", math.max(0, math.ceil(b.HP)))
	workspace:SetAttribute("BreachBossMaxHP", b.MaxHP)
	local fill = b.Model:FindFirstChild("Fill", true) :: Frame?
	if fill then
		fill.Size = UDim2.fromScale(math.clamp(b.HP / b.MaxHP, 0, 1), 1)
	end
end

-- Weighted gene from Balance.Breach.RewardRarities (never the breach-only gene).
local function rewardGene(): string
	local pool: { { Id: string, Weight: number } } = {}
	local total = 0
	for id, gene in Genes do
		local w = (B.RewardRarities :: any)[gene.Rarity]
		if w and gene.Rarity ~= "Breach" then
			local count = 0
			for _, g in Genes do
				if g.Rarity == gene.Rarity then
					count += 1
				end
			end
			table.insert(pool, { Id = id, Weight = w / count })
			total += w / count
		end
	end
	table.sort(pool, function(a, b)
		return a.Id < b.Id
	end)
	local roll = rng:NextNumber(0, total)
	for _, e in pool do
		roll -= e.Weight
		if roll <= 0 then
			return e.Id
		end
	end
	return pool[#pool].Id
end

local function healAllNormal()
	for model in breachHealed do
		for _, player in Players:GetPlayers() do
			local c = CreatureService:GetActive(player)
			if c and c.Model == model and c.State ~= "Battle" and not player:GetAttribute("InWild") then
				CreatureService:Heal(c)
			end
		end
	end
	table.clear(breachHealed)
end

local function scheduleNext()
	nextBreachAt = os.clock() + rng:NextNumber(B.IntervalMin, B.IntervalMax)
end

local function finish(contained: boolean)
	local b = boss
	if not b or not b.Alive then
		return
	end
	b.Alive = false
	boss = nil
	CreatureService.BreachTarget = nil
	b.Model:Destroy()
	healAllNormal()

	-- contributions, highest first
	local list = {}
	for userId, entry in b.Damage do
		table.insert(list, { UserId = userId, Name = entry.Name, Damage = entry.Damage, Percent = entry.Damage / b.MaxHP })
	end
	table.sort(list, function(x, y)
		return x.Damage > y.Damage
	end)
	local top = {}
	for i = 1, math.min(3, #list) do
		table.insert(top, { Name = list[i].Name, Damage = math.floor(list[i].Damage), Percent = math.floor(list[i].Percent * 1000 + 0.5) / 10 })
	end

	if contained then
		print(string.format("[EventService] Breach CONTAINED. Top: %s", if top[1] then top[1].Name else "nobody"))
		for _, entry in list do
			local player = Players:GetPlayerByUserId(entry.UserId)
			local profile = player and DataService:Get(player)
			if player and profile then
				if entry.Percent >= B.MinContribution then
					local geneId = if rng:NextNumber() < B.ExclusiveGeneChance then B.ExclusiveGeneId else rewardGene()
					profile.Biomass += B.RewardBiomass
					profile.Genes[geneId] = (profile.Genes[geneId] or 0) + 1
					DataService:Sync(player)
					task.spawn(function()
						DataService:Save(player, false)
					end)
					local gene = Genes[geneId]
					RemoteService:Notify(player, string.format("Breach reward: +%d Biomass, +1 %s (%s)%s", B.RewardBiomass, gene.Name, gene.Rarity,
						if geneId == B.ExclusiveGeneId then " - EXCLUSIVE!" else ""), "success")
				else
					RemoteService:Notify(player, string.format("You dealt %.1f%% - you need %d%% for a reward roll.", entry.Percent * 100, math.floor(B.MinContribution * 100)), "info")
				end
			end
		end
		RemoteService:FireAllClients(RemoteNames.Events.BreachResult, { Contained = true, Top = top })
		setState("None")
		repairTank()
	else
		print("[EventService] Breach creature ESCAPED.")
		RemoteService:FireAllClients(RemoteNames.Events.BreachResult, { Contained = false, Top = top })
		setState("Alarm")
		task.delay(B.AlarmAfterEscapeSeconds, function()
			if state == "Alarm" then
				setState("None")
				repairTank()
			end
		end)
	end
	scheduleNext()
end

local function onHit(owner: Player, damage: number)
	local b = boss
	if not b or not b.Alive or damage <= 0 then
		return
	end
	b.HP -= damage
	local entry = b.Damage[owner.UserId]
	if not entry then
		entry = { Name = owner.DisplayName, Damage = 0 }
		b.Damage[owner.UserId] = entry
	end
	entry.Damage += damage
	owner:SetAttribute("BreachDamage", math.floor(entry.Damage))
	local head = b.Model:FindFirstChild("Head") :: BasePart?
	if head and owner.Parent then
		RemoteService:FireClient(RemoteNames.Events.DamagePopup, owner, head.Position + Vector3.new(rng:NextNumber(-4, 4), 4, 0), damage, "hit")
	end
	updateBossHP(b)
	if b.HP <= 0 then
		finish(true)
	end
end

-- Telegraphed ground slam: red ring, then damage to every creature inside it.
local function slam(b: Boss)
	local center = Vector3.new(b.Root.Position.X, 0.2, b.Root.Position.Z)
	local ring = Instance.new("Part")
	ring.Name = "SlamWarning"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(255, 40, 40)
	ring.Transparency = 0.6
	ring.Size = Vector3.new(0.2, B.SlamRadius * 2, B.SlamRadius * 2)
	ring.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = workspace
	TweenService:Create(ring, TweenInfo.new(B.SlamWindup), { Transparency = 0.1 }):Play()
	local myToken = b.Token
	task.delay(B.SlamWindup, function()
		ring:Destroy()
		if not b.Alive or b.Token ~= myToken then
			return
		end
		for _, player in Players:GetPlayers() do
			local c = CreatureService:GetActive(player)
			if c and c.Model.Parent and c.State ~= "Battle" and c.Humanoid.Health > 0 then
				local d = Vector3.new(c.Root.Position.X - center.X, 0, c.Root.Position.Z - center.Z).Magnitude - c.BodyRadius
				if d <= B.SlamRadius then
					c.Humanoid.Health = math.max(0, c.Humanoid.Health - B.SlamDamage)
					RemoteService:FireClient(RemoteNames.Events.DamagePopup, player, c.Root.Position + Vector3.new(0, 4, 0), B.SlamDamage, "slam")
					if c.Humanoid.Health <= 0 then
						RemoteService:Notify(player, string.format("%s was knocked out by the Breach Creature! It must rest %ds in your Incubator.", c.Record.Name, B.KnockoutRestSeconds), "error")
						task.spawn(function()
							LabService:StartRecovery(player, B.KnockoutRestSeconds)
						end)
					end
				end
			end
		end
	end)
end

local function thinkBoss()
	local b = boss
	if not b or not b.Alive then
		return
	end
	if os.clock() >= b.EndsAt then
		finish(false)
		return
	end
	-- creatures in the hall get battle HP once per breach
	local nearest: BasePart? = nil
	local nearestDist = math.huge
	for _, player in Players:GetPlayers() do
		local c = CreatureService:GetActive(player)
		if c and c.Model.Parent and c.State ~= "Battle" and c.Humanoid.Health > 0 and inHall(c.Root.Position) then
			if not breachHealed[c.Model] then
				breachHealed[c.Model] = true
				CreatureService:Heal(c, Balance.Battle.HealthMultiplier)
			end
			local d = (c.Root.Position - b.Root.Position).Magnitude
			if d < nearestDist then
				nearest, nearestDist = c.Root, d
			end
		end
	end
	if nearest then
		b.Humanoid:MoveTo(Vector3.new(nearest.Position.X, 0, nearest.Position.Z))
	else
		-- nobody to fight: prowl around the tank
		if rng:NextNumber() < 0.05 then
			local glass = tank:FindFirstChild("Glass") :: BasePart?
			local c = if glass then glass.Position else Vector3.new(0, 0, 370)
			local r = B.ProwlRadius or 80
			b.Humanoid:MoveTo(Vector3.new(c.X + rng:NextNumber(-r, r), 0, c.Z + rng:NextNumber(-r, r)))
		end
	end
	if os.clock() >= b.NextSlamAt and nearest and nearestDist < B.SlamRadius + 15 then
		b.NextSlamAt = os.clock() + B.SlamInterval
		slam(b)
	end
end

------------------------------------------------------------------------
-- Public
------------------------------------------------------------------------

function EventService:StartBreach(): boolean
	if state ~= "None" then
		return false
	end
	local count = math.max(1, #Players:GetPlayers())
	local hp = math.floor(B.BaseHP * (1 + B.HPPerExtraPlayer * (count - 1)))
	token += 1
	shatterTank()
	local glass = tank:FindFirstChild("Glass") :: BasePart?
	local center = if glass then Vector3.new(glass.Position.X, 0, glass.Position.Z) else Vector3.new(0, 0, 55)
	local b = buildBoss(center, hp)
	b.Token = token
	b.EndsAt = os.clock() + B.DurationSeconds
	b.NextSlamAt = os.clock() + B.SlamInterval
	boss = b
	for _, p in Players:GetPlayers() do
		p:SetAttribute("BreachDamage", 0)
	end
	CreatureService.BreachTarget = {
		Root = b.Root,
		Radius = 7,
		IsAlive = function()
			return b.Alive
		end,
		OnHit = onHit,
	}
	workspace:SetAttribute("BreachEndsAt", workspace:GetServerTimeNow() + B.DurationSeconds)
	updateBossHP(b)
	setState("Active")
	print(string.format("[EventService] CONTAINMENT BREACH! Boss HP %d (%d players)", hp, count))
	return true
end

-- DEBUG/test: set the boss's remaining HP.
function EventService:DebugSetBossHP(hp: number): boolean
	local b = boss
	if not b then
		return false
	end
	b.HP = math.max(1, hp)
	updateBossHP(b)
	return true
end

function EventService:DebugEndsIn(seconds: number): boolean
	local b = boss
	if not b then
		return false
	end
	b.EndsAt = os.clock() + seconds
	workspace:SetAttribute("BreachEndsAt", workspace:GetServerTimeNow() + seconds)
	return true
end

function EventService:Init()
	tank = workspace:WaitForChild("Hall"):WaitForChild("ContainmentTank")
	setState("None")
end

function EventService:Start()
	scheduleNext()
	task.spawn(function()
		while true do
			task.wait(0.25)
			if state == "None" and os.clock() >= nextBreachAt then
				EventService:StartBreach()
			end
			local ok, err = pcall(thinkBoss)
			if not ok then
				warn("[EventService] boss error: " .. tostring(err))
			end
		end
	end)
end

return EventService
