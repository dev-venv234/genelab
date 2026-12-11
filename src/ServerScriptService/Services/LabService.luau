--!strict
-- Private labs. Every player gets their own copy of ServerStorage.Templates.Lab when they join
-- (destroyed when they leave). Each copy has its own stations, incubator and dummy.
-- Splicing, incubating, storage (Storage Pod) and upgrades (Upgrade Terminal) all check that
-- you're standing at YOUR OWN lab's station. Validates EVERYTHING the client asks for.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Genes = require(Shared.Config.Genes)
local Mutations = require(Shared.Config.Mutations)
local LabUpgrades = require(Shared.Config.LabUpgrades)
local StatCalc = require(Shared.StatCalc)
local Types = require(Shared.Types)
local RemoteNames = require(Shared.RemoteNames)
local RemoteService = require(script.Parent.RemoteService)
local DataService = require(script.Parent.DataService)
local CreatureService = require(script.Parent.CreatureService)
local BattleService = require(script.Parent.BattleService)
local DummyService = require(script.Parent.DummyService)
local DiscoveryService = require(script.Parent.DiscoveryService)

local LabService = {}

type Incubation = {
	Genes: { string },
	Token: number,
	ReplaceId: string?, -- creature to release when this one hatches (storage was full)
	MutationId: string?, -- rolled at splice time, hidden until hatch
}

export type Lab = {
	Owner: Player,
	Model: Model,
	Slot: number,
	Stations: { [string]: Model },
	Incubation: Incubation?,
	Recovering: { Token: number, CreatureId: string }?, -- knocked-out creature resting in the incubator
	FloorY: number,
	Hidden: Folder, -- level visuals that are switched off (kept out of the world)
	LookKey: string?, -- last applied look (level + biome), so we only rebuild on change
	PodKey: string?, -- last applied cryo-pod contents
}

local labs: { [Player]: Lab } = {}
local usedSlots: { [number]: boolean } = {}
local labsFolder: Folder
local nextToken = 0
local forcedMutation: { [Player]: string } = {} -- debug: next splice mutates ("random" or a mutation id)

-- Fired when a lab's door light should change: (player, "Idle" | "Incubating" | "Mutation")
local applyLook: (Lab) -> () -- defined with the lab copies below

local statusEvent = Instance.new("BindableEvent")
LabService.StatusChanged = statusEvent.Event

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

