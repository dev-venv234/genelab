--!strict
-- The Wild: jungle past the Jungle Gate, four depth zones (Config/Biomes: Biomes.Jungle).
--  * Stage E: the Heart's boss (exclusive gene, long respawn), landmark discovery (saved),
--    and the shared weather cycle (workspace attribute JungleWeather = "Clear" | "Rain").
--  * Gene Samples: glowing pickups, gene drawn from the zone's rarity pool, respawn in 3-5 min.
--  * Wild creatures: NPCs that wander and aggro on players' creatures. Fights use the normal
--    combat engine (BattleService:StartWild). Losing = knockout: back to the lab, 60s rest.
--  * C toggles control between the player and their creature (autopilot when not controlling).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Biomes = require(Shared.Config.Biomes)
local Genes = require(Shared.Config.Genes)
local Types = require(Shared.Types)
local RemoteNames = require(Shared.RemoteNames)
local RemoteService = require(script.Parent.RemoteService)
local DataService = require(script.Parent.DataService)
local CreatureService = require(script.Parent.CreatureService)
local BattleService = require(script.Parent.BattleService)
local LabService = require(script.Parent.LabService)
local HallService = require(script.Parent.HallService)

local WildService = {}

type Zone = typeof(Biomes.Jungle.Zones[1])
type Mob = {
	Creature: CreatureService.Creature,
	Zone: Zone,
	Home: Vector3,
	NextWander: number,
	Engaged: Player?,
	Boss: boolean?,
	Stat: number, -- HP + damage scale
}

local W = Balance.Wild
local bossMobs: { [string]: Mob } = {} -- [biomeId] = the living boss
local mobs: { Mob } = {}
local samplesFolder: Folder
local creaturesFolder: Folder
local rng = Random.new()

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

local function zoneAt(p: Vector3): Zone?
	local biome = Biomes.BiomeAt(p)
	return if biome then Biomes.ZoneAt(biome, p) else nil
end

local function zoneNamed(biome: any, name: string): Zone?
	for _, zone in biome.Zones do
		if zone.Name == name then
			return zone
		end
	end
	return nil
end

-- Weighted random gene from a zone's rarity pool. Core genes (no Biome) drop everywhere;
-- a biome gene only drops in zones whose BiomeId matches. Boss-only genes (Apex) never drop here.
local function geneAllowed(gene: any, zone: Zone): boolean
	if gene.Rarity == "Apex" or gene.Rarity == "Breach" then
		return false
	end
	return gene.Biome == nil or gene.Biome == (zone :: any).BiomeId
end

