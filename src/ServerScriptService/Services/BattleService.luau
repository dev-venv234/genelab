--!strict
-- 1v1 battles: queue, matchmaking by power tier, countdown, server-side combat,
-- abilities (incl. mutation secrets), passives, status effects, dodge, timeout/disconnect,
-- rewards, and returning players to the lab.
-- The SERVER decides every hit, every cooldown and the winner. Clients only ask.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Balance = require(Shared.Config.Balance)
local Genes = require(Shared.Config.Genes)
local Mutations = require(Shared.Config.Mutations)
local StatCalc = require(Shared.StatCalc)
local Types = require(Shared.Types)
local RemoteNames = require(Shared.RemoteNames)
local RemoteService = require(script.Parent.RemoteService)
local DataService = require(script.Parent.DataService)
local CreatureService = require(script.Parent.CreatureService)

local BattleService = {}

type Creature = CreatureService.Creature

type Summary = {
	DamageDealt: number,
	DamageTaken: number,
	Hits: number,
	AbilitiesUsed: { [string]: number },
	Dodges: number,
	AttacksDodged: number,
	RendsDodged: number,
}

type Fighter = {
	Player: Player?, -- nil = practice bot / wild creature
	Name: string,
	IsBot: boolean,
	AutoPilot: boolean, -- wild only: the player isn't controlling their creature, the bot AI drives it
	Leaving: boolean,
	Creature: Creature,
	Abilities: { Types.AbilitySlot },
	ReadyAt: { [number]: number },
	DodgeReadyAt: number,
	LastDodgeAt: number,
	InvulnerableUntil: number,
	MoveAllowanceUntil: number,
	MoveAllowance: number,
	-- passives / mutation bonuses
	PassiveReflect: number,
	WindupWarning: boolean,
	PerfectDodgeRefund: number,
	DamageTakenMult: number,
	ShellReflect: number,
	RendBleedMult: number,
	DashInvisibility: number,
	FlashSilence: number,
	-- timed effects
	ShellUntil: number,
	ShellReduction: number,
	RendPrimed: boolean,
	BleedPerTick: number,
	BleedTicksLeft: number,
	BleedNextTick: number,
	BleedSource: any,
	PoisonBuffUntil: number,
	PoisonDps: number,
	PoisonDuration: number,
	PoisonPerTick: number,
	PoisonTicksLeft: number,
	PoisonNextTick: number,
	PoisonSource: any,
	RegenPerTick: number,
	RegenTicksLeft: number,
	RegenNextTick: number,
	BristleUntil: number,
	BristlePercent: number,
	SlowUntil: number,
	SlowPercent: number,
	StunUntil: number,
	SilenceUntil: number,
	InvisibleUntil: number,
	VanishBonus: number,
	OverclockUntil: number,
	OverclockBonus: number,
	HardenReady: boolean,
	DoubleStrikeCharges: number,
	BlinkBonus: boolean,
	CloudUntil: number,
	CloudPerTick: number,
	CloudRadius: number,
	CloudNextTick: number,
	-- bookkeeping
	NextAttackAt: number,
	Winding: boolean,
	LastValidPos: Vector3,
	LastCheckAt: number,
	LastStatus: string,
	LastAbilityName: string?,
	LastAbilityAt: number?,
	LastInvisible: boolean,
	Summary: Summary,
	Opponent: any, -- Fighter
	Finished: boolean,
	PendingReward: { string }?,
	BotStrafeSign: number,
	BotNextDecision: number,
}

type Match = {
	Id: number,
	Slot: number,
	Arena: Model?,
	Origin: Vector3,
	Fighters: { Fighter },
	Phase: string, -- "Countdown" | "Fight" | "Results" | "Done"
	EndsAt: number,
	OwnsArena: boolean, -- false for the hall stadium (it's permanent)
	Kind: string, -- "Arena" | "Wild"
	OnEnd: ((winner: any, reason: string) -> ())?, -- wild encounters report back to WildService
}

type QueueEntry = {
	Player: Player,
	JoinedAt: number,
	Tier: number,
}

local queue: { QueueEntry } = {}
local matches: { [number]: Match } = {}
local playerMatch: { [Player]: Match } = {}
local usedSlots: { [number]: boolean } = {}
local nextMatchId = 0
local arenasFolder: Folder
local EFFECT_TICK = Balance.Effects.TickSeconds

-- Other services listen to these instead of requiring BattleService back.
local returnedEvent = Instance.new("BindableEvent")
BattleService.PlayerReturned = returnedEvent.Event -- (player) back in the hall after a battle
local queuedEvent = Instance.new("BindableEvent")
BattleService.PlayerQueued = queuedEvent.Event -- (player) joined the battle queue
-- Spectating / predictions listen to these (arena matches only):
local matchStartedEvent = Instance.new("BindableEvent")
BattleService.MatchStarted = matchStartedEvent.Event -- (snapshot) a match was made; fighters are on their balconies
local matchFightEvent = Instance.new("BindableEvent")
BattleService.MatchFightBegan = matchFightEvent.Event -- (snapshot) the countdown is over, the fight is on
local matchEndedEvent = Instance.new("BindableEvent")
BattleService.MatchEnded = matchEndedEvent.Event -- (snapshot, winnerIndex, reason) the server decided the winner
-- Optional: returns extra seconds to wait before the countdown (the prediction window). Set by PredictionService.
BattleService.PreFightDelay = nil :: ((snapshot: any) -> number)?

------------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------------

local function now(): number
	return os.clock()
end

-- Convert a server os.clock() time into shared server time clients can compare against.
local function toServerTime(t: number): number
	return workspace:GetServerTimeNow() + (t - os.clock())
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function botAllowed(): boolean
	return RunService:IsStudio() and Balance.Debug.PracticeBotInStudio == true
end

local function centerDistance(a: Fighter, b: Fighter): number
	return flat(b.Creature.Root.Position - a.Creature.Root.Position).Magnitude
end

local function edgeDistance(a: Fighter, b: Fighter): number
	return centerDistance(a, b) - a.Creature.Reach - b.Creature.BodyRadius
end

-- Is f's opponent within `radius` studs of f (measured to the opponent's body edge)?
local function inRadius(f: Fighter, radius: number): boolean
	local opp: Fighter = f.Opponent
	return centerDistance(f, opp) - opp.Creature.BodyRadius <= radius
end

local function fighterOf(match: Match, player: Player): Fighter?
	for _, f in match.Fighters do
		if f.Player == player then
			return f
		end
	end
	return nil
end

local function findAbility(f: Fighter, abilityId: string): Types.AbilitySlot?
	for _, s in f.Abilities do
		if s.Ability.Id == abilityId then
			return s
		end
	end
	return nil
end

local function newSummary(): Summary
	return { DamageDealt = 0, DamageTaken = 0, Hits = 0, AbilitiesUsed = {}, Dodges = 0, AttacksDodged = 0, RendsDodged = 0 }
end

-- Fire to the human players in a match only.
local function fireMatch(match: Match, remoteName: string, ...: any)
	for _, f in match.Fighters do
		if f.Player and f.Player.Parent and not f.Leaving then
			RemoteService:FireClient(remoteName, f.Player, ...)
		end
	end
end

local function popup(match: Match, target: Fighter, amount: number, kind: string)
	local head = target.Creature.Model:FindFirstChild("Head") :: BasePart?
	local pos = if head then head.Position + Vector3.new(0, 1.5, 0) else target.Creature.Root.Position
	fireMatch(match, RemoteNames.Events.DamagePopup, pos, amount, kind)
end

-- Tell the client when a cooldown ends (HUD reads these attributes).
local function setReadyAttr(f: Fighter, id: string, t: number)
	f.Creature.Model:SetAttribute("ReadyAt_" .. id, toServerTime(t))
end

local function blind(target: Fighter, seconds: number)
	if target.Player and not target.Leaving then
		RemoteService:FireClient(RemoteNames.Events.ScreenEffect, target.Player, "blind", seconds)
	end
end

-- Where players come back after a battle: the hall, next to the Battle Arena Gate.
local function returnCFrame(): CFrame
	local spot = workspace:WaitForChild("Hall"):WaitForChild("ArenaGate"):WaitForChild("ArenaReturn") :: BasePart
	return spot.CFrame
end

-- The permanent stadium behind the gate (spectators can watch fights here).
local function stadiumArena(): Model?
	local hall = workspace:FindFirstChild("Hall")
	local stadium = hall and hall:FindFirstChild("Stadium")
	return stadium and stadium:FindFirstChild("Arena") :: Model?
end

