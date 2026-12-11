--!strict
-- Biome hazards (Stage G). One meter per player (attribute HazardMeter, 0..Max), driven by the biome
-- they're standing in (Biomes.<biome>.Hazard). Tundra: FREEZING. It fills away from warmth (campfires,
-- generator huts), is worse in a blizzard, is reduced by cold-resistant genes, and slows your creature.
-- Everything is server-side; the client only draws the meter.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Biomes = require(ReplicatedStorage:WaitForChild("Shared").Config.Biomes)
local CreatureService = require(script.Parent.CreatureService)
local DataService = require(script.Parent.DataService)

local HazardService = {}

local meters: { [Player]: number } = {}

local function nearWarmth(root: BasePart, tag: string): boolean
	for _, part in CollectionService:GetTagged(tag) do
		if part:IsA("BasePart") then
			local radius = tonumber(part:GetAttribute("WarmthRadius")) or 20
			local d = (part.Position - root.Position) * Vector3.new(1, 0.4, 1)
			if d.Magnitude <= radius then
				return true
			end
		end
	end
	return false
end

-- Fraction of the fill removed by the genes on this player's active creature.
local function resistanceOf(player: Player, hazard: any): number
	local record = DataService:GetActiveCreature(player)
	if not record then
		return 0
	end
	local total = 0
	local seen: { [string]: boolean } = {}
	for _, id in record.Genes do
		if not seen[id] then
			seen[id] = true
			total += hazard.ResistGenes[id] or 0
		end
	end
	return math.min(total, hazard.MaxResist)
end

-- Slow (or restore) the player's creature walking speed.
local function applySlow(player: Player, slow: number)
	local c = CreatureService:GetActive(player)
	if not c or not c.Model.Parent then
		return
	end
	local base = c.Model:GetAttribute("BaseWalkSpeed")
	if not base then
		if slow <= 0 then
			return
		end
		base = c.Humanoid.WalkSpeed
		c.Model:SetAttribute("BaseWalkSpeed", base)
	end
	c.Humanoid.WalkSpeed = (base :: number) * (1 - slow)
	if slow <= 0 then
		c.Model:SetAttribute("BaseWalkSpeed", nil)
	end
end

local function segDist(px: number, pz: number, a: Vector3, b: Vector3): number
	local abx, abz = b.X - a.X, b.Z - a.Z
	local t = math.clamp(((px - a.X) * abx + (pz - a.Z) * abz) / (abx * abx + abz * abz), 0, 1)
	local cx, cz = a.X + abx * t, a.Z + abz * t
	return math.sqrt((px - cx) ^ 2 + (pz - cz) ^ 2)
end

-- Distance to the nearest lava edge (<= 0 means standing in it). Rivers + lakes from the biome config.
local function lavaDistance(biome: any, pos: Vector3): number
	local best = math.huge
	for _, river in biome.LavaRivers or {} do
		for i = 1, #river.Points - 1 do
			best = math.min(best, segDist(pos.X, pos.Z, river.Points[i], river.Points[i + 1]) - river.Width / 2 * 0.85)
		end
	end
	for _, lake in biome.LavaLakes or {} do
		best = math.min(best, math.sqrt((pos.X - lake.Center.X) ^ 2 + (pos.Z - lake.Center.Z) ^ 2) - lake.Radius * 0.9)
	end
	return best
end

local function hurt(player: Player, amount: number)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		humanoid:TakeDamage(amount)
	end
end