local function pickGene(zone: Zone): string
	local pool: { { Id: string, Weight: number } } = {}
	local total = 0
	local perRarity: { [string]: number } = {}
	for _, g in Genes do
		if geneAllowed(g, zone) then
			perRarity[g.Rarity] = (perRarity[g.Rarity] or 0) + 1
		end
	end
	for id, gene in Genes do
		local w = (zone.Rarities :: any)[gene.Rarity]
		if w and w > 0 and geneAllowed(gene, zone) then
			local weight = w / perRarity[gene.Rarity] -- split the rarity's weight evenly between its genes
			table.insert(pool, { Id = id, Weight = weight })
			total += weight
		end
	end
	table.sort(pool, function(x, y)
		return x.Id < y.Id
	end)
	local roll = rng:NextNumber(0, total)
	for _, entry in pool do
		roll -= entry.Weight
		if roll <= 0 then
			return entry.Id
		end
	end
	return pool[#pool].Id
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

local function groundHit(x: number, z: number, ceiling: number, underwater: boolean?): RaycastResult?
	rayParams.FilterDescendantsInstances = { workspace.Terrain }
	rayParams.IgnoreWater = underwater == true
	return workspace:Raycast(Vector3.new(x, ceiling - 5, z), Vector3.new(0, -400, 0), rayParams)
end

local function groundAt(x: number, z: number, ceiling: number, underwater: boolean?): number
	local hit = groundHit(x, z, ceiling, underwater)
	return if hit then hit.Position.Y else 0
end

-- A walkable spot in the zone: dry, not too steep, inside the playable area.
local function randomPoint(zone: Zone): Vector3
	local fallback: Vector3? = nil
	local b = (zone :: any).Biome.Bounds
	local mid = (b.MinX + b.MaxX) / 2
	local half = (b.MaxX - b.MinX) / 2 - 50
	for _ = 1, 16 do
		local x = mid + rng:NextNumber(-half, half)
		local z = rng:NextNumber(zone.ZEnd + 12, zone.ZStart - 12)
		local hit = groundHit(x, z, b.Ceiling, (zone :: any).Biome.Underwater)
		if hit then
			fallback = fallback or hit.Position
			if hit.Material ~= Enum.Material.Water and hit.Normal.Y > 0.75 then
				return hit.Position
			end
		end
	end
	return fallback or Vector3.new(mid, groundAt(mid, zone.ZStart - 20, b.Ceiling, (zone :: any).Biome.Underwater), zone.ZStart - 20)
end

local function give(player: Player, geneId: string, why: string)
	local profile = DataService:Get(player)
	if not profile then
		return
	end
	profile.Genes[geneId] = (profile.Genes[geneId] or 0) + 1
	DataService:Sync(player)
	local gene = Genes[geneId]
	RemoteService:Notify(player, string.format("+1 %s (%s) - %s", gene.Name, gene.Rarity, why), "success")
end

------------------------------------------------------------------------
-- Gene samples
------------------------------------------------------------------------

local function placeSample(sample: BasePart, zone: Zone)
	local geneId = pickGene(zone)
	local gene = Genes[geneId]
	local color = (Balance.Rarities :: any)[gene.Rarity] or Color3.new(1, 1, 1)
	local p = randomPoint(zone)
	sample.Position = p + Vector3.new(0, 2, 0)
	sample.Color = color
	sample.Transparency = 0.1
	sample:SetAttribute("GeneId", geneId)
	sample:SetAttribute("Available", true)
	local light = sample:FindFirstChildOfClass("PointLight")
	if light then
		light.Color = color
		light.Enabled = true
	end
	local prompt = sample:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.ObjectText = gene.Rarity .. " Gene Sample"
		prompt.Enabled = true
	end
end

local function createSample(zone: Zone)
	local sample = Instance.new("Part")
	sample.Name = "GeneSample"
	sample.Shape = Enum.PartType.Ball
	sample.Size = Vector3.new(1.8, 1.8, 1.8)
	sample.Material = Enum.Material.Neon
	sample.Anchored = true
	sample.CanCollide = false
	sample:SetAttribute("Zone", zone.Name)
	local light = Instance.new("PointLight")
	light.Range = 12
	light.Brightness = 2
	light.Parent = sample
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Collect Gene Sample"
	prompt.HoldDuration = W.SampleHoldDuration
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = sample
	prompt.Triggered:Connect(function(player: Player)
		if sample:GetAttribute("Available") ~= true then
			return
		end
		sample:SetAttribute("Available", false) -- first come, first served (no double pickup)
		local geneId = sample:GetAttribute("GeneId") :: string
		give(player, geneId, "gene sample")
		sample.Transparency = 1
		prompt.Enabled = false
		light.Enabled = false
		task.delay(rng:NextNumber(W.SampleRespawnMin, W.SampleRespawnMax), function()
			if sample.Parent then
				placeSample(sample, zone)
			end
		end)
	end)
	sample.Parent = samplesFolder
	placeSample(sample, zone)
end

------------------------------------------------------------------------
-- Wild creatures
------------------------------------------------------------------------

local spawnMob: (zone: Zone) -> ()
local releaseControl: (player: Player) -> ()

local function healMob(mob: Mob)
	CreatureService:Heal(mob.Creature, Balance.Battle.HealthMultiplier * mob.Stat)
end

local spawnBoss: (biome: any) -> ()

local function knockOut(player: Player)
	local record = DataService:GetActiveCreature(player)
	RemoteService:Notify(player, string.format("%s was knocked out! It must rest %ds in your Incubator.",
		if record then record.Name else "Your specimen", W.KnockoutRestSeconds), "error")
	releaseControl(player)
	player:SetAttribute("InWild", false)
	HallService:SendToLab(player)
	LabService:StartRecovery(player, W.KnockoutRestSeconds)
end

local function onEncounterEnd(mob: Mob, player: Player, playerWon: boolean, reason: string)
	mob.Engaged = nil
	if reason == "Knockout" and playerWon and mob.Boss then
		-- The Heart's boss is down: big reward + the exclusive gene, then a long respawn.
		local index = table.find(mobs, mob)
		if index then
			table.remove(mobs, index)
		end
		mob.Creature.Model:Destroy()
		local biome = (mob.Zone :: any).Biome
		bossMobs[biome.Id] = nil
		local boss = biome.Boss
		workspace:SetAttribute(biome.Attr .. "BossAlive", false)
		workspace:SetAttribute(biome.Attr .. "BossRespawnAt", workspace:GetServerTimeNow() + boss.RespawnSeconds)
		if player.Parent then
			local profile = DataService:Get(player)
			if profile then
				profile.Biomass += boss.KillBiomass
				DataService:Sync(player)
			end
			RemoteService:Notify(player, string.format("You defeated the %s! +%d Biomass", boss.Name, boss.KillBiomass), "success")
			if rng:NextNumber() < boss.ExclusiveGeneChance then
				give(player, boss.ExclusiveGeneId, "torn from the " .. boss.Name)
			end
			task.spawn(function()
				DataService:Save(player, false) -- exclusive reward: save right away
			end)
		end
		for _, p in Players:GetPlayers() do
			if p ~= player and p:GetAttribute("WildBiome") == biome.Id then
				RemoteService:Notify(p, player.DisplayName .. " defeated the " .. boss.Name .. "!", "info")
			end
		end
		task.delay(boss.RespawnSeconds, function()
			spawnBoss(biome)
		end)
		return
	end
	if reason == "Knockout" and playerWon then
		-- The wild creature is beaten: rewards, then it respawns somewhere in its zone later.
		local index = table.find(mobs, mob)
		if index then
			table.remove(mobs, index)
		end
		mob.Creature.Model:Destroy()
		if player.Parent then
			local profile = DataService:Get(player)
			if profile then
				profile.Biomass += mob.Zone.KillBiomass
				DataService:Sync(player)
			end
			RemoteService:Notify(player, string.format("Wild specimen defeated! +%d Biomass", mob.Zone.KillBiomass), "success")
			if rng:NextNumber() < W.GeneDropChance then
				give(player, pickGene(mob.Zone), "dropped by the wild specimen")
			end
		end
		task.delay(W.CreatureRespawnSeconds, function()
			spawnMob(mob.Zone)
		end)
		return
	end
	healMob(mob)
	mob.Creature.Humanoid:MoveTo(mob.Home)
	mob.NextWander = os.clock() + W.WanderInterval
	if reason == "Knockout" and player.Parent then
		knockOut(player)
	elseif reason == "Escaped" and player.Parent then
		RemoteService:Notify(player, "You got away.", "info")
	end
end

spawnMob = function(zone: Zone)
	local genes = {}
	for _ = 1, zone.CreatureGenes do
		table.insert(genes, pickGene(zone))
	end
	local record: Types.CreatureRecord = {
		Id = HttpService:GenerateGUID(false),
		Name = "Feral Specimen (" .. zone.Name .. ")",
		Genes = genes,
		MutationId = nil,
		Wins = 0,
		Losses = 0,
	}
	local c = CreatureService:Build(record)
	c.State = "Battle" -- never driven by the lab follow-AI
	if (zone :: any).Biome.Underwater then
		c.Humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false) -- walk the sea floor, don't float
	end
	local stats = table.clone(c.Stats) :: any
	stats.Damage = math.floor(stats.Damage * zone.StatMultiplier * 10 + 0.5) / 10
	c.Stats = stats
	c.Model:SetAttribute("OwnerUserId", -1)
	c.Model:SetAttribute("Wild", zone.Name)
	local home = randomPoint(zone)
	CreatureService:PlaceAt(c, CFrame.new(home) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	c.Model.Parent = creaturesFolder
	c.Root:SetNetworkOwner(nil)
	local mob: Mob = { Creature = c, Zone = zone, Home = home, NextWander = os.clock() + rng:NextNumber(0, W.WanderInterval), Engaged = nil, Stat = zone.StatMultiplier }
	healMob(mob)
	table.insert(mobs, mob)
end

-- The Heart's boss: a huge wild specimen that stays near its lair.
spawnBoss = function(biome: any)
	local boss = biome.Boss
	local zone = zoneNamed(biome, boss.Zone)
	if not zone or bossMobs[biome.Id] then
		return
	end
	local record: Types.CreatureRecord = {
		Id = HttpService:GenerateGUID(false),
		Name = boss.Name,
		Genes = table.clone(boss.Genes),
		MutationId = nil,
		Wins = 0,
		Losses = 0,
	}
	local c = CreatureService:Build(record)
	c.State = "Battle"
	if biome.Underwater then
		c.Humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
	end
	local stats = table.clone(c.Stats) :: any
	stats.Damage = math.floor(stats.Damage * boss.StatMultiplier * 10 + 0.5) / 10
	c.Stats = stats
	c.Model:SetAttribute("OwnerUserId", -1)
	c.Model:SetAttribute("Wild", zone.Name)
	c.Model:SetAttribute("Boss", true)
	c.Model:ScaleTo(boss.ModelScale)
	local home = Vector3.new(boss.Lair.X, groundAt(boss.Lair.X, boss.Lair.Z, biome.Bounds.Ceiling, biome.Underwater), boss.Lair.Z)
	CreatureService:PlaceAt(c, CFrame.new(home + Vector3.new(0, 2, 0)))
	c.Model.Parent = creaturesFolder
	c.Root:SetNetworkOwner(nil)
	local mob: Mob = { Creature = c, Zone = zone, Home = home, NextWander = os.clock() + W.WanderInterval, Engaged = nil, Boss = true, Stat = boss.StatMultiplier }
	healMob(mob)
	table.insert(mobs, mob)
	bossMobs[biome.Id] = mob
	workspace:SetAttribute(biome.Attr .. "BossAlive", true)
	workspace:SetAttribute(biome.Attr .. "BossRespawnAt", nil)
end

local function engage(mob: Mob, player: Player)
	local ok = BattleService:StartWild(player, mob.Creature, function(playerWon: boolean, reason: string)
		onEncounterEnd(mob, player, playerWon, reason)
	end)
	if ok then
		mob.Engaged = player
		RemoteService:Notify(player, "A wild specimen attacks! (Press C to take control)", "error")
	end
end

local function thinkMobs()
	local now = os.clock()
	-- creatures that can be attacked right now
	local targets: { { Player: Player, Root: BasePart } } = {}
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("InWild") and not BattleService:IsBusy(player) and not LabService:IsRecovering(player) then
			local c = CreatureService:GetActive(player)
			if c and c.Model.Parent and c.State ~= "Battle" and c.Humanoid.Health > 0 then
				table.insert(targets, { Player = player, Root = c.Root })
			end
		end
	end
	for _, mob in table.clone(mobs) do
		if mob.Engaged or not mob.Creature.Model.Parent then
			continue
		end
		local root = mob.Creature.Root
		local best: Player? = nil
		local bestDist = if mob.Boss then (mob.Zone :: any).Biome.Boss.AggroRadius else W.AggroRadius
		for _, target in targets do
			local d = (target.Root.Position - root.Position).Magnitude
			if d <= bestDist then
				best, bestDist = target.Player, d
			end
		end
		if best then
			engage(mob, best)
			-- this player is now busy; stop other mobs piling on
			for i = #targets, 1, -1 do
				if targets[i].Player == best then
					table.remove(targets, i)
				end
			end
		elseif now >= mob.NextWander then
			mob.NextWander = now + W.WanderInterval * rng:NextNumber(0.5, 1.5)
			local radius = if mob.Boss then (mob.Zone :: any).Biome.Boss.LeashRadius else W.WanderRadius
			local offset = Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)) * radius
			mob.Creature.Humanoid:MoveTo(mob.Home + offset)
		end
	end