-- Short physics burst (used for bot dashes/dodges; players do this on their own client).
local function applyBurst(c: Creature, velocity: Vector3, duration: number)
	local root = c.Root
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

local function startShell(f: Fighter, t: number, duration: number, reduction: number)
	local c = f.Creature
	f.ShellUntil = math.max(f.ShellUntil, t + duration)
	f.ShellReduction = reduction
	c.Root.AssemblyLinearVelocity = Vector3.zero
	c.Model:SetAttribute("Shelled", true)
	local old = c.Model:FindFirstChild("ShellBubble")
	if old then
		old:Destroy()
	end
	local bubble = Instance.new("Part")
	bubble.Name = "ShellBubble"
	bubble.Shape = Enum.PartType.Ball
	local d = c.BodyRadius * 2 + 3
	bubble.Size = Vector3.new(d, d, d)
	bubble.Color = if f.ShellReflect > 0 then Color3.fromRGB(80, 160, 255) else Color3.fromRGB(120, 200, 255)
	bubble.Material = Enum.Material.ForceField
	bubble.Transparency = 0.2
	bubble.CanCollide = false
	bubble.CanTouch = false
	bubble.CanQuery = false
	bubble.Massless = true
	bubble.CFrame = c.Root.CFrame
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = c.Root
	weld.Part1 = bubble
	weld.Parent = bubble
	bubble.Parent = c.Model
end

------------------------------------------------------------------------
-- Queue
------------------------------------------------------------------------

local function queueIndex(player: Player): number?
	for i, entry in queue do
		if entry.Player == player then
			return i
		end
	end
	return nil
end

local function rangeFor(waited: number): number
	local range = 0
	for _, step in Balance.Queue.TierWidening do
		if waited >= step.AfterSeconds then
			range = step.Range
		end
	end
	return range
end

local function sendQueueState(player: Player, entry: QueueEntry?)
	if entry then
		RemoteService:FireClient(RemoteNames.Events.QueueState, player, {
			InQueue = true,
			Tier = entry.Tier,
			Range = rangeFor(now() - entry.JoinedAt),
			JoinedAt = toServerTime(entry.JoinedAt),
		})
	else
		RemoteService:FireClient(RemoteNames.Events.QueueState, player, { InQueue = false })
	end
end

function BattleService:IsBusy(player: Player): boolean
	return playerMatch[player] ~= nil or queueIndex(player) ~= nil
end

-- For the hall's live screens: "NameA vs NameB" for every arena match in progress.
function BattleService:GetLiveMatches(): { { Title: string, Phase: string, Tier: number } }
	local out = {}
	for _, match in matches do
		if match.Kind == "Arena" then
			local a, b = match.Fighters[1], match.Fighters[2]
			local tier = 0
			for _, f in match.Fighters do
				tier = math.max(tier, StatCalc.PowerTier(f.Creature.Stats))
			end
			table.insert(out, {
				Title = string.format("%s  vs  %s", tostring(a and a.Name or "?"), tostring(b and b.Name or "?")),
				Phase = match.Phase,
				Tier = tier,
			})
		end
	end
	table.sort(out, function(x, y)
		return x.Tier > y.Tier -- the featured fight (highest power tier) comes first
	end)
	return out
end

-- A read-only picture of an arena match for jumbotrons, spectators and predictions.
local function snapshot(match: Match): { [string]: any }
	local fighters = {}
	for i, f in match.Fighters do
		local profile = if f.Player then DataService:Get(f.Player) else nil
		local hum = f.Creature.Humanoid
		fighters[i] = {
			Name = f.Name,
			UserId = if f.Player then f.Player.UserId else 0,
			IsBot = f.IsBot,
			CreatureName = f.Creature.Record.Name,
			Hp = math.max(0, hum.Health),
			MaxHp = hum.MaxHealth,
			Tier = StatCalc.PowerTier(f.Creature.Stats),
			Streak = if profile then (profile.Stats.WinStreak or 0) else 0,
			LabLevel = if profile then profile.LabLevel else 1,
			LastAbility = f.LastAbilityName,
			LastAbilityAt = if f.LastAbilityAt then toServerTime(f.LastAbilityAt) else nil,
			Model = f.Creature.Model,
		}
	end
	return {
		Id = match.Id,
		Slot = match.Slot,
		Origin = match.Origin,
		InStadium = not match.OwnsArena,
		Phase = match.Phase,
		EndsAt = if match.Phase == "Fight" and match.EndsAt < math.huge then toServerTime(match.EndsAt) else nil,
		Fighters = fighters,
	}
end

function BattleService:GetSpectateData(): { { [string]: any } }
	local out = {}
	for _, match in matches do
		if match.Kind == "Arena" and (match.Phase == "Countdown" or match.Phase == "Fight" or match.Phase == "Results") then
			table.insert(out, snapshot(match))
		end
	end
	table.sort(out, function(a, b)
		return a.Id < b.Id
	end)
	return out
end

function BattleService:IsInMatch(player: Player): boolean
	return playerMatch[player] ~= nil
end

function BattleService:Enqueue(player: Player)
	if playerMatch[player] then
		RemoteService:Notify(player, "You're already in a battle.", "error")
		return
	end
	if queueIndex(player) then
		RemoteService:Notify(player, "Already searching for an opponent.", "info")
		return
	end
	if DataService:IsIncubating(player) then
		RemoteService:Notify(player, "Wait for your specimen to finish incubating.", "error")
		return
	end
	local c = CreatureService:GetActive(player)
	if not c then
		RemoteService:Notify(player, "You need a specimen to battle. Splice one first!", "error")
		return
	end
	local entry: QueueEntry = { Player = player, JoinedAt = now(), Tier = StatCalc.PowerTier(c.Stats) }
	table.insert(queue, entry)
	sendQueueState(player, entry)
	queuedEvent:Fire(player)
end

function BattleService:Dequeue(player: Player)
	local i = queueIndex(player)
	if i then
		table.remove(queue, i)
		if player.Parent then
			sendQueueState(player, nil)
		end
	end
end

------------------------------------------------------------------------
-- Match setup
------------------------------------------------------------------------

local function makeFighter(player: Player?, c: Creature, name: string): Fighter
	local passives = StatCalc.GetPassives(c.Record.Genes)
	local mutation = if c.Record.MutationId then Mutations[c.Record.MutationId] else nil
	local bonus = (mutation and mutation.Bonus) or {}
	return {
		Player = player,
		Name = name,
		IsBot = player == nil,
		AutoPilot = false,
		Leaving = false,
		Creature = c,
		Abilities = StatCalc.GetAbilities(c.Record.Genes, c.Record.MutationId),
		ReadyAt = {},
		DodgeReadyAt = 0,
		LastDodgeAt = -math.huge,
		InvulnerableUntil = 0,
		MoveAllowanceUntil = 0,
		MoveAllowance = 0,
		PassiveReflect = passives.Reflect,
		WindupWarning = passives.WindupWarning,
		PerfectDodgeRefund = passives.PerfectDodgeRefund,
		DamageTakenMult = bonus.DamageTakenMultiplier or 1,
		ShellReflect = bonus.ShellReflect or 0,
		RendBleedMult = bonus.RendBleedMultiplier or 1,
		DashInvisibility = bonus.DashInvisibility or 0,
		FlashSilence = bonus.FlashSilence or 0,
		ShellUntil = 0,
		ShellReduction = 0,
		RendPrimed = false,
		BleedPerTick = 0,
		BleedTicksLeft = 0,
		BleedNextTick = 0,
		BleedSource = nil,
		PoisonBuffUntil = 0,
		PoisonDps = 0,
		PoisonDuration = 0,
		PoisonPerTick = 0,
		PoisonTicksLeft = 0,
		PoisonNextTick = 0,
		PoisonSource = nil,
		RegenPerTick = 0,
		RegenTicksLeft = 0,
		RegenNextTick = 0,
		BristleUntil = 0,
		BristlePercent = 0,
		SlowUntil = 0,
		SlowPercent = 0,
		StunUntil = 0,
		SilenceUntil = 0,
		InvisibleUntil = 0,
		VanishBonus = 0,
		OverclockUntil = 0,
		OverclockBonus = 0,
		HardenReady = false,
		DoubleStrikeCharges = 0,
		BlinkBonus = false,
		CloudUntil = 0,
		CloudPerTick = 0,
		CloudRadius = 0,
		CloudNextTick = 0,
		NextAttackAt = 0,
		Winding = false,
		LastValidPos = c.Root.Position,
		LastCheckAt = now(),
		LastStatus = "",
		LastInvisible = false,
		Summary = newSummary(),
		Opponent = nil,
		Finished = false,
		PendingReward = nil,
		BotStrafeSign = 1,
		BotNextDecision = 0,
	}