local function tick(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local biome = if root then Biomes.BiomeAt(root.Position) else nil
	local hazard = if biome then biome.Hazard else nil
	local meter = meters[player] or 0
	if not hazard or not root then
		-- out of any hazard biome: warm back up quickly
		if meter > 0 or player:GetAttribute("HazardId") ~= nil then
			meters[player] = 0
			player:SetAttribute("HazardMeter", 0)
			player:SetAttribute("HazardId", nil)
			player:SetAttribute("HazardWarm", nil)
			applySlow(player, 0)
		end
		return
	end
	local warm = false
	if biome.Underwater then
		local pc = CreatureService:GetActive(player)
		if pc and pc.Model.Parent then
			pc.Humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
		end
	end
	if hazard.Kind == "heat" then
		-- HEAT: lava burns, nearby lava cooks, ash storms add a little; otherwise you cool down.
		local d = lavaDistance(biome, root.Position)
		local fill = 0
		if d <= 0 then
			fill = hazard.InLavaFill
			hurt(player, hazard.InLavaDps * hazard.TickSeconds)
		elseif d < hazard.LavaRange then
			fill = hazard.NearLavaFill * (1 - d / hazard.LavaRange)
		end
		if workspace:GetAttribute(biome.Attr .. "Weather") == "Ashstorm" then
			fill += hazard.AshFill
		end
		if fill > 0 then
			meter += fill * (1 - resistanceOf(player, hazard)) * hazard.TickSeconds
		else
			meter -= hazard.RecoverPerSecond * hazard.TickSeconds
			warm = true -- "cooling down"
		end
		if meter >= hazard.Max then
			hurt(player, hazard.OverheatDps * hazard.TickSeconds)
		end
	elseif hazard.Kind == "toxin" then
		-- TOXIN: contaminated zones fill it (worse deeper in), toxic pools a lot; decon showers wash it off.
		local zone = Biomes.ZoneAt(biome, root.Position)
		local fill = if zone then (hazard.ZoneFill[zone.Name] or 0) else 0
		if workspace:GetAttribute(biome.Attr .. "Weather") == "Smog" then
			fill *= hazard.SmogMultiplier
		end
		for _, pool in biome.ToxicPools do
			if ((root.Position - pool.Center) * Vector3.new(1, 0, 1)).Magnitude <= pool.Radius then
				fill += hazard.PoolFill
				hurt(player, hazard.PoolDps * hazard.TickSeconds)
				break
			end
		end
		local washing = false
		for _, shower in CollectionService:GetTagged("DeconShower") do
			if shower:IsA("BasePart") and ((shower.Position - root.Position) * Vector3.new(1, 0.5, 1)).Magnitude <= (tonumber(shower:GetAttribute("Radius")) or 12) then
				washing = true
				break
			end
		end
		if washing then
			meter -= hazard.DeconRecover * hazard.TickSeconds
			warm = true -- "decontaminating"
		else
			meter += (fill * (1 - resistanceOf(player, hazard)) - hazard.NaturalRecover) * hazard.TickSeconds
		end
		if meter >= hazard.Max then
			hurt(player, hazard.OverheatDps * hazard.TickSeconds)
		end
	elseif hazard.Kind == "oxygen" then
		-- OXYGEN + PRESSURE: underwater the meter fills (faster when deep); air pockets / the base / the surface refill it.
		local inAir = root.Position.Y >= biome.SurfaceY - 2
		if not inAir then
			for _, pocket in CollectionService:GetTagged("AirPocket") do
				if pocket:IsA("BasePart") and (pocket.Position - root.Position).Magnitude <= (tonumber(pocket:GetAttribute("Radius")) or 12) then
					inAir = true
					break
				end
			end
		end
		if inAir then
			meter -= hazard.RecoverPerSecond * hazard.TickSeconds
			warm = true -- "breathing"
		else
			local depth = math.max(0, biome.SurfaceY - root.Position.Y)
			local rate = hazard.BreathFill + hazard.DepthFill * depth / 100
			if workspace:GetAttribute(biome.Attr .. "Weather") == "Surge" then
				rate *= hazard.SurgeFillMultiplier
			end
			meter += rate * (1 - resistanceOf(player, hazard)) * hazard.TickSeconds
		end
		if meter >= hazard.Max then
			hurt(player, hazard.OverheatDps * hazard.TickSeconds)
		end
	elseif nearWarmth(root, hazard.WarmthTag) then
		warm = true
		meter -= hazard.RecoverPerSecond * hazard.TickSeconds
	else
		local rate = hazard.FillPerSecond
		if workspace:GetAttribute(biome.Attr .. "Weather") == "Blizzard" then
			rate *= hazard.BlizzardFillMultiplier
		end
		meter += rate * (1 - resistanceOf(player, hazard)) * hazard.TickSeconds
	end
	meter = math.clamp(meter, 0, hazard.Max)
	meters[player] = meter
	player:SetAttribute("HazardId", hazard.Id)
	player:SetAttribute("HazardMeter", math.floor(meter * 10) / 10)
	player:SetAttribute("HazardWarm", warm)
	local slow = 0
	if meter >= hazard.SlowAbove then
		slow = hazard.SlowPercent * (if meter >= hazard.FreezeAt then 2 else 1)
	end
	applySlow(player, slow)
end

function HazardService:Init() end

function HazardService:Start()
	HazardService:StartVents()
	Players.PlayerRemoving:Connect(function(player)
		meters[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(tick, player)
				if not ok then
					warn("[HazardService] " .. tostring(err))
				end
			end
		end
	end)
	-- a fresh character (death, knockout, respawn) starts warm
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			meters[player] = 0
		end)
	end)
end

-- Vents: each tagged LavaVent part cycles Idle -> Warn (rumble) -> Erupt (burns anyone close) on its own timer.
local function runVent(part: BasePart, biome: any)
	local V = biome.Vents
	local rng = Random.new()
	task.wait(rng:NextNumber(0, V.CycleMax))
	while part.Parent do
		task.wait(rng:NextNumber(V.CycleMin, V.CycleMax))
		part:SetAttribute("State", "Warn")
		task.wait(V.WarnSeconds)
		part:SetAttribute("State", "Erupt")
		for _, player in Players:GetPlayers() do
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root and ((root.Position - part.Position) * Vector3.new(1, 0, 1)).Magnitude <= V.Radius then
				hurt(player, V.Damage)
				meters[player] = math.min(biome.Hazard.Max, (meters[player] or 0) + V.HeatAdd)
			end
		end
		task.wait(V.EruptSeconds)
		part:SetAttribute("State", "Idle")
	end
end

function HazardService:StartVents()
	for _, part in CollectionService:GetTagged("LavaVent") do
		if part:IsA("BasePart") then
			task.spawn(runVent, part, Biomes.Volcanic)
		end
	end
end

function HazardService:DebugSetMeter(player: Player, value: number)
	meters[player] = value
end

return HazardService