end

------------------------------------------------------------------------
-- Control toggle + wild presence
------------------------------------------------------------------------

local function setControl(player: Player, on: boolean)
	player:SetAttribute("ControllingCreature", on)
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		hrp.Anchored = on -- you stand still while driving your creature
	end
	local c = CreatureService:GetActive(player)
	if c and c.Model.Parent then
		c.Model:SetAttribute("PlayerControlled", on)
		c.Moving = false
		if c.Root:CanSetNetworkOwnership() then
			c.Root:SetNetworkOwner(if on then player else nil)
		end
	end
	BattleService:SetAutoPilot(player, not on)
end

releaseControl = function(player: Player)
	if player:GetAttribute("ControllingCreature") then
		setControl(player, false)
	end
end

local function toggleControl(player: Player): (boolean, any)
	if not player:GetAttribute("InWild") then
		return false, "You can only control your creature in the wild."
	end
	local c = CreatureService:GetActive(player)
	if not c or not c.Model.Parent then
		return false, "You don't have an active specimen with you."
	end
	local on = player:GetAttribute("ControllingCreature") ~= true
	setControl(player, on)
	return true, on
end

local function updatePresence()
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not hrp then
			continue
		end
		local p = hrp.Position
		local biomeHere = Biomes.BiomeAt(p)
		local inWild = biomeHere ~= nil
		local was = player:GetAttribute("InWild") == true
		local biomeName = if biomeHere then biomeHere.Id else ""
		if player:GetAttribute("WildBiome") ~= biomeName then
			player:SetAttribute("WildBiome", biomeName)
		end
		if inWild ~= was then
			player:SetAttribute("InWild", inWild)
			local c = CreatureService:GetActive(player)
			if inWild then
				if c and c.State ~= "Battle" then
					CreatureService:Heal(c, Balance.Battle.HealthMultiplier) -- wild fights use battle HP
				end
				RemoteService:Notify(player, "You entered " .. (biomeHere :: any).Name .. ". Press C to control your specimen.", "info")
			else
				releaseControl(player)
				BattleService:EndWild(player, "Escaped")
				if c and c.State ~= "Battle" and not LabService:IsRecovering(player) then
					CreatureService:Heal(c) -- back to normal HP outside the wild
				end
			end
		end
		local zone = if inWild then zoneAt(p) else nil
		local zoneName = if zone then zone.Name else ""
		if player:GetAttribute("WildZone") ~= zoneName then
			player:SetAttribute("WildZone", zoneName)
		end
	end