end

-- Bot recipe (2 genes) whose power tier is as close as possible to the target tier.
local function botRecipe(targetTier: number): { string }
	local ids = {}
	for id, gene in Genes do
		if gene.Rarity ~= "Breach" then -- breach-only genes never appear on bots
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	local best: { { string } } = {}
	local bestDiff = math.huge
	for i = 1, #ids do
		for j = i, #ids do
			local recipe = { ids[i], ids[j] }
			local diff = math.abs(StatCalc.PowerTier(StatCalc.Calculate(recipe)) - targetTier)
			if diff < bestDiff then
				bestDiff = diff
				best = { recipe }
			elseif diff == bestDiff then
				table.insert(best, recipe)
			end
		end
	end
	return best[math.random(1, #best)]
end

local function stateFor(match: Match, f: Fighter, phase: string, countdownEndsAt: number?): { [string]: any }
	local abilities = {}
	for _, s in f.Abilities do
		table.insert(abilities, {
			Slot = s.Slot,
			Key = s.Key,
			AbilityId = s.Ability.Id,
			Name = s.Ability.Name,
			Description = s.Ability.Description,
			Cooldown = s.Cooldown,
			Distance = s.Ability.Distance,
			Duration = s.Ability.Duration,
			IsSecret = s.GeneId == nil,
		})
	end
	local opp: Fighter = f.Opponent
	return {
		Phase = phase,
		Kind = match.Kind,
		MatchId = match.Id,
		CountdownEndsAt = countdownEndsAt,
		EndsAt = if phase == "Fight" and match.EndsAt < math.huge then toServerTime(match.EndsAt) else nil,
		You = { Model = f.Creature.Model, Name = f.Creature.Record.Name, OwnerName = f.Name, WindupWarning = f.WindupWarning },
		Opponent = { Model = opp.Creature.Model, Name = opp.Creature.Record.Name, OwnerName = opp.Name },
		Abilities = abilities,
		Dodge = {
			Cooldown = Balance.Dodge.Cooldown,
			Distance = Balance.Dodge.Distance,
			Duration = Balance.Dodge.Duration,
			HopVelocity = Balance.Dodge.HopVelocity,
		},
	}
end

local beginFight: (match: Match) -> ()

local function startMatch(playerA: Player, playerB: Player?)
	local slot = 1
	while usedSlots[slot] do
		slot += 1
	end
	nextMatchId += 1
	-- Slot 1 = the hall stadium (with spectator stands). Extra simultaneous fights use far-away copies.
	local stadium = if slot == 1 then stadiumArena() else nil
	local origin = if stadium
		then stadium:GetPivot().Position
		else Balance.Battle.ArenaOrigin + Vector3.new((slot - 1) * Balance.Battle.ArenaSpacing, 0, 0)
	local offset = Balance.Battle.SpawnOffset
	local spawnA = CFrame.lookAt(origin + Vector3.new(0, 0, -offset), origin)
	local spawnB = CFrame.lookAt(origin + Vector3.new(0, 0, offset), origin)

	local creatureA = CreatureService:EnterBattle(playerA, spawnA)
	if not creatureA then
		return
	end
	local creatureB: Creature?
	if playerB then
		creatureB = CreatureService:EnterBattle(playerB, spawnB)
	else
		local recipe = botRecipe(StatCalc.PowerTier(creatureA.Stats))
		creatureB = CreatureService:SpawnBot({
			Id = HttpService:GenerateGUID(false),
			Name = "Training Specimen",
			Genes = recipe,
			MutationId = nil,
			Wins = 0,
			Losses = 0,
		}, spawnB)
	end
	if not creatureB then
		CreatureService:ExitBattle(playerA, returnCFrame() * CFrame.new(0, 0, -8))
		return
	end

	usedSlots[slot] = true
	local arena: Model
	if stadium then
		arena = stadium
	else
		arena = (ServerStorage:WaitForChild("Templates"):WaitForChild("Arena") :: Model):Clone()
		arena.Name = "Arena_" .. nextMatchId
		arena:PivotTo(CFrame.new(origin))
		arena.Parent = arenasFolder
	end

	local fighterA = makeFighter(playerA, creatureA, playerA.Name)
	local fighterB = makeFighter(playerB, creatureB, if playerB then playerB.Name else "Practice Bot")
	fighterA.Opponent = fighterB
	fighterB.Opponent = fighterA

	local match: Match = {
		Id = nextMatchId,
		Slot = slot,
		Arena = arena,
		Origin = origin,
		Fighters = { fighterA, fighterB },
		Phase = "Countdown",
		EndsAt = 0,
		OwnsArena = stadium == nil,
		Kind = "Arena",
		OnEnd = nil,
	}
	matches[match.Id] = match

	local balconies = { arena:FindFirstChild("BalconyA") :: BasePart, arena:FindFirstChild("BalconyB") :: BasePart }
	for i, f in match.Fighters do
		f.Creature.Root.Anchored = true -- frozen during countdown
		local player = f.Player
		if player then
			playerMatch[player] = match
			local character = player.Character
			local hrp = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if character and hrp then
				local balcony = balconies[i]
				local standAt = balcony.Position + Vector3.new(0, balcony.Size.Y / 2 + 3, 0)
				character:PivotTo(CFrame.lookAt(standAt, Vector3.new(origin.X, standAt.Y, origin.Z)))
				hrp.Anchored = true
			end
		end
	end

	local extraDelay = 0
	if BattleService.PreFightDelay then
		local ok, v = pcall(BattleService.PreFightDelay :: any, snapshot(match))
		if ok and type(v) == "number" then
			extraDelay = math.clamp(v, 0, 60)
		end
	end
	matchStartedEvent:Fire(snapshot(match))
	local countdownEndsAt = toServerTime(now() + extraDelay + Balance.Battle.CountdownSeconds)
	for _, f in match.Fighters do
		if f.Player then
			sendQueueState(f.Player, nil)
			RemoteService:FireClient(RemoteNames.Events.BattleState, f.Player, stateFor(match, f, "Countdown", countdownEndsAt))
		end
	end
	print(string.format("[BattleService] Match %d: %s vs %s (tiers %d vs %d)", match.Id, fighterA.Name, fighterB.Name,
		StatCalc.PowerTier(fighterA.Creature.Stats), StatCalc.PowerTier(fighterB.Creature.Stats)))

	task.delay(extraDelay + Balance.Battle.CountdownSeconds, function()
		beginFight(match)
	end)
end

-- DEBUG/test (Studio only): a match between two practice bots, so spectating and predictions can be
-- tested without a second player. Same flow as a real match, minus the balconies and teleports.
function BattleService:DebugStartBotMatch(tierA: number?, tierB: number?): (boolean, string)
	if not botAllowed() then
		return false, "Practice bots only run inside Roblox Studio."
	end
	local slot = 1
	while usedSlots[slot] do
		slot += 1
	end
	nextMatchId += 1
	local stadium = if slot == 1 then stadiumArena() else nil
	local origin = if stadium
		then stadium:GetPivot().Position
		else Balance.Battle.ArenaOrigin + Vector3.new((slot - 1) * Balance.Battle.ArenaSpacing, 0, 0)
	local offset = Balance.Battle.SpawnOffset
	local spawnA = CFrame.lookAt(origin + Vector3.new(0, 0, -offset), origin)
	local spawnB = CFrame.lookAt(origin + Vector3.new(0, 0, offset), origin)
	local function bot(name: string, tier: number, at: CFrame): Creature
		return CreatureService:SpawnBot({ Id = HttpService:GenerateGUID(false), Name = name, Genes = botRecipe(tier), MutationId = nil, Wins = 0, Losses = 0 }, at)
	end
	local cA = bot("Alpha Beast", tierA or 2, spawnA)
	local cB = bot("Beta Beast", tierB or 3, spawnB)
	usedSlots[slot] = true
	local arena: Model
	if stadium then
		arena = stadium
	else
		arena = (ServerStorage:WaitForChild("Templates"):WaitForChild("Arena") :: Model):Clone()
		arena.Name = "Arena_" .. nextMatchId
		arena:PivotTo(CFrame.new(origin))
		arena.Parent = arenasFolder
	end
	local fA = makeFighter(nil, cA, "Alpha Bot")
	local fB = makeFighter(nil, cB, "Beta Bot")
	fA.Opponent = fB
	fB.Opponent = fA
	local match: Match = {
		Id = nextMatchId, Slot = slot, Arena = arena, Origin = origin, Fighters = { fA, fB },
		Phase = "Countdown", EndsAt = 0, OwnsArena = stadium == nil, Kind = "Arena", OnEnd = nil,
	}
	matches[match.Id] = match
	for _, f in match.Fighters do
		f.Creature.Root.Anchored = true
	end
	local extraDelay = 0
	if BattleService.PreFightDelay then
		local ok, v = pcall(BattleService.PreFightDelay :: any, snapshot(match))
		if ok and type(v) == "number" then
			extraDelay = math.clamp(v, 0, 60)
		end
	end
	matchStartedEvent:Fire(snapshot(match))
	task.delay(extraDelay + Balance.Battle.CountdownSeconds, function()
		beginFight(match)
	end)
	return true, string.format("Bot match %d started in slot %d", match.Id, slot)
end

beginFight = function(match: Match)
	if match.Phase ~= "Countdown" then
		return
	end
	match.Phase = "Fight"
	match.EndsAt = now() + Balance.Battle.MatchSeconds
	if match.Kind == "Arena" then
		matchFightEvent:Fire(snapshot(match))
	end
	for _, f in match.Fighters do
		local root = f.Creature.Root
		if root.Parent then
			root.Anchored = false
			if f.Player and root:CanSetNetworkOwnership() then
				root:SetNetworkOwner(f.Player) -- responsive control; server still validates movement
			end
		end
		f.LastValidPos = root.Position
		f.LastCheckAt = now()
		f.NextAttackAt = now()
	end
	for _, f in match.Fighters do
		if f.Player then
			RemoteService:FireClient(RemoteNames.Events.BattleState, f.Player, stateFor(match, f, "Fight"))
		end
	end
end

------------------------------------------------------------------------
-- Ending
------------------------------------------------------------------------

local function maybeCleanup(match: Match)
	if match.Phase == "Done" then
		return
	end
	for _, f in match.Fighters do
		if not f.Finished then
			return
		end
	end
	match.Phase = "Done"
	for _, f in match.Fighters do
		if f.IsBot then
			f.Creature.Model:Destroy()
		end
	end
	if match.OwnsArena and match.Arena then
		match.Arena:Destroy()
	end
	usedSlots[match.Slot] = nil
	matches[match.Id] = nil
end

local function finishFighter(match: Match, f: Fighter)
	if f.Finished then
		return
	end
	f.Finished = true
	local player = f.Player
	if player and player.Parent and not f.Leaving then
		playerMatch[player] = nil
		local spawnCF = returnCFrame()
		local character = player.Character
		if character then
			local hrp = character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if hrp then
				hrp.Anchored = false
			end
			character:PivotTo(spawnCF + Vector3.new(0, 3, 0))
		end
		local floorY = spawnCF.Position.Y
		local creatureSpot = spawnCF.Position + spawnCF.RightVector * 8
		creatureSpot = Vector3.new(creatureSpot.X, floorY, creatureSpot.Z)
		CreatureService:ExitBattle(player, CFrame.lookAt(creatureSpot, creatureSpot + spawnCF.LookVector))
		RemoteService:FireClient(RemoteNames.Events.BattleState, player, { Phase = "None" })
		returnedEvent:Fire(player)
	end
	maybeCleanup(match)
end

local function grantReward(match: Match, f: Fighter, geneId: string): boolean
	local options = f.PendingReward
	if not options or not table.find(options, geneId) then
		return false
	end
	f.PendingReward = nil
	local player = f.Player
	if player then
		local profile = DataService:Get(player)
		if profile then
			profile.Genes[geneId] = (profile.Genes[geneId] or 0) + 1
			DataService:Sync(player)
		end
		RemoteService:Notify(player, "+1 " .. Genes[geneId].Name .. " gene!", "success")
	end
	finishFighter(match, f)
	return true
end

local function summaryOut(s: Summary): { [string]: any }
	return {
		DamageDealt = s.DamageDealt,
		DamageTaken = s.DamageTaken,
		Hits = s.Hits,
		AbilitiesUsed = table.clone(s.AbilitiesUsed),
		Dodges = s.Dodges,
		AttacksDodged = s.AttacksDodged,
		RendsDodged = s.RendsDodged,
	}
end

-- Wild encounters end without results screens, teleports or rewards here (WildService decides).
local function endWild(match: Match, winner: Fighter?, reason: string)
	if match.Phase ~= "Fight" then
		return
	end
	match.Phase = "Done"
	matches[match.Id] = nil
	for _, f in match.Fighters do
		local c = f.Creature
		if c.Model.Parent then
			for _, attr in { "Shelled", "RendPrimed", "Invisible" } do
				c.Model:SetAttribute(attr, false)
			end
			c.Model:SetAttribute("StatusText", "")
			local bubble = c.Model:FindFirstChild("ShellBubble")
			if bubble then
				bubble:Destroy()
			end
			c.Humanoid.WalkSpeed = c.Stats.Speed
		end
		local player = f.Player
		if player then
			playerMatch[player] = nil
			if not f.Leaving and player.Parent then
				c.State = "Follow"
				c.Moving = false
				RemoteService:FireClient(RemoteNames.Events.BattleState, player, { Phase = "None" })
			end
		end
	end
	if match.OnEnd then
		task.spawn(match.OnEnd :: any, winner, reason)
	end
end

local function endMatch(match: Match, winner: Fighter, reason: string)
	if match.Kind == "Wild" then
		endWild(match, winner, reason)
		return
	end
	if match.Phase ~= "Countdown" and match.Phase ~= "Fight" then
		return
	end
	match.Phase = "Results"
	local loser: Fighter = winner.Opponent
	matchEndedEvent:Fire(snapshot(match), table.find(match.Fighters, winner) or 1, reason)

	-- Freeze both creatures, take control back, clear battle visuals.
	for _, f in match.Fighters do
		local c = f.Creature
		if c.Root.Parent then
			if c.Root:CanSetNetworkOwnership() then
				c.Root:SetNetworkOwner(nil)
			end
			c.Root.AssemblyLinearVelocity = Vector3.zero
			c.Root.Anchored = true
			for _, attr in { "Shelled", "RendPrimed", "Invisible" } do
				c.Model:SetAttribute(attr, false)
			end
			c.Model:SetAttribute("StatusText", "")
			local bubble = c.Model:FindFirstChild("ShellBubble")
			if bubble then
				bubble:Destroy()
			end
		end
	end

	print(string.format("[BattleService] Match %d: %s beat %s (%s). Damage %g vs %g", match.Id, winner.Name, loser.Name, reason,
		winner.Summary.DamageDealt, loser.Summary.DamageDealt))

	for _, f in match.Fighters do
		local player = f.Player
		if not player or f.Leaving or not player.Parent then
			f.Finished = true
			continue
		end
		local won = f == winner
		local biomass = if won then Balance.Battle.WinnerBiomass else Balance.Battle.LoserBiomass
		local profile = DataService:Get(player)
		if profile then
			profile.Biomass += biomass
			profile.Stats.Battles += 1
			if won then
				profile.Stats.Wins += 1
				profile.Stats.WinStreak = (profile.Stats.WinStreak or 0) + 1
				profile.Stats.BestStreak = math.max(profile.Stats.BestStreak or 0, profile.Stats.WinStreak)
			else
				profile.Stats.WinStreak = 0
			end
		end
		if won then
			f.Creature.Record.Wins += 1
		else
			f.Creature.Record.Losses += 1
		end

		local options: { string }? = nil
		if won then
			local unique: { string } = {}
			for _, id in f.Opponent.Creature.Record.Genes do
				if not table.find(unique, id) then
					table.insert(unique, id)
				end
			end
			options = unique
			f.PendingReward = unique
		end
		DataService:Sync(player)

		RemoteService:FireClient(RemoteNames.Events.BattleResult, player, {
			Won = won,
			Reason = reason,
			OpponentName = f.Opponent.Name,
			You = summaryOut(f.Summary),
			Opponent = summaryOut(f.Opponent.Summary),
			Biomass = biomass,
			RewardOptions = options,
			RewardDeadline = if won then toServerTime(now() + Balance.Battle.RewardChoiceSeconds) else nil,
			ReturnAt = if won then nil else toServerTime(now() + Balance.Battle.ResultsSeconds),
		})

		if won and options then
			local firstChoice = options[1]
			task.delay(Balance.Battle.RewardChoiceSeconds, function()
				if f.PendingReward then
					grantReward(match, f, firstChoice)
				end
			end)
		else
			task.delay(Balance.Battle.ResultsSeconds, function()
				finishFighter(match, f)
			end)
		end
	end
	maybeCleanup(match)
end

local function endByTimeout(match: Match)
	local a, b = match.Fighters[1], match.Fighters[2]
	local pa = a.Creature.Humanoid.Health / a.Creature.Humanoid.MaxHealth
	local pb = b.Creature.Humanoid.Health / b.Creature.Humanoid.MaxHealth
	local winner: Fighter
	if math.abs(pa - pb) > 1e-6 then
		winner = if pa > pb then a else b
	elseif a.Summary.DamageDealt ~= b.Summary.DamageDealt then
		winner = if a.Summary.DamageDealt > b.Summary.DamageDealt then a else b
	else
		winner = a
	end
	endMatch(match, winner, "Time")
end

------------------------------------------------------------------------
-- Damage, healing, attacks
------------------------------------------------------------------------

-- melee = true for creature-to-creature hits (can be blocked by Harden and reflected).
local function dealDamage(match: Match, source: Fighter?, target: Fighter, amount: number, kind: string, melee: boolean)
	if match.Phase ~= "Fight" then
		return
	end
	local t = now()
	if melee and target.HardenReady then
		target.HardenReady = false
		popup(match, target, 0, "blocked")
		return
	end
	amount *= target.DamageTakenMult
	if t < target.ShellUntil then
		amount *= (1 - target.ShellReduction)
		if kind == "hit" then
			kind = "shell"
		end
	end
	amount = math.floor(amount * 10 + 0.5) / 10
	if amount <= 0 then
		return
	end
	local humanoid = target.Creature.Humanoid
	humanoid.Health = math.max(0, humanoid.Health - amount)
	if source then
		source.Summary.DamageDealt += amount
	end
	target.Summary.DamageTaken += amount
	popup(match, target, amount, kind)
	if humanoid.Health <= 0 then
		endMatch(match, target.Opponent, "Knockout")
		return
	end
	-- Reflection (Bone Spines passive, Bristle, Fortress shell)
	if melee and source and source ~= target then
		local reflect = target.PassiveReflect
		if t < target.BristleUntil then
			reflect = math.max(reflect, target.BristlePercent)
		end
		if t < target.ShellUntil then
			reflect += target.ShellReflect
		end
		if reflect > 0 then
			dealDamage(match, target, source, amount * reflect, "reflect", false)
		end
	end
end

local function heal(match: Match, f: Fighter, amount: number)
	local humanoid = f.Creature.Humanoid
	local before = humanoid.Health
	humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
	local healed = math.floor((humanoid.Health - before) * 10 + 0.5) / 10
	if healed > 0 then
		popup(match, f, healed, "heal")
	end
end

local doDodge: (match: Match, f: Fighter, t: number) -> ()

local function botMaybeDodge(match: Match, bot: Fighter, windup: number)
	if math.random() >= Balance.Debug.BotDodgeChance then
		return
	end
	task.delay(math.max(0, windup - 0.12), function()
		local t = now()
		if match.Phase == "Fight" and t >= bot.DodgeReadyAt and t >= bot.ShellUntil and t >= bot.StunUntil then
			doDodge(match, bot, t)
		end
	end)
end

local function resolveAttack(match: Match, f: Fighter, isRend: boolean)
	f.Winding = false
	if match.Phase ~= "Fight" then
		return
	end
	local opp: Fighter = f.Opponent
	local t = now()
	if t < f.StunUntil then
		return -- stunned during the wind-up: attack cancelled
	end
	if t < opp.InvisibleUntil or edgeDistance(f, opp) > Balance.Creature.AttackRange + Balance.Combat.HitLeeway then
		popup(match, opp, 0, "miss")
		return
	end
	if t < opp.InvulnerableUntil then
		opp.Summary.AttacksDodged += 1
		if isRend then
			f.RendPrimed = false
			f.Creature.Model:SetAttribute("RendPrimed", false)
			opp.Summary.RendsDodged += 1
		end
		popup(match, opp, 0, if isRend then "dodgerend" else "dodge")
		-- Echo Sense: perfect dodge refunds part of the dodge cooldown
		if opp.PerfectDodgeRefund > 0 and t - opp.LastDodgeAt <= Balance.Dodge.PerfectWindow + 0.05 then
			opp.DodgeReadyAt = math.max(t, opp.DodgeReadyAt - Balance.Dodge.Cooldown * opp.PerfectDodgeRefund)
			setReadyAttr(opp, "Dodge", opp.DodgeReadyAt)
			popup(match, opp, 0, "perfect")
		end
		return
	end

	local mult = 1
	local kind = "hit"
	if isRend then
		local rend = findAbility(f, "Rend")
		f.RendPrimed = false
		f.Creature.Model:SetAttribute("RendPrimed", false)
		if rend then
			local a = rend.Ability
			mult *= (a.DamageMultiplier or 1)
			local tick = Balance.Combat.BleedTickSeconds
			opp.BleedPerTick = (a.BleedDps or 0) * tick * f.RendBleedMult
			opp.BleedTicksLeft = math.floor((a.BleedDuration or 0) / tick + 0.5)
			opp.BleedNextTick = t + tick
			opp.BleedSource = f
		end
		kind = "rend"
	end
	if f.VanishBonus > 0 then
		mult *= 1 + f.VanishBonus
		f.VanishBonus = 0
		if kind == "hit" then
			kind = "ambush"
		end
	end
	if f.BlinkBonus then
		mult *= 2
		f.BlinkBonus = false
		if kind == "hit" then
			kind = "ambush"
		end
	end
	if t < f.PoisonBuffUntil then
		opp.PoisonPerTick = f.PoisonDps * EFFECT_TICK
		opp.PoisonTicksLeft = math.floor(f.PoisonDuration / EFFECT_TICK + 0.5)
		opp.PoisonNextTick = t + EFFECT_TICK
		opp.PoisonSource = f
	end
	local hits = 1
	if f.DoubleStrikeCharges > 0 then
		f.DoubleStrikeCharges -= 1
		hits = 2
	end
	f.Summary.Hits += 1
	for _ = 1, hits do
		dealDamage(match, f, opp, f.Creature.Stats.Damage * mult, kind, true)
		if match.Phase ~= "Fight" then
			break
		end
	end
end

local function tryAttack(match: Match, f: Fighter, t: number)
	local opp: Fighter = f.Opponent
	if f.Winding or t < f.NextAttackAt or t < f.StunUntil or opp.Creature.Humanoid.Health <= 0 then
		return
	end
	if t < opp.InvisibleUntil then
		return -- can't target what you can't see
	end
	if t < f.InvisibleUntil then
		return -- sneaking: no auto-attacks while invisible (the first hit after gets the ambush bonus)
	end
	if edgeDistance(f, opp) > Balance.Creature.AttackRange then
		return
	end
	local attackSpeed = f.Creature.Stats.AttackSpeed * (if t < f.OverclockUntil then 1 + f.OverclockBonus else 1)
	f.NextAttackAt = t + 1 / attackSpeed
	f.Winding = true
	local isRend = f.RendPrimed
	local windup = Balance.Combat.AttackWindup
	fireMatch(match, RemoteNames.Events.CreatureAttack, f.Creature.Model, windup, isRend, "attack")
	if opp.IsBot then
		botMaybeDodge(match, opp, windup)
	end
	task.delay(windup, function()
		resolveAttack(match, f, isRend)
	end)
end

-- Anti-teleport / speed check for player-controlled creatures.
local function validateMovement(match: Match, f: Fighter, t: number)
	if f.IsBot or f.AutoPilot then
		f.LastValidPos = f.Creature.Root.Position
		f.LastCheckAt = t
		return
	end
	local root = f.Creature.Root
	local pos = root.Position
	local dt = t - f.LastCheckAt
	f.LastCheckAt = t
	local speed = if t < f.ShellUntil or t < f.StunUntil then 0 else f.Creature.Stats.Speed
	local allowed = speed * dt * Balance.Battle.MoveSpeedTolerance + Balance.Battle.MoveSlack
	if t < f.MoveAllowanceUntil then
		allowed += f.MoveAllowance
	end
	local moved = flat(pos - f.LastValidPos).Magnitude
	local fromCenter = flat(pos - match.Origin).Magnitude
	local outOfBounds = match.Kind == "Arena"
		and (fromCenter > Balance.Battle.ArenaRadius + 3 or pos.Y < match.Origin.Y - 5 or pos.Y > match.Origin.Y + 30)
	if moved > allowed or outOfBounds then
		warn(string.format("[Security] %s's creature moved %.1f studs in %.2fs (allowed %.1f)%s - snapped back",
			f.Name, moved, dt, allowed, if outOfBounds then " OUT OF BOUNDS" else ""))
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = CFrame.new(f.LastValidPos) * root.CFrame.Rotation
	else
		f.LastValidPos = pos
	end
end

------------------------------------------------------------------------
-- Abilities
------------------------------------------------------------------------

type Handler = (match: Match, f: Fighter, a: Types.AbilityDef, t: number) -> ()

local Handlers: { [string]: Handler } = {
	ShellUp = function(_match, f, a, t)
		startShell(f, t, a.Duration or 0, a.DamageReduction or 0)
	end,
	Bastion = function(_match, f, a, t)
		startShell(f, t, a.Duration or 0, a.DamageReduction or 0)
	end,
	Dash = function(_match, f, a, t)
		local duration = a.Duration or 0.2
		local distance = a.Distance or 0
		f.InvulnerableUntil = math.max(f.InvulnerableUntil, t + (a.IFrames or 0))
		f.MoveAllowance = (if t < f.MoveAllowanceUntil then f.MoveAllowance else 0) + distance
		f.MoveAllowanceUntil = t + duration + 0.6
		if f.DashInvisibility > 0 then
			f.InvisibleUntil = math.max(f.InvisibleUntil, t + f.DashInvisibility) -- Phantom
		end
		if f.IsBot or f.AutoPilot then
			local c = f.Creature
			local dir = flat(f.Opponent.Creature.Root.Position - c.Root.Position)
			dir = if dir.Magnitude > 0.1 then dir.Unit else c.Root.CFrame.LookVector
			applyBurst(c, dir * (distance / duration), duration)
		end
	end,
	Rend = function(_match, f)
		f.RendPrimed = true
		f.Creature.Model:SetAttribute("RendPrimed", true)
	end,
	ToxicBite = function(_match, f, a, t)
		f.PoisonBuffUntil = t + (a.Duration or 0)
		f.PoisonDps = a.PoisonDps or 0
		f.PoisonDuration = a.PoisonDuration or 0
	end,
	Regenerate = function(_match, f, a, t)
		f.RegenTicksLeft = math.floor((a.Duration or 0) / EFFECT_TICK + 0.5)
		f.RegenPerTick = f.Creature.Humanoid.MaxHealth * (a.HealPercentPerSecond or 0) * EFFECT_TICK
		f.RegenNextTick = t + EFFECT_TICK
	end,
	Bristle = function(_match, f, a, t)
		f.BristleUntil = t + (a.Duration or 0)
		f.BristlePercent = a.ReflectPercent or 0
	end,
	Flash = function(match, f, a, t)
		popup(match, f, 0, "flash")
		local opp: Fighter = f.Opponent
		if inRadius(f, a.Radius or 0) then
			opp.SlowUntil = t + (a.SlowDuration or 0)
			opp.SlowPercent = a.SlowPercent or 0
			blind(opp, a.BlindDuration or 0)
			if f.FlashSilence > 0 then
				opp.SilenceUntil = math.max(opp.SilenceUntil, t + f.FlashSilence) -- Aurora
			end
		end
	end,
	GroundSlam = function(match, f, a, _t)
		local windup = a.Windup or 0.5
		fireMatch(match, RemoteNames.Events.CreatureAttack, f.Creature.Model, windup, false, "slam")
		local opp: Fighter = f.Opponent
		if opp.IsBot then
			botMaybeDodge(match, opp, windup)
		end
		task.delay(windup, function()
			local t2 = now()
			if match.Phase ~= "Fight" or t2 < f.StunUntil then
				return
			end
			popup(match, f, 0, "slam")
			if not inRadius(f, a.Radius or 0) or t2 < opp.InvisibleUntil then
				return
			end
			if t2 < opp.InvulnerableUntil then
				opp.Summary.AttacksDodged += 1
				popup(match, opp, 0, "dodge")
				return
			end
			dealDamage(match, f, opp, f.Creature.Stats.Damage * (a.DamageMultiplier or 1), "slam", true)
			opp.StunUntil = math.max(opp.StunUntil, now() + (a.StunDuration or 0))
		end)
	end,
	Vanish = function(_match, f, a, t)
		f.InvisibleUntil = t + (a.Duration or 0)
		f.VanishBonus = a.BonusDamage or 0
	end,
	EchoPing = function(match, f, _a, t)
		local opp: Fighter = f.Opponent
		if t < opp.InvisibleUntil then
			opp.InvisibleUntil = 0
			popup(match, opp, 0, "revealed")
		end
		f.DodgeReadyAt = t
		setReadyAttr(f, "Dodge", t)
	end,
	Rupture = function(match, f, a, t)
		popup(match, f, 0, "stomp")
		local opp: Fighter = f.Opponent
		if inRadius(f, a.Radius or 0) and t >= opp.InvulnerableUntil and t >= opp.InvisibleUntil then
			opp.SlowUntil = t + (a.SlowDuration or 0)
			opp.SlowPercent = a.SlowPercent or 0
			dealDamage(match, f, opp, f.Creature.Stats.Damage * (a.DamageMultiplier or 1), "slam", false)
		end
	end,
	Stomp = function(match, f, a, t)
		popup(match, f, 0, "stomp")
		local opp: Fighter = f.Opponent
		if inRadius(f, a.Radius or 0) and t >= opp.InvulnerableUntil then
			opp.SlowUntil = t + (a.SlowDuration or 0)
			opp.SlowPercent = a.SlowPercent or 0
			dealDamage(match, f, opp, a.Damage or 0, "stomp", false)
		end
	end,
	Overclock = function(_match, f, a, t)
		f.OverclockUntil = t + (a.Duration or 0)
		f.OverclockBonus = a.AttackSpeedBonus or 0
	end,
	Harden = function(_match, f)
		f.HardenReady = true
	end,
	DoubleStrike = function(_match, f, a)
		f.DoubleStrikeCharges = a.Charges or 0
	end,
	PlagueCloud = function(_match, f, a, t)
		f.CloudUntil = t + (a.Duration or 0)
		f.CloudPerTick = (a.Dps or 0) * EFFECT_TICK
		f.CloudRadius = a.Radius or 0
		f.CloudNextTick = t + EFFECT_TICK
	end,
	Blink = function(match, f, _a, t)
		local c = f.Creature
		local opp: Fighter = f.Opponent
		local oppRoot = opp.Creature.Root
		local look = flat(oppRoot.CFrame.LookVector)
		look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, 1)
		local behind = oppRoot.Position - look * (opp.Creature.BodyRadius + c.Reach + 1)
		local fromCenter = flat(behind - match.Origin)
		local maxR = Balance.Battle.ArenaRadius - 4
		if fromCenter.Magnitude > maxR then
			behind = Vector3.new(match.Origin.X, 0, match.Origin.Z) + fromCenter.Unit * maxR
		end
		local target = Vector3.new(behind.X, c.Root.Position.Y, behind.Z)
		c.Root.AssemblyLinearVelocity = Vector3.zero
		c.Root.CFrame = CFrame.lookAt(target, Vector3.new(oppRoot.Position.X, target.Y, oppRoot.Position.Z))
		f.LastValidPos = target
		f.MoveAllowance = 0
		f.MoveAllowanceUntil = t + 0.6
		f.BlinkBonus = true
		popup(match, f, 0, "blink")
	end,
	Supernova = function(match, f, a, t)
		popup(match, f, 0, "nova")
		local opp: Fighter = f.Opponent
		if inRadius(f, a.Radius or 0) and t >= opp.InvulnerableUntil then
			blind(opp, a.BlindDuration or 0)
			dealDamage(match, f, opp, a.Damage or 0, "nova", false)
		end
	end,
}

local function activate(match: Match, f: Fighter, s: Types.AbilitySlot): (boolean, string?, number?)
	local t = now()
	local readyAt = f.ReadyAt[s.Slot] or 0
	local a = s.Ability
	if t < readyAt then
		return false, a.Name .. " is on cooldown.", toServerTime(readyAt)
	end
	if t < f.StunUntil then
		return false, "You're stunned!", nil
	end
	if t < f.SilenceUntil then
		return false, "You're silenced!", nil
	end
	if (a.Id == "Dash" or a.Id == "Blink") and t < f.ShellUntil then
		return false, "Can't move while shelled.", nil
	end
	local handler = Handlers[a.Id]
	if not handler then
		warn("[BattleService] No handler for ability " .. a.Id)
		return false, "That ability isn't ready yet.", nil
	end
	f.ReadyAt[s.Slot] = t + s.Cooldown
	setReadyAttr(f, "Ability" .. s.Slot, f.ReadyAt[s.Slot])
	f.Summary.AbilitiesUsed[a.Name] = (f.Summary.AbilitiesUsed[a.Name] or 0) + 1
	f.LastAbilityName = a.Name
	f.LastAbilityAt = t
	handler(match, f, a, t)
	return true, a.Name, toServerTime(f.ReadyAt[s.Slot])
end

doDodge = function(match: Match, f: Fighter, t: number)
	local d = Balance.Dodge
	f.DodgeReadyAt = t + d.Cooldown
	f.LastDodgeAt = t
	setReadyAttr(f, "Dodge", f.DodgeReadyAt)
	f.InvulnerableUntil = math.max(f.InvulnerableUntil, t + d.IFrames)
	f.MoveAllowance = (if t < f.MoveAllowanceUntil then f.MoveAllowance else 0) + d.Distance
	f.MoveAllowanceUntil = t + d.Duration + 0.6
	f.Summary.Dodges += 1
	if f.IsBot or f.AutoPilot then
		local c = f.Creature
		local toOpp = flat(f.Opponent.Creature.Root.Position - c.Root.Position)
		local side = if toOpp.Magnitude > 0.1 then toOpp.Unit:Cross(Vector3.yAxis) else c.Root.CFrame.RightVector
		if math.random() < 0.5 then
			side = -side
		end
		applyBurst(c, side * (d.Distance / d.Duration) + Vector3.new(0, d.HopVelocity, 0), d.Duration)
	end
end

------------------------------------------------------------------------
-- Per-tick effects + practice bot
------------------------------------------------------------------------

local function updateEffects(match: Match, f: Fighter, t: number)
	local c = f.Creature
	local opp: Fighter = f.Opponent

	-- Damage / heal over time
	if f.BleedTicksLeft > 0 and t >= f.BleedNextTick then
		f.BleedTicksLeft -= 1
		f.BleedNextTick += Balance.Combat.BleedTickSeconds
		dealDamage(match, f.BleedSource, f, f.BleedPerTick, "bleed", false)
	end
	if f.PoisonTicksLeft > 0 and t >= f.PoisonNextTick then
		f.PoisonTicksLeft -= 1
		f.PoisonNextTick += EFFECT_TICK
		dealDamage(match, f.PoisonSource, f, f.PoisonPerTick, "poison", false)
	end
	if f.RegenTicksLeft > 0 and t >= f.RegenNextTick then
		f.RegenTicksLeft -= 1
		f.RegenNextTick += EFFECT_TICK
		heal(match, f, f.RegenPerTick)
	end
	if t < f.CloudUntil and t >= f.CloudNextTick then
		f.CloudNextTick += EFFECT_TICK
		if inRadius(f, f.CloudRadius) then
			dealDamage(match, f, opp, f.CloudPerTick, "poison", false)
		end
	end
	if match.Phase ~= "Fight" then
		return
	end

	-- Shell ends
	if f.ShellUntil > 0 and t >= f.ShellUntil then
		f.ShellUntil = 0
		c.Model:SetAttribute("Shelled", false)
		local bubble = c.Model:FindFirstChild("ShellBubble")
		if bubble then
			bubble:Destroy()
		end
	end

	-- Movement speed from shell / stun / slow
	local speed = c.Stats.Speed
	if t < f.ShellUntil or t < f.StunUntil then
		speed = 0
	elseif t < f.SlowUntil then
		speed *= (1 - f.SlowPercent)
	end
	if c.Humanoid.WalkSpeed ~= speed then
		c.Humanoid.WalkSpeed = speed
	end

	-- Invisibility (clients render it from this attribute)
	local invisible = t < f.InvisibleUntil
	if invisible ~= f.LastInvisible then
		f.LastInvisible = invisible
		c.Model:SetAttribute("Invisible", invisible)
	end

	-- Status line for the HUD
	local parts = {}
	if t < f.ShellUntil then table.insert(parts, "SHELLED") end
	if t < f.StunUntil then table.insert(parts, "STUNNED") end
	if t < f.SilenceUntil then table.insert(parts, "SILENCED") end
	if t < f.SlowUntil then table.insert(parts, "SLOWED") end
	if f.BleedTicksLeft > 0 then table.insert(parts, "BLEEDING") end
	if f.PoisonTicksLeft > 0 then table.insert(parts, "POISONED") end
	if invisible then table.insert(parts, "INVISIBLE") end
	if f.HardenReady then table.insert(parts, "HARDENED") end
	if t < f.OverclockUntil then table.insert(parts, "OVERCLOCKED") end
	if f.RegenTicksLeft > 0 then table.insert(parts, "REGENERATING") end
	if t < f.BristleUntil then table.insert(parts, "BRISTLING") end
	if t < f.PoisonBuffUntil then table.insert(parts, "TOXIC") end
	if t < f.CloudUntil then table.insert(parts, "PLAGUE CLOUD") end
	if f.DoubleStrikeCharges > 0 then table.insert(parts, "DOUBLE STRIKE x" .. f.DoubleStrikeCharges) end
	local text = table.concat(parts, "  ·  ")
	if text ~= f.LastStatus then
		f.LastStatus = text
		c.Model:SetAttribute("StatusText", text)
	end
end

-- Does the bot want to use this ability right now?
local function botWants(f: Fighter, s: Types.AbilitySlot, edge: number, t: number): boolean
	local a = s.Ability
	local opp: Fighter = f.Opponent
	local hum = f.Creature.Humanoid
	local hpRatio = hum.Health / hum.MaxHealth
	local range = Balance.Creature.AttackRange
	local id = a.Id
	if id == "Rend" then
		return not f.RendPrimed and edge <= range + 3
	elseif id == "ShellUp" or id == "Bastion" then
		return hpRatio < 0.7
	elseif id == "Dash" then
		return edge > 10
	elseif id == "Regenerate" then
		return hpRatio < 0.6
	elseif id == "Vanish" then
		return hpRatio < 0.5
	elseif id == "EchoPing" then
		return t < opp.InvisibleUntil
	elseif id == "Harden" then
		return not f.HardenReady
	elseif id == "Blink" then
		return edge > 6
	elseif a.Radius then
		return centerDistance(f, opp) - opp.Creature.BodyRadius <= a.Radius - 1
	end
	return edge <= range + 2
end

local function botThink(match: Match, f: Fighter, t: number)
	local c = f.Creature
	local opp: Fighter = f.Opponent
	if t < f.ShellUntil or t < f.StunUntil then
		return
	end
	local myPos = c.Root.Position
	local oppPos = opp.Creature.Root.Position
	local toOpp = flat(oppPos - myPos)
	if toOpp.Magnitude < 0.1 then
		return
	end
	local edge = edgeDistance(f, opp)
	if t < opp.InvisibleUntil then
		-- Can't see them: wander a little.
		c.Humanoid:MoveTo(myPos + toOpp.Unit:Cross(Vector3.yAxis) * 4 * f.BotStrafeSign)
	elseif edge > Balance.Creature.AttackRange * 0.7 then
		c.Humanoid:MoveTo(oppPos)
	else
		if t >= f.BotNextDecision then
			f.BotStrafeSign = if math.random() < 0.5 then -1 else 1
			f.BotNextDecision = t + math.random(10, 25) / 10
		end
		local side = toOpp.Unit:Cross(Vector3.yAxis) * f.BotStrafeSign
		c.Humanoid:MoveTo(myPos + side * 4)
	end
	if t < f.SilenceUntil then
		return
	end
	for _, s in f.Abilities do
		if t >= (f.ReadyAt[s.Slot] or 0) and math.random() < Balance.Debug.BotAbilityChancePerTick and botWants(f, s, edge, t) then
			activate(match, f, s)
		end
	end
end

local function tickMatch(match: Match)
	local t = now()
	for _, f in match.Fighters do
		if match.Phase ~= "Fight" then
			return
		end
		if not f.Creature.Model.Parent then
			continue
		end
		validateMovement(match, f, t)
		updateEffects(match, f, t)
		if match.Phase ~= "Fight" then
			return
		end
		if f.IsBot or f.AutoPilot then
			botThink(match, f, t)
		end
		tryAttack(match, f, t)
	end
	if match.Phase ~= "Fight" then
		return
	end
	if match.Kind == "Wild" then
		-- Ran far enough away: the encounter ends with no winner.
		if centerDistance(match.Fighters[1], match.Fighters[2]) > Balance.Wild.LeashDistance then
			endWild(match, nil, "Escaped")
		end
	elseif t >= match.EndsAt then
		endByTimeout(match)
	end
end

local function matchmake()
	for i = #queue, 1, -1 do
		local e = queue[i]
		if not e.Player.Parent or not CreatureService:GetActive(e.Player) then
			table.remove(queue, i)
		end
	end
	local t = now()
	local i = 1
	while i <= #queue do
		local a = queue[i]
		local rangeA = rangeFor(t - a.JoinedAt)
		local matched = false
		for j = i + 1, #queue do
			local b = queue[j]
			local range = math.max(rangeA, rangeFor(t - b.JoinedAt))
			if math.abs(a.Tier - b.Tier) <= range then
				table.remove(queue, j)
				table.remove(queue, i)
				startMatch(a.Player, b.Player)
				matched = true
				break
			end
		end
		if not matched and botAllowed() and t - a.JoinedAt >= Balance.Debug.PracticeBotAfterSeconds then
			table.remove(queue, i)
			startMatch(a.Player, nil)
			matched = true
		end
		if not matched then
			sendQueueState(a.Player, a)
			i += 1
		end
	end
end

------------------------------------------------------------------------
-- Lifecycle
------------------------------------------------------------------------

function BattleService:Init()
	local old = workspace:FindFirstChild("Arenas")
	if old then
		old:Destroy()
	end
	arenasFolder = Instance.new("Folder")
	arenasFolder.Name = "Arenas"
	arenasFolder.Parent = workspace

	RemoteService:OnInvoke(RemoteNames.Functions.UseAbility, function(player: Player, slot: any)
		local match = playerMatch[player]
		if not match or match.Phase ~= "Fight" then
			return false, "Not in a fight."
		end
		local f = fighterOf(match, player)
		if not f or type(slot) ~= "number" or slot ~= math.floor(slot) then
			return false, "Invalid ability."
		end
		local s = f.Abilities[slot]
		if not s then
			return false, "Invalid ability."
		end
		if f.AutoPilot then
			return false, "Press C to take control of your creature first."
		end
		return activate(match, f, s)
	end)

	RemoteService:OnInvoke(RemoteNames.Functions.Dodge, function(player: Player)
		local match = playerMatch[player]
		if not match or match.Phase ~= "Fight" then
			return false, "Not in a fight."
		end
		local f = fighterOf(match, player)
		if not f then
			return false, "Not in a fight."
		end
		if f.AutoPilot then
			return false, "Press C to take control of your creature first."
		end
		local t = now()
		if t < f.ShellUntil then
			return false, "Can't dodge while shelled."
		end
		if t < f.StunUntil then
			return false, "You're stunned!"
		end
		if t < f.DodgeReadyAt then
			return false, "Dodge is on cooldown.", toServerTime(f.DodgeReadyAt)
		end
		doDodge(match, f, t)
		return true, "Dodge", toServerTime(f.DodgeReadyAt)
	end)

	RemoteService:OnInvoke(RemoteNames.Functions.CancelQueue, function(player: Player)
		BattleService:Dequeue(player)
		return true
	end)

	RemoteService:OnInvoke(RemoteNames.Functions.ChooseReward, function(player: Player, geneId: any)
		local match = playerMatch[player]
		local f = match and fighterOf(match, player)
		if not match or not f or not f.PendingReward then
			return false, "No reward to choose."
		end
		if type(geneId) ~= "string" or not grantReward(match, f, geneId) then
			return false, "You can't pick that gene."
		end
		return true, "Gene added to your shelf."
	end)
end

function BattleService:Start()
	-- Queue terminal at the Battle Arena Gate (each private lab's terminal is wired by LabService).
	local terminal = workspace:WaitForChild("Hall"):WaitForChild("ArenaGate"):WaitForChild("GateBattleTerminal")
	local prompt = terminal:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then
		prompt.HoldDuration = Balance.Prompts.HoldDuration
		prompt.MaxActivationDistance = Balance.Prompts.MaxActivationDistance
		prompt.Triggered:Connect(function(player: Player)
			BattleService:Enqueue(player)
		end)
	end

	Players.PlayerRemoving:Connect(function(player)
		BattleService:Dequeue(player)
		local match = playerMatch[player]
		if match then
			playerMatch[player] = nil
			local f = fighterOf(match, player)
			if f then
				f.Leaving = true
				if match.Phase == "Countdown" or match.Phase == "Fight" then
					endMatch(match, f.Opponent, "Disconnect")
				end
				f.Finished = true
				f.PendingReward = nil
			end
			maybeCleanup(match)
		end
	end)

	task.spawn(function()
		while true do
			task.wait(Balance.Queue.MatchmakingInterval)
			local ok, err = pcall(matchmake)
			if not ok then
				warn("[BattleService] matchmaking error: " .. tostring(err))
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(Balance.Battle.TickSeconds)
			for _, match in matches do
				if match.Phase == "Fight" then
					local ok, err = pcall(tickMatch, match)
					if not ok then
						warn("[BattleService] tick error: " .. tostring(err))
					end
				end
			end
		end
	end)
end

-- Wild encounter: the player's creature vs one wild creature, using the normal combat engine.
-- onEnd(playerWon: boolean, reason: string) is called when it's over ("Knockout" | "Escaped" | "Disconnect").
function BattleService:StartWild(player: Player, wild: Creature, onEnd: (boolean, string) -> ()): boolean
	if playerMatch[player] or queueIndex(player) then
		return false
	end
	local c = CreatureService:GetActive(player)
	if not c or c.State == "Battle" or not c.Model.Parent then
		return false
	end
	nextMatchId += 1
	c.State = "Battle"
	c.Moving = false
	local fa = makeFighter(player, c, player.Name)
	local fb = makeFighter(nil, wild, "Wild")
	fa.AutoPilot = player:GetAttribute("ControllingCreature") ~= true
	fa.Opponent = fb
	fb.Opponent = fa
	local match: Match = {
		Id = nextMatchId,
		Slot = 0,
		Arena = nil,
		Origin = c.Root.Position,
		Fighters = { fa, fb },
		Phase = "Fight",
		EndsAt = math.huge,
		OwnsArena = false,
		Kind = "Wild",
		OnEnd = function(winner: any, reason: string)
			onEnd(winner == fa, reason)
		end,
	}
	matches[match.Id] = match
	playerMatch[player] = match
	if c.Root:CanSetNetworkOwnership() then
		c.Root:SetNetworkOwner(if fa.AutoPilot then nil else player)
	end
	if wild.Root:CanSetNetworkOwnership() then
		wild.Root:SetNetworkOwner(nil)
	end
	fa.NextAttackAt = now()
	fb.NextAttackAt = now() + 0.5
	RemoteService:FireClient(RemoteNames.Events.BattleState, player, stateFor(match, fa, "Fight"))
	return true
end

-- Wild: the player switched control (true = their creature runs on autopilot).
function BattleService:SetAutoPilot(player: Player, auto: boolean)
	local match = playerMatch[player]
	if match and match.Kind == "Wild" then
		local f = fighterOf(match, player)
		if f then
			f.AutoPilot = auto
			f.LastValidPos = f.Creature.Root.Position
			f.LastCheckAt = now()
		end
	end
end

function BattleService:IsInWildEncounter(player: Player): boolean
	local match = playerMatch[player]
	return match ~= nil and match.Kind == "Wild"
end

-- End a player's wild encounter early (e.g. they left the jungle).
function BattleService:EndWild(player: Player, reason: string)
	local match = playerMatch[player]
	if match and match.Kind == "Wild" then
		endWild(match, nil, reason)
	end
end

-- DEBUG (Studio test hook only): read a fighter's internal state.
function BattleService:DebugFighterState(player: Player): { [string]: any }?
	local match = playerMatch[player]
	local f = match and fighterOf(match, player)
	if not f then
		return nil
	end
	return { Phase = match.Phase, HP = f.Creature.Humanoid.Health, OppHP = f.Opponent.Creature.Humanoid.Health, OppName = f.Opponent.Name }
end

-- Damage that belongs to the arena floor (the Vent Floor), not to either fighter. Hurts every fighter in range
-- equally, only while the fight is on.
function BattleService:HazardDamage(matchId: number, position: Vector3, radius: number, amount: number): number
	local match = matches[matchId]
	local hurt = 0
	if not match or match.Kind ~= "Arena" or match.Phase ~= "Fight" then
		return 0
	end
	for _, f in match.Fighters do
		if match.Phase ~= "Fight" then
			return hurt
		end
		if flat(f.Creature.Root.Position - position).Magnitude <= radius then
			dealDamage(match, nil, f, amount, "hazard", false)
			hurt += 1
		end
	end
	return hurt
end

return BattleService