-- Hidden mutation roll. Returns a mutation id or nil.
local function rollMutation(player: Player, genes: { string }, chance: number): string?
	local combos, randoms = StatCalc.EligibleMutations(genes)
	local forced = forcedMutation[player]
	if forced then
		forcedMutation[player] = nil
		if forced ~= "random" and Mutations[forced] then
			return forced
		end
	elseif math.random() >= chance then
		return nil
	end
	if #combos > 0 and math.random() < Balance.Mutations.ComboPreference then
		return combos[math.random(1, #combos)]
	end
	return randoms[math.random(1, #randoms)]
end

local function groundSpot(lab: Lab, x: number, z: number, facing: Vector3): CFrame
	local p = Vector3.new(x, lab.FloorY, z)
	return CFrame.lookAt(p, p + facing)
end

-- Is the player standing at THIS station of THEIR OWN lab?
local function isAtOwnStation(player: Player, stationName: string): (boolean, string?)
	local lab = labs[player]
	local station = lab and lab.Stations[stationName]
	if not lab or not station then
		return false, "Your lab isn't ready yet."
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root or (root.Position - station:GetPivot().Position).Magnitude > Balance.Lab.MaxStationDistance then
		return false, nil
	end
	return true, nil
end

local function setIncubatorState(lab: Lab, active: boolean, ownerName: string, startedAt: number, duration: number, mode: string?)
	local incubator = lab.Stations.Incubator
	incubator:SetAttribute("Mode", mode or "Grow") -- "Grow" (splicing) | "Recovery" (knocked-out creature resting)
	if not active then
		incubator:SetAttribute("Unstable", false)
	end
	incubator:SetAttribute("Active", active)
	incubator:SetAttribute("OwnerName", ownerName)
	incubator:SetAttribute("StartedAt", startedAt)
	incubator:SetAttribute("Duration", duration)
end

local function incubatorSpawnCFrame(lab: Lab): CFrame
	local glass = lab.Stations.Incubator:FindFirstChild("Glass") :: BasePart
	return groundSpot(lab, glass.Position.X, glass.Position.Z + Balance.Lab.CreatureSpawnOffset, Vector3.new(0, 0, 1))
end

local function podSpawnCFrame(lab: Lab): CFrame
	local p = lab.Stations.StoragePod:GetPivot().Position
	return groundSpot(lab, p.X + 7, p.Z, Vector3.new(1, 0, 0))
end

local function removeCreature(profile: Types.PlayerData, creatureId: string): Types.CreatureRecord?
	for i, creature in profile.Creatures do
		if creature.Id == creatureId then
			table.remove(profile.Creatures, i)
			if profile.ActiveCreatureId == creatureId then
				profile.ActiveCreatureId = nil
			end
			return creature
		end
	end
	return nil
end

------------------------------------------------------------------------
-- Splicing + incubating
------------------------------------------------------------------------

local function hatch(lab: Lab, job: Incubation)
	lab.Incubation = nil
	setIncubatorState(lab, false, "", 0, 0)

	local owner = lab.Owner
	local profile = DataService:Get(owner)
	if not profile or not owner.Parent then
		return
	end
	DataService:SetIncubating(owner, false)

	local record: Types.CreatureRecord = {
		Id = HttpService:GenerateGUID(false),
		Name = Balance.Creature.NamePrefix .. tostring(profile.NextSpecimenNumber),
		Genes = table.clone(job.Genes),
		MutationId = job.MutationId,
		Wins = 0,
		Losses = 0,
	}
	profile.NextSpecimenNumber += 1

	local previous = DataService:GetActiveCreature(owner)
	local released: Types.CreatureRecord? = nil
	if job.ReplaceId then
		released = removeCreature(profile, job.ReplaceId)
	end
	table.insert(profile.Creatures, record)
	profile.ActiveCreatureId = record.Id

	local spawnCF = incubatorSpawnCFrame(lab)
	CreatureService:Spawn(owner, record, spawnCF)

	local glass = lab.Stations.Incubator:FindFirstChild("Glass") :: BasePart
	local pop = glass:FindFirstChild("PopSound") :: Sound?
	if pop then
		pop:Play()
	end

	-- Mutation reveal + first-time discovery
	local mutationInfo: { [string]: any }? = nil
	local mutation = if record.MutationId then Mutations[record.MutationId] else nil
	if mutation then
		local isNew = not profile.Discoveries[mutation.Id]
		profile.Discoveries[mutation.Id] = true
		mutationInfo = {
			Id = mutation.Id,
			Name = mutation.Name,
			Color = mutation.Color,
			Description = mutation.Description,
			SecretName = mutation.Secret.Name,
			OwnerUserId = owner.UserId,
			CreatureName = record.Name,
			IsNew = isNew,
		}
		local sting = glass:FindFirstChild("MutationSound") :: Sound?
		if sting then
			sting:Play()
		end
		print(string.format("[LabService] %s hatched a MUTATED specimen: %s%s", owner.Name, mutation.Name, if isNew then " (first discovery)" else ""))
		task.spawn(function()
			DataService:Save(owner, false) -- discoveries are saved right away
		end)
		task.spawn(function()
			DiscoveryService:Report(owner, mutation.Id) -- global "first ever" claim
		end)
		statusEvent:Fire(owner, "Mutation")
	else
		statusEvent:Fire(owner, "Idle")
	end
	-- Only the owner's client hears about their private hatch.
	RemoteService:FireClient(RemoteNames.Events.CreatureHatched, owner, spawnCF.Position, mutationInfo)
	local message = record.Name .. " has hatched!"
	if released then
		message ..= " " .. released.Name .. " was released."
	elseif previous then
		message ..= " " .. previous.Name .. " went to storage."
	end
	RemoteService:Notify(owner, message, "success")
	DataService:Sync(owner)
end

-- Returns (ok, message). Every check happens on the server.
function LabService:HandleSplice(player: Player, geneIds: any, confirmReplace: any): (boolean, string)
	local profile = DataService:Get(player)
	local lab = labs[player]
	if not profile or not lab then
		return false, "Your data is still loading."
	end
	local level = LabUpgrades.Get(profile.LabLevel)

	-- 1. Shape: an array of 2..SpliceSlots valid gene ids
	if type(geneIds) ~= "table" then
		return false, "Invalid request."
	end
	local clean: { string } = {}
	local keyCount = 0
	for key, value in geneIds do
		keyCount += 1
		if type(key) ~= "number" or key ~= math.floor(key) or key < 1 or key > level.SpliceSlots then
			return false, "Invalid request."
		end
		if not StatCalc.IsValidGene(value) then
			return false, "That gene doesn't exist."
		end
		clean[key] = value
	end
	if keyCount ~= #clean or #clean < Balance.Lab.MinGenesPerSplice then
		return false, string.format("Add at least %d genes first.", Balance.Lab.MinGenesPerSplice)
	end

	-- 2. Ownership
	local needed = StatCalc.CountGenes(clean)
	for id, count in needed do
		if (profile.Genes[id] or 0) < count then
			return false, "You don't own that gene."
		end
	end

	-- 3. Must be at YOUR Splice Table
	if not isAtOwnStation(player, "SpliceTable") then
		return false, "Move closer to your Splice Table."
	end

	-- 4. Not while queued or fighting
	if BattleService:IsBusy(player) then
		return false, "Leave the battle queue first."
	end

	-- 5. Your incubator must be free
	if lab.Incubation then
		return false, "Your specimen is still incubating."
	end
	if lab.Recovering then
		return false, "Your incubator is busy: a knocked-out specimen is recovering."
	end

	-- 6. Storage: full storage means the active specimen gets released (must be confirmed)
	local replaceId: string? = nil
	if #profile.Creatures >= level.Storage then
		local active = DataService:GetActiveCreature(player)
		if not active then
			return false, "Storage is full. Release a specimen at the Storage Pod first."
		end
		if confirmReplace ~= true then
			return false, "Storage is full - confirm releasing your current specimen first."
		end
		replaceId = active.Id
	end

	-- All checks passed. Spend genes and start incubating (no yields above, so this can't double-spend).
	for id, count in needed do
		profile.Genes[id] -= count
	end
	nextToken += 1
	local job: Incubation = {
		Genes = clean,
		Token = nextToken,
		ReplaceId = replaceId,
		MutationId = rollMutation(player, clean, Balance.Mutations.BaseChance + level.MutationBonus),
	}
	lab.Incubation = job
	local duration = level.IncubateSeconds
	setIncubatorState(lab, true, player.Name, workspace:GetServerTimeNow(), duration)
	-- Phase 7 look: the glass cracks and leaks while a mutation is forming (the mutation itself stays hidden).
	lab.Stations.Incubator:SetAttribute("Unstable", job.MutationId ~= nil)
	DataService:SetIncubating(player, true)
	DataService:Sync(player)
	statusEvent:Fire(player, "Incubating")

	task.delay(duration, function()
		if lab.Incubation and lab.Incubation.Token == job.Token and labs[player] == lab then
			hatch(lab, job)
		end
	end)

	local names = {}
	for _, id in clean do
		table.insert(names, Genes[id].Name)
	end
	return true, "Splicing " .. table.concat(names, " + ") .. "..."
end

------------------------------------------------------------------------
-- Storage Pod
------------------------------------------------------------------------

function LabService:SetActive(player: Player, creatureId: any): (boolean, string)
	local profile = DataService:Get(player)
	local record = DataService:FindCreature(player, creatureId)
	local lab = labs[player]
	if not profile or not record or not lab then
		return false, "That specimen isn't yours."
	end
	if BattleService:IsBusy(player) then
		return false, "Not while you're queued or battling."
	end
	if not isAtOwnStation(player, "StoragePod") then
		return false, "Move closer to your Storage Pod."
	end
	if profile.ActiveCreatureId == record.Id then
		return true, record.Name .. " is already active."
	end
	if lab.Recovering then
		return false, "Wait until your knocked-out specimen finishes recovering."
	end
	profile.ActiveCreatureId = record.Id
	CreatureService:Spawn(player, record, podSpawnCFrame(lab))
	DataService:Sync(player)
	return true, record.Name .. " is now your active specimen."
end

function LabService:Release(player: Player, creatureId: any): (boolean, string)
	local profile = DataService:Get(player)
	local record = DataService:FindCreature(player, creatureId)
	if not profile or not record then
		return false, "That specimen isn't yours."
	end
	if BattleService:IsBusy(player) then
		return false, "Not while you're queued or battling."
	end
	if not isAtOwnStation(player, "StoragePod") then
		return false, "Move closer to your Storage Pod."
	end
	local wasActive = profile.ActiveCreatureId == record.Id
	removeCreature(profile, record.Id)
	if wasActive then
		CreatureService:Despawn(player)
	end
	DataService:Sync(player)
	return true, record.Name .. " was released."
end

------------------------------------------------------------------------
-- Upgrade Terminal
------------------------------------------------------------------------

function LabService:BuyUpgrade(player: Player): (boolean, string)
	local profile = DataService:Get(player)
	if not profile then
		return false, "Your data is still loading."
	end
	if not isAtOwnStation(player, "UpgradeTerminal") then
		return false, "Move closer to your Upgrade Terminal."
	end
	if profile.LabLevel >= LabUpgrades.MaxLevel then
		return false, "Your lab is already max level."
	end
	local nextLevel = LabUpgrades.Get(profile.LabLevel + 1)
	if profile.Biomass < nextLevel.Cost then
		return false, string.format("You need %d Biomass (you have %d).", nextLevel.Cost, profile.Biomass)
	end
	profile.Biomass -= nextLevel.Cost
	profile.LabLevel = nextLevel.Level
	local lab = labs[player]
	if lab then
		applyLook(lab) -- the lab changes right away
	end
	DataService:Sync(player)
	task.spawn(function()
		DataService:Save(player, false) -- purchases are saved right away
	end)
	return true, string.format("Lab upgraded to level %d! %s", nextLevel.Level, nextLevel.Unlocks)
end

------------------------------------------------------------------------
-- Lab copies
------------------------------------------------------------------------

-- Where lab slot N sits: a compact grid (Balance.Labs.Columns across), far apart enough that
-- no two labs ever stream to the same device.
local function slotPosition(slot: number): Vector3
	local cols = Balance.Labs.Columns or 6
	local col = (slot - 1) % cols
	local row = math.floor((slot - 1) / cols)
	return Balance.Labs.Origin + Vector3.new(col * Balance.Labs.Spacing, 0, row * Balance.Labs.Spacing)
end

-- Lab level look: switch the LevelVisuals models on/off, tell clients the level (flicker),
-- and update the Upgrade Terminal's big screen.
applyLook = function(lab: Lab)
	local profile = DataService:Get(lab.Owner)
	local level = if profile then profile.LabLevel else 1
	local biome = if profile then math.max(1, profile.Stats.HighestBiome or 0) else 1
	local key = level .. ":" .. biome
	if lab.LookKey == key then
		return
	end
	lab.LookKey = key
	local shown = lab.Model:FindFirstChild("LevelVisuals")
	if not shown then
		return
	end
	local on = LabUpgrades.VisualsFor(level)
	local all = {}
	for _, m in shown:GetChildren() do
		table.insert(all, m)
	end
	for _, m in lab.Hidden:GetChildren() do
		table.insert(all, m)
	end
	for _, m in all do
		local visual = m:GetAttribute("Visual")
		m.Parent = if visual and on[visual] then shown else lab.Hidden
	end
	-- the window shows your highest biome (falls back to the jungle view)
	local window = shown:FindFirstChild("BiomeWindow")
	if window then
		local want = if window:FindFirstChild("BiomeView_" .. biome) or lab.Hidden:FindFirstChild("BiomeView_" .. biome) then biome else 1
		for _, v in window:GetChildren() do
			if v:IsA("Model") and v:GetAttribute("Biome") then
				v.Parent = if v:GetAttribute("Biome") == want then window else lab.Hidden
			end
		end
		for _, v in lab.Hidden:GetChildren() do
			if v:IsA("Model") and v:GetAttribute("Biome") == want then
				v.Parent = window
			end
		end
	end
	lab.Model:SetAttribute("LabLevel", level)
	lab.Model:SetAttribute("Flicker", level < LabUpgrades.FlickerUntilLevel)
	local screen = lab.Model:FindFirstChild("UpgradeScreen", true)
	local gui = screen and screen:FindFirstChildOfClass("SurfaceGui")
	if gui then
		local levelLabel = gui:FindFirstChild("Level") :: TextLabel?
		local hint = gui:FindFirstChild("Hint") :: TextLabel?
		if levelLabel then
			levelLabel.Text = "LEVEL " .. level
		end
		if hint then
			hint.Text = if level >= LabUpgrades.MaxLevel
				then "MAX LEVEL"
				else string.format("Next: %d Biomass · %s", LabUpgrades.Get(level + 1).Cost, LabUpgrades.Get(level + 1).Unlocks)
		end
	end
end

-- Cryo wall: one frozen silhouette per stored (not active) creature, tinted with its gene colors.
local function applyPods(lab: Lab)
	local profile = DataService:Get(lab.Owner)
	local stored = {}
	if profile then
		for _, c in profile.Creatures do
			if c.Id ~= profile.ActiveCreatureId then
				table.insert(stored, c)
			end
		end
	end
	local pods = {}
	for _, d in lab.Model:GetDescendants() do
		if d:IsA("Model") and d.Name == "CryoPod" then
			table.insert(pods, d)
		end
	end
	table.sort(pods, function(a, b)
		return ((a:GetAttribute("PodIndex") :: number?) or 0) < ((b:GetAttribute("PodIndex") :: number?) or 0)
	end)
	local ids = {}
	for _, c in stored do
		table.insert(ids, c.Id)
	end
	local key = #pods .. "|" .. table.concat(ids, ",")
	if lab.PodKey == key then
		return
	end
	lab.PodKey = key
	for i, pod in pods do
		local frozen = pod:FindFirstChild("Frozen") :: BasePart?
		local glow = pod:FindFirstChild("PodGlow") :: BasePart?
		local c = stored[i]
		if frozen then
			frozen.Transparency = if c then 0.25 else 1
			if c then
				frozen.Color = StatCalc.BlendColor(c.Genes):Lerp(Color3.fromRGB(200, 230, 255), 0.35)
			end
		end
		if glow then
			glow.Color = if c then Color3.fromRGB(80, 200, 255) else Color3.fromRGB(40, 60, 90)
		end
		pod:SetAttribute("CreatureName", if c then c.Name else nil)
	end
end

local function createLab(player: Player)
	if labs[player] then
		return
	end
	local slot = 1
	while usedSlots[slot] do
		slot += 1
	end
	usedSlots[slot] = true

	local model = (ServerStorage:WaitForChild("Templates"):WaitForChild("Lab") :: Model):Clone()
	model.Name = "Lab_" .. player.UserId
	model:SetAttribute("OwnerUserId", player.UserId)
	model:PivotTo(CFrame.new(slotPosition(slot)))

	local floor = model:WaitForChild("Room"):WaitForChild("Floor") :: BasePart
	local lab: Lab = {
		Owner = player,
		Model = model,
		Slot = slot,
		Stations = {},
		Incubation = nil,
		FloorY = floor.Position.Y + floor.Size.Y / 2,
		Hidden = Instance.new("Folder"),
	}
	applyLook(lab)
	applyPods(lab)
	for _, station in (model:WaitForChild("Stations")):GetChildren() do
		if station:IsA("Model") then
			lab.Stations[station:GetAttribute("Station") or station.Name] = station
			station:SetAttribute("OwnerUserId", player.UserId)
		end
	end
	-- Stamp ownership on every prompt; timings come from Balance.
	for _, d in model:GetDescendants() do
		if d:IsA("ProximityPrompt") then
			d:SetAttribute("OwnerUserId", player.UserId)
			d.HoldDuration = Balance.Prompts.HoldDuration
			d.MaxActivationDistance = Balance.Prompts.MaxActivationDistance
		end
	end

	-- Sounds
	local glass = lab.Stations.Incubator:FindFirstChild("Glass") :: BasePart
	local pop = glass:FindFirstChild("PopSound") :: Sound?
	if pop then
		pop.SoundId = Balance.Assets.PopSoundId
	end
	local sting = Instance.new("Sound")
	sting.Name = "MutationSound"
	sting.Volume = 1.2
	sting.SoundId = Balance.Assets.MutationSoundId
	sting.Parent = glass

	setIncubatorState(lab, false, "", 0, 0)

	-- Station prompts the server handles directly
	local incubatorPrompt = lab.Stations.Incubator:FindFirstChildWhichIsA("ProximityPrompt", true)
	if incubatorPrompt then
		incubatorPrompt.Triggered:Connect(function(who: Player)
			if who ~= player then
				return
			end
			local job = lab.Incubation
			if not job then
				RemoteService:Notify(who, "Incubator is empty. Splice genes at the Splice Table.", "info")
			else
				local incubator = lab.Stations.Incubator
				local startedAt = incubator:GetAttribute("StartedAt") :: number
				local duration = incubator:GetAttribute("Duration") :: number
				local pct = math.clamp((workspace:GetServerTimeNow() - startedAt) / duration, 0, 1)
				RemoteService:Notify(who, string.format("Growing your specimen: %d%%", math.floor(pct * 100)), "info")
			end
		end)
	end
	local battlePrompt = lab.Stations.BattleTerminal:FindFirstChildWhichIsA("ProximityPrompt", true)
	if battlePrompt then
		battlePrompt.Triggered:Connect(function(who: Player)
			if who == player then
				BattleService:Enqueue(who)
			end
		end)
	end

	model.Parent = labsFolder
	lab.Model = model
	local dummyModel = model:FindFirstChild("TestDummy") :: Model?
	if dummyModel then
		DummyService:Create(player, dummyModel)
	end
	labs[player] = lab
end

local function destroyLab(player: Player)
	local lab = labs[player]
	if not lab then
		return
	end
	-- Left mid-incubation: refund the genes.
	local job = lab.Incubation
	if job then
		lab.Incubation = nil
		local profile = DataService:Get(player)
		if profile then
			for _, id in job.Genes do
				profile.Genes[id] = (profile.Genes[id] or 0) + 1
			end
		end
	end
	DummyService:Remove(player)
	labs[player] = nil
	usedSlots[lab.Slot] = nil
	lab.Model:Destroy()
	lab.Hidden:Destroy()
end

------------------------------------------------------------------------
-- Public API
------------------------------------------------------------------------

function LabService:GetLab(player: Player): Lab?
	return labs[player]
end

function LabService:IsIncubating(player: Player): boolean
	local lab = labs[player]
	return lab ~= nil and (lab.Incubation ~= nil or lab.Recovering ~= nil)
end

function LabService:IsRecovering(player: Player): boolean
	local lab = labs[player]
	return lab ~= nil and lab.Recovering ~= nil
end

-- Knocked-out creature rests in the player's Incubator, then comes back out.
-- The rest end time is saved on the creature record (RestUntil), so rejoining doesn't skip it.
function LabService:StartRecovery(player: Player, seconds: number)
	local lab = labs[player]
	local started = os.clock()
	while not lab and player.Parent and os.clock() - started < 10 do
		task.wait(0.2)
		lab = labs[player]
	end
	local record = DataService:GetActiveCreature(player)
	if not lab or not record then
		return
	end
	CreatureService:Despawn(player)
	record.RestUntil = os.time() + math.ceil(seconds)
	nextToken += 1
	local token = nextToken
	lab.Recovering = { Token = token, CreatureId = record.Id }
	setIncubatorState(lab, true, record.Name, workspace:GetServerTimeNow(), seconds, "Recovery")
	statusEvent:Fire(player, "Incubating")
	DataService:Sync(player)
	task.delay(seconds, function()
		if labs[player] ~= lab or not lab.Recovering or lab.Recovering.Token ~= token then
			return
		end
		lab.Recovering = nil
		setIncubatorState(lab, false, "", 0, 0)
		local r = DataService:FindCreature(player, record.Id)
		if r then
			r.RestUntil = nil
			local profile = DataService:Get(player)
			if profile and profile.ActiveCreatureId == r.Id then
				CreatureService:Spawn(player, r, incubatorSpawnCFrame(lab))
			end
			RemoteService:Notify(player, r.Name .. " has recovered and is ready to fight!", "success")
		end
		statusEvent:Fire(player, "Idle")
		DataService:Sync(player)
	end)
end

-- Where a player arrives inside their lab (just inside the entrance, before the airlock).
function LabService:GetArrival(player: Player): (CFrame?, CFrame?)
	local lab = labs[player]
	if not lab then
		return nil, nil
	end
	local room = lab.Model:FindFirstChild("Room")
	local arrival = room and room:FindFirstChild("Arrival") :: BasePart?
	local creatureArrival = room and room:FindFirstChild("CreatureArrival") :: BasePart?
	if not arrival or not creatureArrival then
		return nil, nil
	end
	local c = creatureArrival.CFrame
	return arrival.CFrame, CFrame.new(c.Position.X, lab.FloorY, c.Position.Z) * c.Rotation
end

-- DEBUG (owner-only via DebugService, remove before launch): next splice is guaranteed to mutate.
function LabService:ForceNextMutation(player: Player, mutationId: string?)
	forcedMutation[player] = if mutationId and Mutations[mutationId] then mutationId else "random"
end

function LabService:Init()
	local old = workspace:FindFirstChild("Labs")
	if old then
		old:Destroy()
	end
	labsFolder = Instance.new("Folder")
	labsFolder.Name = "Labs"
	labsFolder.Parent = workspace

	RemoteService:OnInvoke(RemoteNames.Functions.RequestSplice, function(player: Player, geneIds: any, confirmReplace: any)
		return LabService:HandleSplice(player, geneIds, confirmReplace)
	end)
	RemoteService:OnInvoke(RemoteNames.Functions.SetActiveCreature, function(player: Player, creatureId: any)
		return LabService:SetActive(player, creatureId)
	end)
	RemoteService:OnInvoke(RemoteNames.Functions.ReleaseCreature, function(player: Player, creatureId: any)
		return LabService:Release(player, creatureId)
	end)
	RemoteService:OnInvoke(RemoteNames.Functions.BuyLabUpgrade, function(player: Player)
		return LabService:BuyUpgrade(player)
	end)
end

function LabService:Start()
	Players.PlayerAdded:Connect(createLab)
	for _, player in Players:GetPlayers() do
		task.spawn(createLab, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		forcedMutation[player] = nil
		destroyLab(player)
	end)
	-- Keep each lab's look (level visuals, biome window) and cryo pods in step with the save.
	task.spawn(function()
		while true do
			task.wait(1.5)
			for _, lab in labs do
				applyLook(lab)
				applyPods(lab)
			end
		end
	end)
end

-- Debug/tests: slot grid position.
function LabService:SlotPosition(slot: number): Vector3
	return slotPosition(slot)
end

return LabService