end

------------------------------------------------------------------------
-- Landmarks + weather
------------------------------------------------------------------------

local function checkLandmarks()
	for _, player in Players:GetPlayers() do
		if not player:GetAttribute("InWild") then
			continue
		end
		local profile = DataService:Get(player)
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not profile or not hrp then
			continue
		end
		local pos = hrp.Position * Vector3.new(1, 0, 1)
		local biome = Biomes.BiomeAt(hrp.Position)
		if not biome then
			continue
		end
		for _, lm in biome.Landmarks do
			if not profile.Landmarks[lm.Id] and (lm.Position * Vector3.new(1, 0, 1) - pos).Magnitude <= lm.Radius then
				profile.Landmarks[lm.Id] = true
				DataService:Sync(player)
				local found = 0
				for _, other in biome.Landmarks do
					if profile.Landmarks[other.Id] then
						found += 1
					end
				end
				RemoteService:Notify(player, string.format("Landmark discovered: %s  (%d/%d)", lm.Name, found, #biome.Landmarks), "success")
			end
		end
	end
end

local weatherOverride: { [string]: string? } = {}
local function stormStateOf(biome: any): string
	return if biome.Id == "tundra" then "Blizzard" elseif biome.Id == "volcanic" then "Ashstorm" elseif biome.Id == "ocean" then "Surge" elseif biome.Id == "toxic" then "Smog" else "Rain"
end

local function setWeather(biome: any, state: string)
	workspace:SetAttribute(biome.Attr .. "Weather", state)
	workspace:SetAttribute(biome.Attr .. "WeatherSince", workspace:GetServerTimeNow())
end

-- One shared cycle per biome: Clear <-> storm (Rain in the Jungle, Blizzard in the Tundra).
local function runWeather(biome: any)
	local storm = stormStateOf(biome)
	setWeather(biome, "Clear")
	while true do
		local w = biome.Weather
		local state = workspace:GetAttribute(biome.Attr .. "Weather")
		local lo = if state == storm then (w.RainMin or w.StormMin) else w.ClearMin
		local hi = if state == storm then (w.RainMax or w.StormMax) else w.ClearMax
		local duration = rng:NextNumber(lo, hi)
		local waited = 0
		while waited < duration and not weatherOverride[biome.Id] do
			waited += task.wait(1)
		end
		local forced = weatherOverride[biome.Id]
		if forced then
			setWeather(biome, forced)
			weatherOverride[biome.Id] = nil
		else
			setWeather(biome, if state == storm then "Clear" else storm)
		end
	end
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

function WildService:Init()
	local wild = workspace:WaitForChild("Wild")
	local old = wild:FindFirstChild("Samples")
	if old then
		old:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "Samples"
	f.Parent = wild
	samplesFolder = f
	creaturesFolder = workspace:WaitForChild("Creatures") :: Folder
	RemoteService:OnInvoke(RemoteNames.Functions.WildToggleControl, function(player: Player)
		return toggleControl(player)
	end)
end

function WildService:Start()
	for _, biome in Biomes.Wild do
		for _, zone in biome.Zones do
			(zone :: any).Biome = biome
			;(zone :: any).BiomeId = biome.Id
			for _ = 1, zone.SampleCount do
				createSample(zone)
			end
			for _ = 1, zone.CreatureCount do
				spawnMob(zone)
			end
		end
		spawnBoss(biome)
		task.spawn(runWeather, biome)
		task.spawn(function()
			while true do
				task.wait(biome.LandmarkCheckSeconds)
				local ok, err = pcall(checkLandmarks)
				if not ok then
					warn("[WildService] landmark check error: " .. tostring(err))
				end
			end
		end)
	end
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			player:SetAttribute("ControllingCreature", false)
			local c = CreatureService:GetActive(player)
			if c and c.Model.Parent then
				c.Model:SetAttribute("PlayerControlled", false)
			end
		end)
	end)
	task.spawn(function()
		local accumulated = 0
		while true do
			local dt = task.wait(W.ThinkSeconds)
			accumulated += dt
			local ok, err = pcall(thinkMobs)
			if not ok then
				warn("[WildService] mob AI error: " .. tostring(err))
			end
			if accumulated >= 0.5 then
				accumulated = 0
				local ok2, err2 = pcall(updatePresence)
				if not ok2 then
					warn("[WildService] presence error: " .. tostring(err2))
				end
			end
		end
	end)
end

-- DEBUG/test: counts
function WildService:DebugCounts(): string
	local available = 0
	for _, sample in samplesFolder:GetChildren() do
		if sample:GetAttribute("Available") then
			available += 1
		end
	end
	local parts = {}
	for _, biome in Biomes.Wild do
		table.insert(parts, string.format("%s: boss %s, weather %s", biome.Id, if bossMobs[biome.Id] then "alive" else "down", tostring(workspace:GetAttribute(biome.Attr .. "Weather"))))
	end
	return string.format("mobs %d, samples available %d/%d | %s", #mobs, available, #samplesFolder:GetChildren(), table.concat(parts, " | "))
end

-- DEBUG/test: force a biome's weather ("Rain"/"Blizzard" | "Clear") right now.
function WildService:DebugWeather(state: string, biomeId: string?)
	for _, biome in Biomes.Wild do
		if biome.Id == (biomeId or "jungle") then
			local storm = stormStateOf(biome)
			local want = if state == "Clear" then "Clear" else storm
			weatherOverride[biome.Id] = want
			setWeather(biome, want)
		end
	end
end

-- DEBUG/test: respawn a boss now (if it's down).
function WildService:DebugSpawnBoss(biomeId: string?)
	for _, biome in Biomes.Wild do
		if biome.Id == (biomeId or "jungle") and not bossMobs[biome.Id] then
			spawnBoss(biome)
		end
	end
end

return WildService
